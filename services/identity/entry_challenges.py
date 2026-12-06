"""One-time image and SMS challenges for the public identity entry points."""

from __future__ import annotations

import base64
import hmac
import math
import os
import re
import secrets
import struct
import time
import zlib
from dataclasses import dataclass

import httpx
from fastapi import HTTPException

from services.identity.store import IdentityStore, token_hash

HUMAN_TTL = 180
SMS_TTL = 600
SMS_RESEND = 60
SMS_MAX_CHECKS = 5

DIGIT_SEGMENTS = ("abcdef", "bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg", "abc", "abcdefg", "abcdfg")
SEGMENTS = dict(
    zip(
        "abcdefg",
        (
            (5, 4, 20, 4),
            (22, 6, 22, 17),
            (22, 21, 22, 32),
            (5, 34, 20, 34),
            (3, 21, 3, 32),
            (3, 6, 3, 17),
            (5, 19, 20, 19),
        ),
        strict=True,
    )
)


def _challenge_image(answer: str) -> str:
    width, height = 178, 54
    pixels = [bytearray([237, 240, 248] * width) for _ in range(height)]

    def line(x0, y0, x1, y1, ink: bytes, radius: int = 0):
        steps = max(1, round(math.hypot(x1 - x0, y1 - y0)))
        for step in range(steps + 1):
            x = round(x0 + (x1 - x0) * step / steps)
            y = round(y0 + (y1 - y0) * step / steps)
            for py in range(max(0, y - radius), min(height, y + radius + 1)):
                for px in range(max(0, x - radius), min(width, x + radius + 1)):
                    pixels[py][px * 3 : px * 3 + 3] = ink

    for _ in range(8):
        left, right = secrets.randbelow(height), secrets.randbelow(height)
        line(0, left, width - 1, right, b"\xc4\xcd\xdf")

    for index, digit in enumerate(answer):
        angle = math.radians(secrets.randbelow(31) - 15)
        cosine, sine = math.cos(angle), math.sin(angle)
        origin_x = 25 + 31 * index
        origin_y = 24 + secrets.randbelow(9) - 4
        ink = (b"\x26\x39\x56", b"\x3e\x36\x78", b"\x38\x5c\x67")[secrets.randbelow(3)]
        for segment in DIGIT_SEGMENTS[int(digit)]:
            x0, y0, x1, y1 = SEGMENTS[segment]
            x0, y0, x1, y1 = x0 - 13, y0 - 19, x1 - 13, y1 - 19
            line(
                origin_x + x0 * cosine - y0 * sine,
                origin_y + x0 * sine + y0 * cosine,
                origin_x + x1 * cosine - y1 * sine,
                origin_y + x1 * sine + y1 * cosine,
                ink,
                1,
            )

    def chunk(kind: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload))
        )

    # Encode a small PNG without adding a server-side graphics dependency.
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    scanlines = b"".join(b"\0" + line for line in pixels)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(scanlines))
        + chunk(b"IEND", b"")
    )
    return "data:image/png;base64," + base64.b64encode(png).decode()


def issue_human_challenge(identity: IdentityStore, network: str, purpose: str):
    identity.rate("human-issue:" + network, limit=35, window=900)
    value = secrets.token_urlsafe(24)
    answer = "".join(str(secrets.randbelow(10)) for _ in range(5))
    with identity.lock:
        now = time.time()
        identity.db.execute("DELETE FROM human_challenges WHERE expires<=?", (now,))
        identity.db.execute(
            "INSERT INTO human_challenges(token,purpose,network,answer,expires) VALUES(?,?,?,?,?)",
            (token_hash(value), purpose, network, token_hash(value + ":" + answer), now + HUMAN_TTL),
        )
    return {"challenge_id": value, "image_url": _challenge_image(answer), "expires_in": HUMAN_TTL}


def consume_human_challenge(identity: IdentityStore, network: str, purpose: str, value: str, answer: str):
    invalid = HTTPException(422, "人机验证码无效、已使用或已过期，请刷新后重试")
    if not value or not re.fullmatch(r"[0-9]{5}", answer.strip()):
        raise invalid
    key = token_hash(value)
    digest = token_hash(value + ":" + answer.strip())
    with identity.lock:
        row = identity.db.execute(
            "SELECT answer,attempts FROM human_challenges WHERE token=? AND purpose=? AND network=? AND expires>?",
            (key, purpose, network, time.time()),
        ).fetchone()
        if row is None:
            raise invalid
        if hmac.compare_digest(row["answer"], digest):
            accepted = identity.db.execute(
                "DELETE FROM human_challenges WHERE token=? AND attempts<4 AND expires>?", (key, time.time())
            ).rowcount
            if accepted:
                return
        identity.db.execute("UPDATE human_challenges SET attempts=attempts+1 WHERE token=?", (key,))
        identity.db.execute("DELETE FROM human_challenges WHERE token=? AND attempts>=4", (key,))
        raise invalid


