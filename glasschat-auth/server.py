#!/usr/bin/env python3
"""
光语 GlassChat 独立登录服务（Python 标准库，零依赖）

只负责这个 App 的账号，与 sub2api 的用户表完全隔离。

环境变量
  PORT       监听端口（默认 8788）
  DATA_DIR   数据目录（默认 /var/lib/glasschat）
  JWT_SECRET 令牌签名密钥（必须设置）

接口
  GET  /health
  POST /auth/captcha    -> {id, target, tolerance, expiresIn}   滑块人机验证（服务端签发）
  POST /auth/register   {email, password, captchaId, offset} -> {token, user}
  POST /auth/login      {email, password, captchaId, offset} -> {token, user}
  GET  /me              Authorization: Bearer <token> -> {user}
"""

import base64
import hashlib
import hmac
import json
import os
import secrets
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

PORT = int(os.environ.get("PORT", "8788"))
DATA_DIR = os.environ.get("DATA_DIR", "/var/lib/glasschat")
JWT_SECRET = os.environ.get("JWT_SECRET", "")
TOKEN_TTL = 60 * 60 * 24 * 30
CAPTCHA_TTL = 120
CAPTCHA_TOLERANCE = 0.07

DB_FILE = os.path.join(DATA_DIR, "users.json")
_lock = threading.Lock()
_captchas = {}
_users = {"users": []}


def _load():
    global _users
    try:
        with open(DB_FILE, "r", encoding="utf-8") as f:
            _users = json.load(f)
    except Exception:
        _users = {"users": []}


def _save():
    os.makedirs(DATA_DIR, exist_ok=True)
    tmp = DB_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(_users, f, ensure_ascii=False, indent=2)
    os.replace(tmp, DB_FILE)


def _now():
    return int(time.time())


def _b64e(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).decode().rstrip("=")


def _b64d(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def sign_token(uid: str) -> str:
    payload = _b64e(json.dumps({"uid": uid, "exp": _now() + TOKEN_TTL}).encode())
    sig = _b64e(hmac.new(JWT_SECRET.encode(), payload.encode(), hashlib.sha256).digest())
    return f"{payload}.{sig}"


def verify_token(token: str):
    if not token or token.count(".") != 1:
        return None
    payload, sig = token.split(".")
    expect = _b64e(hmac.new(JWT_SECRET.encode(), payload.encode(), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, expect):
        return None
    try:
        data = json.loads(_b64d(payload))
    except Exception:
        return None
    if data.get("exp", 0) < _now():
        return None
    return data


def hash_password(password: str, salt: str = None) -> str:
    salt = salt or secrets.token_hex(16)
    digest = hashlib.scrypt(password.encode(), salt=salt.encode(), n=16384, r=8, p=1, dklen=32)
    return f"{salt}${digest.hex()}"


def check_password(password: str, stored: str) -> bool:
    try:
        salt, _ = stored.split("$", 1)
    except ValueError:
        return False
    return hmac.compare_digest(hash_password(password, salt), stored)


def issue_captcha():
    cid = secrets.token_hex(12)
    target = 0.15 + secrets.randbelow(700) / 1000.0
    _captchas[cid] = {"target": target, "exp": _now() + CAPTCHA_TTL}
    for k in [k for k, v in _captchas.items() if v["exp"] < _now()]:
        _captchas.pop(k, None)
    return {"id": cid, "target": round(target, 3), "tolerance": CAPTCHA_TOLERANCE, "expiresIn": CAPTCHA_TTL}


def consume_captcha(cid, offset):
    item = _captchas.pop(cid, None)
    if not item:
        return "验证码已失效，请刷新"
    if item["exp"] < _now():
        return "验证码已过期"
    try:
        val = float(offset)
    except (TypeError, ValueError):
        return "验证码参数错误"
    if abs(val - item["target"]) > CAPTCHA_TOLERANCE:
        return "滑块没对准，再来一次"
    return None


def public_user(u):
    return {"id": u["id"], "email": u["email"], "username": u.get("username") or u["email"].split("@")[0],
            "createdAt": u.get("createdAt")}


class Handler(BaseHTTPRequestHandler):
    server_version = "GlassChatAuth/1.0"

    def log_message(self, fmt, *args):
        print("%s - %s" % (self.address_string(), fmt % args), flush=True)

    # ── 基础 ────────────────────────────────────────────────
    def _send(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Authorization")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0:
            return {}
        try:
            return json.loads(self.rfile.read(length).decode() or "{}")
        except Exception:
            return {}

    def _auth_uid(self):
        header = self.headers.get("Authorization", "")
        if not header.startswith("Bearer "):
            return None
        data = verify_token(header[7:].strip())
        return data.get("uid") if data else None

    def do_OPTIONS(self):
        self._send(204, {})

    # ── 路由 ────────────────────────────────────────────────
    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/health":
            return self._send(200, {"ok": True, "users": len(_users["users"]), "service": "glasschat-auth"})
        if path == "/me":
            uid = self._auth_uid()
            if not uid:
                return self._send(401, {"error": "未登录"})
            for u in _users["users"]:
                if u["id"] == uid:
                    return self._send(200, {"user": public_user(u)})
            return self._send(401, {"error": "账号不存在"})
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        path = urlparse(self.path).path
        data = self._body()

        if path == "/auth/captcha":
            return self._send(200, issue_captcha())

        if path in ("/auth/register", "/auth/login"):
            email = (data.get("email") or "").strip()
            password = data.get("password") or ""
            if not email or not password:
                return self._send(400, {"error": "邮箱和密码不能为空"})

            err = consume_captcha(data.get("captchaId"), data.get("offset"))
            if err:
                return self._send(400, {"error": err})

            with _lock:
                existing = next((u for u in _users["users"] if u["email"].lower() == email.lower()), None)

                if path == "/auth/login":
                    if not existing or not check_password(password, existing["password"]):
                        return self._send(401, {"error": "邮箱或密码不对"})
                    return self._send(200, {"token": sign_token(existing["id"]), "user": public_user(existing)})

                if existing:
                    return self._send(409, {"error": "这个邮箱已经注册过了"})
                if len(password) < 6:
                    return self._send(400, {"error": "密码至少 6 位"})
                if "@" not in email:
                    return self._send(400, {"error": "邮箱格式不对"})

                user = {
                    "id": secrets.token_hex(16),
                    "email": email,
                    "password": hash_password(password),
                    "createdAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                }
                _users["users"].append(user)
                _save()
                return self._send(200, {"token": sign_token(user["id"]), "user": public_user(user)})

        return self._send(404, {"error": "not found"})


def main():
    if not JWT_SECRET:
        raise SystemExit("JWT_SECRET 未设置")
    os.makedirs(DATA_DIR, exist_ok=True)
    _load()
    print(f"glasschat-auth listening on 127.0.0.1:{PORT}  data={DATA_DIR}  users={len(_users['users'])}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
