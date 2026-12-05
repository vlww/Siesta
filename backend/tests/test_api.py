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
    assert client.post("/api/sdk-token").status_code == 503


def test_dashboard_root():
    assert client.get("/").status_code == 200
