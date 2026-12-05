import json

import pytest
from fastapi.testclient import TestClient

from backend.config import DATA
from backend.heat import heat_index_f, nws_band
from backend.main import app

needs_data = pytest.mark.skipif(not (DATA / "readiness_and_rides.json").exists(), reason="data/ not present")
client = TestClient(app)


def test_heat_index_formula():
    assert heat_index_f(70, 50) < 80
    assert 103 <= heat_index_f(98, 39) <= 106   # July preview lands in Danger
    assert nws_band(104) == "Danger"


def test_heat_preview_july():
    r = client.get("/api/heat?preview=july").json()
    assert r["source"] == "preview" and r["band"] == "Danger"
    assert "Preview" in r["label"]


@needs_data
def test_crew_has_15_anonymous_wearers():
    r = client.get("/api/crew").json()
    assert r["count"] == 15 and len(r["wearers"]) == 15
    assert r["source"] == "file"
    personal = {"name", "email", "birthday", "height", "weight", "id", "user_id"}
    assert all(not (personal & set(w)) for w in r["wearers"])
    assert "@" not in json.dumps(r)
    me = [w for w in r["wearers"] if w["me"]]
    assert len(me) == 1 and me[0]["w"] == 5 and me[0]["score"] == 58
    w = r["wearers"][0]
    assert {"label", "score", "band", "sick", "last7", "drivers", "device"} <= set(w)
    assert all(x["label"].startswith(("Wearer", "Team")) for x in r["wearers"])
    assert any(x["score"] is None for x in r["wearers"])     # wearers 7 and 13: no baseline yet


@needs_data
def test_me_work_plan_regression_case():
    r = client.get("/api/me?hi=104").json()
    assert r["score"] == 58
    assert r["plan"]["zone"] == "Danger" and r["plan"]["work_min"] == 25 and r["plan"]["rest_min"] == 15
    assert "prototype" in r["plan"]["rule"]


@needs_data
def test_me_with_july_preview():
    r = client.get("/api/me?preview=july").json()
    assert r["heat"]["source"] == "preview" and r["plan"]["zone"] in ("Danger", "Extreme danger")


def test_emergency_is_simulated_without_twilio():
    r = client.post("/api/emergency", json={"core_est": 38.4, "hr": 120}).json()
    assert r["simulated"] is True and r["status"] == "simulated"
    assert "38.4" in r["message"]


def test_sdk_token_needs_key(monkeypatch):
    monkeypatch.setenv("SENSORBIO_SDK_KEY", "")
    monkeypatch.setenv("SENSORBIO_API_KEY", "")
    assert client.post("/sdk/token").status_code == 503


def test_dashboard_root():
    assert client.get("/").status_code == 200


def test_history_entries_never_overlap():
    from datetime import datetime
    with TestClient(app) as c:
        h = c.get("/api/history").json()
    spans = sorted((datetime.fromisoformat(s["start"]), datetime.fromisoformat(s["end"])) for s in h)
    assert len(spans) >= 3
    for (a0, a1), (b0, b1) in zip(spans, spans[1:]):
        assert a1 <= b0, (a0, a1, b0, b1)
    for s in h:
        assert s["minutes"] == int((datetime.fromisoformat(s["end"]) - datetime.fromisoformat(s["start"])).total_seconds() // 60)


def test_compare_fixed_vs_siesta():
    with TestClient(app) as c:
        r = c.get("/api/compare").json()
    assert r["fixed_rest_min"] == 15 and r["siesta_rest_min"] < r["fixed_rest_min"]


def test_today_plan_has_resets_and_cooldowns():
    with TestClient(app) as c:
        t = c.get("/api/today?hi=110").json()
    kinds = {b["kind"] for b in t["blocks"]}
    assert "work" in kinds and kinds & {"reset", "cooldown"}


def test_sdk_token_endpoint_never_returns_key(monkeypatch):
    import backend.main as m
    calls = []

    class R:
        status_code = 200
        def json(self):
            return {"sdk_token": "sbst_x", "organization_id": "org", "sdk_key_id": "k", "expires_at": "t"}

    class C:
        def __init__(self, **kw):
            calls.append(kw)
        async def __aenter__(self):
            return self
        async def __aexit__(self, *a):
            return False
        async def post(self, url, json, headers):
            calls.append(headers["Authorization"].split()[0])
            return R()

    monkeypatch.setattr(m.httpx, "AsyncClient", C)
    monkeypatch.setenv("SENSORBIO_SDK_KEY", "")
    monkeypatch.setenv("SENSORBIO_API_KEY", "sbak_test")
    with TestClient(app) as c:
        b = c.post("/sdk/token").json()
    assert b == {"sdk_token": "sbst_x", "organization_id": "org", "expires_at": "t"}
    assert calls[0]["http2"] is True and "APIKey" in calls


def test_scenario_hot_and_live_default():
    r = client.get("/api/heat?scenario=hot").json()
    assert r["source"] == "preview" and r["band"] == "Danger" and 103 <= r["heat_index_f"] <= 106
    t = client.get("/api/today?scenario=hot").json()
    assert t["heat"]["source"] == "preview" and len(t["hours"]) >= 10


def test_heat_source_defaults_to_nws(monkeypatch):
    from backend.heat import heat_source
    monkeypatch.delenv("HEAT_SOURCE", raising=False)
    monkeypatch.setenv("LIVE_SOURCE", "replay")
    assert heat_source() == "nws"