@dataclass(frozen=True)
class TwilioVerify:
    account_sid: str
    auth_token: str
    service_sid: str

    def _request(self, endpoint: str, data: dict[str, str]) -> dict:
        url = f"https://verify.twilio.com/v2/Services/{self.service_sid}/{endpoint}"
        try:
            with httpx.Client(timeout=8, follow_redirects=False, trust_env=False) as client:
                response = client.post(url, auth=(self.account_sid, self.auth_token), data=data)
            if response.status_code in {400, 404}:
                return {}
            if response.status_code == 429:
                raise HTTPException(429, "短信验证操作过于频繁，请稍后重试")
            response.raise_for_status()
            value = response.json()
            return value if isinstance(value, dict) else {}
        except (httpx.HTTPError, ValueError):
            raise HTTPException(503, "短信服务暂不可用，请稍后再试") from None

    def send(self, phone: str) -> str:
        result = self._request("Verifications", {"To": phone, "Channel": "sms"})
        sid = result.get("sid")
        if (
            result.get("status") != "pending"
            or not isinstance(sid, str)
            or not re.fullmatch(r"VE[0-9a-fA-F]{32}", sid)
        ):
            raise HTTPException(422, "短信验证无法发送，请检查号码或稍后重试")
        return sid

    def check(self, sid: str, code: str) -> bool:
        result = self._request("VerificationCheck", {"VerificationSid": sid, "Code": code})
        return result.get("status") == "approved" and result.get("sid") == sid


def sms_provider() -> TwilioVerify | None:
    account = os.getenv("AERIS_SMS_TWILIO_ACCOUNT_SID", "").strip()
    token = os.getenv("AERIS_SMS_TWILIO_AUTH_TOKEN", "").strip()
    service = os.getenv("AERIS_SMS_TWILIO_VERIFY_SERVICE_SID", "").strip()
    if re.fullmatch(r"AC[0-9a-fA-F]{32}", account) and re.fullmatch(r"VA[0-9a-fA-F]{32}", service) and token:
        return TwilioVerify(account, token, service)
    return None


def sms_available() -> bool:
    return sms_provider() is not None


def sms_send(identity: IdentityStore, provider: TwilioVerify, network: str, phone: str):
    identity.rate("sms-network:" + network, limit=12, window=900)
    subject = token_hash(phone)
    identity.rate("sms-phone:" + subject, limit=5, window=900)
    identity.rate("sms-cooldown:" + subject, limit=1, window=SMS_RESEND)
    value = secrets.token_urlsafe(24)
    token = token_hash(value)
    with identity.lock:
        now = time.time()
        identity.db.execute("DELETE FROM sms_challenges WHERE expires<=? OR subject=?", (now, subject))
        identity.db.execute(
            "INSERT INTO sms_challenges(token,network,subject,expires) VALUES(?,?,?,?)",
            (token, network, subject, now + SMS_TTL),
        )
    try:
        sid = provider.send(phone)
    except HTTPException:
        with identity.lock:
            identity.db.execute("DELETE FROM sms_challenges WHERE token=?", (token,))
        raise
    with identity.lock:
        identity.db.execute("UPDATE sms_challenges SET sid=? WHERE token=?", (sid, token))
    return {"verification_id": value, "retry_after": SMS_RESEND, "expires_in": SMS_TTL}


def sms_verify(identity: IdentityStore, provider: TwilioVerify, network: str, value: str, code: str):
    invalid = HTTPException(401, "短信验证码无效、已使用或已过期")
    identity.rate("sms-check:" + network, limit=35, window=900)
    token = token_hash(value)
    with identity.lock:
        claimed = identity.db.execute(
            "UPDATE sms_challenges SET checking=1,attempts=attempts+1 "
            "WHERE token=? AND network=? AND expires>? AND attempts<? AND checking=0 AND sid IS NOT NULL "
            "RETURNING sid,subject",
            (token, network, time.time(), SMS_MAX_CHECKS),
        ).fetchone()
    if claimed is None:
        raise invalid
    try:
        approved = provider.check(claimed["sid"], code)
    except Exception:
        with identity.lock:
            identity.db.execute("UPDATE sms_challenges SET checking=0 WHERE token=?", (token,))
        raise
    with identity.lock:
        if not approved:
            identity.db.execute("UPDATE sms_challenges SET checking=0 WHERE token=?", (token,))
            raise invalid
        if not identity.db.execute(
            "DELETE FROM sms_challenges WHERE token=? AND expires>?", (token, time.time())
        ).rowcount:
            raise invalid
        try:
            return identity.external_login("sms", "phone", claimed["subject"], "手机用户", "register")
        except HTTPException:
            raise HTTPException(403, "暂时无法使用此验证方式登录，请联系工作区管理员") from None
