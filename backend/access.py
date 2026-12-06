"""Access key for the public deployment (SIESTA_ACCESS_KEY). Off when unset (local runs, tests).

A request is let in when it carries the key in either form:
  * a path prefix /k/<key>/... (the phone's server address is https://host/k/<key>; the prefix is stripped), or
  * the siesta_key cookie (the dashboard: open https://host/k/<key> once, it sets the cookie and redirects to /).
Everything else gets 401 (HTTP) or a closed socket (WebSocket). /healthz stays open for the platform.
"""
from __future__ import annotations

import hmac
from http.cookies import SimpleCookie

from backend.config import env

COOKIE = "siesta_key"


def _cookie_key(scope) -> str | None:
    for k, v in scope.get("headers") or []:
        if k == b"cookie":
            c = SimpleCookie()
            try:
                c.load(v.decode("latin-1"))
            except Exception:  # noqa: BLE001
                return None
            if COOKIE in c:
                return c[COOKIE].value
    return None


class AccessKey:
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        key = env("SIESTA_ACCESS_KEY")
        if not key or scope["type"] not in ("http", "websocket"):
            return await self.app(scope, receive, send)
        path: str = scope.get("path", "")
        if path == "/healthz":
            return await self.app(scope, receive, send)
        prefix = f"/k/{key}"
        if path == prefix or path.startswith(prefix + "/"):
            rest = path[len(prefix):] or "/"
            if scope["type"] == "http" and rest == "/" and scope.get("method") == "GET":
                # dashboard login: remember the key, then load the console from /
                await send({"type": "http.response.start", "status": 302, "headers": [
                    (b"location", b"/"),
                    (b"set-cookie", f"{COOKIE}={key}; Path=/; Max-Age=2592000; HttpOnly; Secure; SameSite=Lax".encode()),
                ]})
                await send({"type": "http.response.body", "body": b""})
                return
            scope = {**scope, "path": rest, "raw_path": rest.encode()}
            return await self.app(scope, receive, send)
        got = _cookie_key(scope)
        if got and hmac.compare_digest(got, key):
            return await self.app(scope, receive, send)
        if scope["type"] == "websocket":
            await receive()   # websocket.connect
            await send({"type": "websocket.close", "code": 4401})
            return
        await send({"type": "http.response.start", "status": 401, "headers": [(b"content-type", b"text/plain")]})
        await send({"type": "http.response.body", "body": b"Siesta: open the link with your access key."})
