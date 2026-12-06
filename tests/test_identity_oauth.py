from urllib.parse import parse_qs, urlsplit

import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from services.identity import oauth, routes
from services.identity.store import IdentityStore


@pytest.fixture
def auth(tmp_path, monkeypatch):
    identity = IdentityStore(tmp_path)
    identity.create("admin@example.com", "调度员", "AerisTest2026", setup=True)
    monkeypatch.setenv("AERIS_REGISTRATION", "open")
    monkeypatch.setenv("AERIS_OAUTH_PUBLIC_ORIGIN", "https://aeris.example")
    for provider, app_id in (("WECHAT", "wxExample"), ("QQ", "12345")):
        monkeypatch.setenv(f"AERIS_OAUTH_{provider}_APP_ID", app_id)
        monkeypatch.setenv(f"AERIS_OAUTH_{provider}_APP_SECRET", "test-provider-secret")
    application = FastAPI()
    application.state.identity = identity
    application.include_router(routes.router)
    application.include_router(oauth.router)
    with TestClient(application, base_url="https://aeris.example", follow_redirects=False) as client:
        yield client
    identity.close()


def start_flow(auth, provider, mode="login", next_url="/missions?filter=open%26hold"):
    start = auth.get(f"/api/auth/oauth/{provider}/start", params={"mode": mode, "next": next_url})
    assert start.status_code == 303
    location = urlsplit(start.headers["location"])
    assert "test-provider-secret" not in location.geturl()
    attributes = start.headers["set-cookie"].lower()
    assert all(attribute in attributes for attribute in ("httponly", "secure", "samesite=lax"))
    return location, parse_qs(location.query)


@pytest.mark.parametrize("provider", ["wechat", "qq"])
def test_provider_registration_signs_in_and_state_cannot_be_replayed(auth, monkeypatch, provider):
    monkeypatch.setattr(oauth, "exchange", lambda config, code: ("provider-user", "外部用户"))
    location, params = start_flow(auth, provider, mode="register")
    assert location.hostname == {"wechat": "open.weixin.qq.com", "qq": "graph.qq.com"}[provider]
    assert params["redirect_uri"] == [f"https://aeris.example/api/auth/oauth/{provider}/callback"]
    callback = f"/api/auth/oauth/{provider}/callback"
    auth_params = {"state": params["state"][0], "code": "test-code"}
    result = auth.get(callback, params=auth_params)
    assert result.status_code == 303
    assert result.headers["location"] == "/missions?filter=open%26hold"
    user = auth.get("/api/auth/me").json()["user"]
    assert user["name"] == "外部用户" and user["role"] == "observer"
    assert not user["email_verified"]
    assert "oauth_error=invalid_state" in auth.get(callback, params=auth_params).headers["location"]
    auth.cookies.delete("aeris_session")
    _, params = start_flow(auth, provider)
    auth.get(callback, params={"state": params["state"][0], "code": "test-code"})
    assert auth.get("/api/auth/me").json()["user"]["id"] == user["id"]


def test_browser_state_policy_and_missing_configuration(auth, monkeypatch):
    _, params = start_flow(auth, "qq")
    auth.cookies.delete("aeris_oauth_qq")
    rejected = auth.get("/api/auth/oauth/qq/callback", params={"state": params["state"][0], "code": "x"})
    assert "oauth_error=invalid_state" in rejected.headers["location"]
    monkeypatch.setenv("AERIS_REGISTRATION", "invite")
    assert auth.get("/api/auth/oauth/providers").json()["wechat"] == {
        "configured": True,
        "registration": False,
    }
    closed = auth.get("/api/auth/oauth/wechat/start", params={"mode": "register"})
    assert "oauth_error=registration_closed" in closed.headers["location"]
    monkeypatch.delenv("AERIS_OAUTH_WECHAT_APP_SECRET")
    assert auth.get("/api/auth/oauth/providers").json()["wechat"] == {
        "configured": False,
        "registration": False,
    }
    assert "oauth_error=unavailable" in auth.get("/api/auth/oauth/wechat/start").headers["location"]


@pytest.mark.parametrize("provider", ["wechat", "qq"])
def test_local_preview_starts_oauth_on_the_configured_public_origin(auth, monkeypatch, provider):
    monkeypatch.setattr(oauth, "exchange", lambda config, code: ("provider-user", "外部用户"))
    target = "/missions?filter=open%26hold"
    initial = auth.get(
        f"http://localhost:5174/api/auth/oauth/{provider}/start", params={"mode": "register", "next": target}
    )
    assert initial.status_code == 303
    assert "set-cookie" not in initial.headers
    handoff = urlsplit(initial.headers["location"])
    assert (handoff.scheme, handoff.netloc) == ("https", "aeris.example")
    assert handoff.path == f"/api/auth/oauth/{provider}/start"
    assert parse_qs(handoff.query) == {"mode": ["register"], "next": [target]}

    authorization = auth.get(initial.headers["location"])
    assert "secure" in authorization.headers["set-cookie"].lower()
    params = parse_qs(urlsplit(authorization.headers["location"]).query)
    callback = auth.get(params["redirect_uri"][0], params={"state": params["state"][0], "code": "test-code"})
    assert callback.headers["location"] == target
    assert auth.get("/api/auth/me").json()["user"]["name"] == "外部用户"


def test_provider_exchanges_with_offline_http_transport():
    def respond(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        params = request.url.params
        if path == "/sns/oauth2/access_token":
            assert params["secret"] == "wechat-secret"
            return httpx.Response(200, json={"access_token": "wechat-token", "openid": "wechat-user"})
        if path == "/sns/userinfo":
            assert params["access_token"] == "wechat-token" and params["openid"] == "wechat-user"
            return httpx.Response(200, json={"openid": "wechat-user", "nickname": "微信昵称"})
        if path == "/oauth2.0/token":
            assert params["client_secret"] == "qq-secret"
            return httpx.Response(200, text="access_token=qq-token&expires_in=7776000")
        if path == "/oauth2.0/me":
            assert params["access_token"] == "qq-token"
            return httpx.Response(200, text='callback( {"client_id":"12345", "openid":"qq-user"} );')
        assert path == "/user/get_user_info" and params["openid"] == "qq-user"
        return httpx.Response(200, json={"ret": 0, "nickname": "QQ 昵称"})

    with httpx.Client(transport=httpx.MockTransport(respond)) as client:
        assert oauth.exchange_wechat(
            client,
            oauth.ProviderConfig("wechat", "wxExample", "wechat-secret", "https://aeris.example"),
            "code",
        ) == ("wechat-user", "微信昵称")
        assert oauth.exchange_qq(
            client, oauth.ProviderConfig("qq", "12345", "qq-secret", "https://aeris.example"), "code"
        ) == ("qq-user", "QQ 昵称")


@pytest.mark.parametrize(
    "value", ["//example.org", "/missions/%2e%2e/%2e%2e//example.org", "/missions?x=%0d%0a"]
)
def test_only_workspace_routes_are_redirect_targets(value):
    assert oauth.safe_target(value) == "/workspace"
