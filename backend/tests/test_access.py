from fastapi.testclient import TestClient

from backend.main import app


def test_access_key(monkeypatch):
    monkeypatch.setenv("SIESTA_ACCESS_KEY", "abc123")
    c = TestClient(app)
    assert c.get("/healthz").status_code == 200
    assert c.get("/api/heat?scenario=hot").status_code == 401
    assert c.get("/k/wrong/api/heat?scenario=hot").status_code == 401
    assert c.get("/k/abc123/api/heat?scenario=hot").status_code == 200       # phone: key in the path
    r = c.get("/k/abc123/", follow_redirects=False)                         # dashboard: sets the cookie
    assert r.status_code == 302 and "siesta_key=abc123" in r.headers["set-cookie"]
    c.cookies.set("siesta_key", "abc123")
    assert c.get("/api/heat?scenario=hot").status_code == 200
    with c.websocket_connect("/ws/live?role=dashboard") as ws:
        assert ws.receive_json()["type"]


def test_access_key_off_by_default(monkeypatch):
    monkeypatch.delenv("SIESTA_ACCESS_KEY", raising=False)
    assert TestClient(app).get("/api/heat?scenario=hot").status_code == 200
