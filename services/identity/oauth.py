"""WeChat website login and QQ Connect authorization-code flows."""

from __future__ import annotations

import json
import os
import re
import secrets
import time
from dataclasses import dataclass
from typing import Literal
from urllib.parse import parse_qsl, unquote, urlencode, urlsplit

import httpx
from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import RedirectResponse

from services.identity.routes import session_response, store
from services.identity.store import token_hash

Provider = Literal["wechat", "qq"]
Mode = Literal["login", "register"]
PREFIX = "/api/auth/oauth"
STATE_TTL = 600
PROVIDERS: tuple[Provider, ...] = ("wechat", "qq")
TARGET = re.compile(r"^/(workspace|missions|airspace|fleet|aircraft|analytics|identity|account|help)(/|\?|$)")
NONCE = re.compile(r"[A-Za-z0-9_-]{43}\Z")
SUBJECT = re.compile(r"[A-Za-z0-9_-]{1,128}\Z")
ERRORS = {"account_missing", "registration_closed", "disabled", "mfa_required"}
router = APIRouter(prefix=PREFIX, tags=["Identity & access"])


@dataclass(frozen=True)
class ProviderConfig:
    provider: Provider
    app_id: str
    secret: str
    redirect_uri: str


def public_origin() -> str | None:
    raw = (os.getenv("AERIS_OAUTH_PUBLIC_ORIGIN") or os.getenv("AERIS_PUBLIC_ORIGIN") or "").strip()
    if not raw or any(c.isspace() for c in raw) or "\\" in raw:
        return None
    try:
        url = urlsplit(raw)
        port = url.port
    except ValueError:
        return None
    if (
        url.scheme != "https"
        or not url.hostname
        or url.username is not None
        or url.password is not None
        or port == 0
        or url.path not in ("", "/")
        or "?" in raw
        or "#" in raw
        or "%" in url.netloc
    ):
        return None
    netloc = url.netloc.lower()
    return f"https://{netloc.removesuffix(':443') if port == 443 else netloc}"


def get_config(provider: Provider) -> ProviderConfig | None:
    origin = public_origin()
    env = f"AERIS_OAUTH_{provider.upper()}"
    app_id = os.getenv(f"{env}_APP_ID", "").strip()
    secret = os.getenv(f"{env}_APP_SECRET", "").strip()
    if not origin or not SUBJECT.fullmatch(app_id) or not secret:
        return None
    return ProviderConfig(provider, app_id, secret, f"{origin}{PREFIX}/{provider}/callback")


def safe_target(raw: str) -> str:
    decoded = unquote(raw)
    path = decoded.split("?", 1)[0].split("#", 1)[0]
    if (
        len(raw) > 512
        or not TARGET.match(raw)
        or "\\" in decoded
        or any(segment in {".", ".."} for segment in path.split("/"))
        or any(ord(c) < 32 or ord(c) == 127 for c in decoded)
    ):
        return "/workspace"
    return raw


def cookie_name(provider: Provider) -> str:
    return f"aeris_oauth_{provider}"


def ensure_attempts_table(identity):
    identity.db.execute("""
        CREATE TABLE IF NOT EXISTS oauth_attempts (
          state TEXT PRIMARY KEY, browser TEXT NOT NULL, provider TEXT NOT NULL,
          mode TEXT NOT NULL, target TEXT NOT NULL, expires REAL NOT NULL
        )
    """)


def schedule_attempt(identity, provider: Provider, state: str, browser: str, mode: Mode, target: str):
    with identity.lock:
        ensure_attempts_table(identity)
        now = time.time()
        identity.db.execute("DELETE FROM oauth_attempts WHERE expires<=?", (now,))
        identity.db.execute(
            "INSERT INTO oauth_attempts VALUES (?, ?, ?, ?, ?, ?)",
            (token_hash(state), token_hash(browser), provider, mode, target, now + STATE_TTL),
        )


def consume_attempt(identity, provider: Provider, state: str, browser: str):
    if not NONCE.fullmatch(state) or not NONCE.fullmatch(browser):
        return None
    with identity.lock:
        ensure_attempts_table(identity)
        return identity.db.execute(
            "DELETE FROM oauth_attempts WHERE state=? AND browser=? AND provider=? AND expires>? RETURNING mode,target",
            (token_hash(state), token_hash(browser), provider, time.time()),
        ).fetchone()


def redirect(location: str) -> RedirectResponse:
    return RedirectResponse(
        location, status_code=303, headers={"Referrer-Policy": "no-referrer", "Cache-Control": "no-store"}
    )


def failure(error: str, target: str = "/workspace") -> RedirectResponse:
    return redirect("/login?" + urlencode({"oauth_error": error, "next": target}))


def authorization_url(config: ProviderConfig, state: str) -> str:
    params = {"redirect_uri": config.redirect_uri, "response_type": "code", "state": state}
    if config.provider == "wechat":
        params.update(appid=config.app_id, scope="snsapi_login")
        return "https://open.weixin.qq.com/connect/qrconnect?" + urlencode(params) + "#wechat_redirect"
    params.update(client_id=config.app_id, scope="get_user_info")
    return "https://graph.qq.com/oauth2.0/authorize?" + urlencode(params)


class ProviderResponseError(ValueError):
    pass


def provider_data(response: httpx.Response, *, accepts_form: bool = False) -> dict:
    response.raise_for_status()
    if len(response.content) > 64_000:
        raise ProviderResponseError("Provider response too large")
    payload = response.text.strip()
    wrapped = re.fullmatch(r"callback\s*\((.*)\)\s*;?", payload, re.DOTALL)
    try:
        values = json.loads(wrapped.group(1) if wrapped else payload)
    except ValueError:
        if not accepts_form:
            raise ProviderResponseError("Invalid provider response") from None
        values = dict(parse_qsl(payload, max_num_fields=20))
    if not isinstance(values, dict) or values.get("error") or values.get("errcode"):
        raise ProviderResponseError("Provider rejected authorization")
    return values


def access_token(payload: dict) -> str:
    token = payload.get("access_token")
    if not isinstance(token, str) or not 1 <= len(token) <= 2048:
        raise ProviderResponseError("Missing provider access token")
    return token


def subject_id(value: object) -> str:
    if not isinstance(value, str) or not SUBJECT.fullmatch(value):
        raise ProviderResponseError("Missing valid provider account identifier")
    return value


def display_name(profile: dict, fallback: str) -> str:
    value = profile.get("nickname")
    if isinstance(value, str):
        value = "".join(c for c in value if c.isprintable()).strip()[:60]
    return value if isinstance(value, str) and value else fallback


def exchange_wechat(client: httpx.Client, config: ProviderConfig, code: str) -> tuple[str, str]:
    tokens = provider_data(
        client.get(
            "https://api.weixin.qq.com/sns/oauth2/access_token",
            params={
                "appid": config.app_id,
                "secret": config.secret,
                "code": code,
                "grant_type": "authorization_code",
            },
        )
    )
    subject = subject_id(tokens.get("openid"))
    profile = provider_data(
        client.get(
            "https://api.weixin.qq.com/sns/userinfo",
            params={
                "access_token": access_token(tokens),
                "openid": subject,
                "lang": "zh_CN",
            },
        )
    )
    if profile.get("openid") != subject:
        raise ProviderResponseError("WeChat profile identity mismatch")
    return subject, display_name(profile, "微信用户")


def exchange_qq(client: httpx.Client, config: ProviderConfig, code: str) -> tuple[str, str]:
    tokens = provider_data(
        client.get(
            "https://graph.qq.com/oauth2.0/token",
            params={
                "grant_type": "authorization_code",
                "client_id": config.app_id,
                "client_secret": config.secret,
                "code": code,
                "redirect_uri": config.redirect_uri,
                "fmt": "json",
            },
        ),
        accepts_form=True,
    )
    token = access_token(tokens)
    identity = provider_data(
        client.get(
            "https://graph.qq.com/oauth2.0/me",
            params={
                "access_token": token,
                "fmt": "json",
            },
        )
    )
    if str(identity.get("client_id")) != config.app_id:
        raise ProviderResponseError("QQ OAuth application mismatch")
    subject = subject_id(identity.get("openid"))
    profile = provider_data(
        client.get(
            "https://graph.qq.com/user/get_user_info",
            params={
                "access_token": token,
                "oauth_consumer_key": config.app_id,
                "openid": subject,
            },
        )
    )
    if str(profile.get("ret")) != "0":
        raise ProviderResponseError("QQ profile unavailable")
    return subject, display_name(profile, "QQ 用户")


def exchange(config: ProviderConfig, code: str) -> tuple[str, str]:
    with httpx.Client(timeout=8.0, follow_redirects=False, trust_env=False) as client:
        if config.provider == "wechat":
            return exchange_wechat(client, config, code)
        return exchange_qq(client, config, code)


def registration_is_open(identity) -> bool:
    policy = identity.policy()
    return not policy["setup_required"] and policy["registration"] == "open"


@router.get("/providers")
def providers(request: Request):
    open_registration = registration_is_open(store(request))
    configured = {provider: get_config(provider) is not None for provider in PROVIDERS}
    return {
        provider: {"configured": available, "registration": available and open_registration}
        for provider, available in configured.items()
    }


@router.get("/{provider}/start")
def start(provider: Provider, request: Request, mode: Mode = "login", next: str = "/workspace"):
    identity = store(request)
    target = safe_target(next)
    config = get_config(provider)
    if config is None:
        return failure("unavailable", target)
    if mode == "register" and not registration_is_open(identity):
        return failure("registration_closed", target)

    # Set the browser-binding cookie on the same HTTPS origin that receives the callback.
    callback_url = urlsplit(config.redirect_uri)
    if request.url.netloc.lower() != callback_url.netloc or request.url.scheme != callback_url.scheme:
        start_url = f"{callback_url.scheme}://{callback_url.netloc}{PREFIX}/{provider}/start"
        return redirect(f"{start_url}?" + urlencode({"mode": mode, "next": target}))

    identity.rate(f"oauth_start:{provider}:{request.client.host}", limit=20)

    state = secrets.token_urlsafe(32)
    name = cookie_name(provider)
    existing_browser = request.cookies.get(name, "")
    browser = existing_browser if NONCE.fullmatch(existing_browser) else secrets.token_urlsafe(32)
    schedule_attempt(identity, provider, state, browser, mode, target)
    response = redirect(authorization_url(config, state))
    response.set_cookie(
        name,
        browser,
        max_age=STATE_TTL,
        secure=True,
        httponly=True,
        samesite="lax",
        path=f"{PREFIX}/{provider}",
    )
    return response


@router.get("/{provider}/callback")
def callback(provider: Provider, request: Request, state: str = "", code: str = "", error: str = ""):
    config = get_config(provider)
    if config is None:
        return failure("unavailable")
    identity = store(request)
    browser = request.cookies.get(cookie_name(provider), "")
    attempt = consume_attempt(identity, provider, state, browser)
    if attempt is None:
        return failure("invalid_state")
    target = attempt["target"]
    if error or not code:
        return failure("cancelled", target)
    if len(code) > 2048:
        return failure("failed", target)
    try:
        subject, name = exchange(config, code)
    except (httpx.HTTPError, ValueError):
        # Never return provider bodies, codes, tokens, secrets or URL diagnostics.
        return failure("failed", target)
    try:
        result = identity.external_login(provider, config.app_id, subject, name, attempt["mode"])
    except HTTPException as exc:
        error_code = exc.detail if isinstance(exc.detail, str) and exc.detail in ERRORS else "failed"
        return failure(error_code, target)
    response = redirect(target)
    session_response(response, result, secure=True)
    return response
