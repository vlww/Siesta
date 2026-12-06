"""WS /ws/live: a replay client publishing ride S2 gets an alert at minute 22, then cleared after a break."""
import json

from fastapi.testclient import TestClient

from backend.live import hub
from models.breaks import recovery_hr
from backend.main import app
from models.tests.test_models import S2_HR


def drain_until(ws, pred, limit=200):
    for _ in range(limit):
        m = json.loads(ws.receive_text())
        if pred(m):
            return m
    raise AssertionError("message not received")


def test_replay_alert_at_22_then_cleared():
    hub.reset()
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone&source=replay") as ws, \
            c.websocket_connect("/ws/live?role=dashboard") as dash:
        ws.receive_text()
        dash.receive_text()
        ws.send_text(json.dumps({"type": "start", "ride": "S2"}))
        alert = None
        for m, hr in enumerate(S2_HR):
            ws.send_text(json.dumps({"t": m * 60, "minute": m, "hr": hr, "agg": "min"}))
            msg = drain_until(ws, lambda x: x.get("type") == "state" or x.get("cmd") == "alert")
            if msg.get("cmd") == "alert":
                alert = msg
                drain_until(ws, lambda x: x.get("type") == "state")
                break
        assert alert is not None and alert["minute"] == 22
        assert alert["reason"] == "Core temp rising" and alert["kind"] == "cooldown"   # 37.81 C: within 0.3 of 38.0
        assert alert["hr"] == 164 and abs(alert["core_est"] - 37.814) < 0.002   # minute-22 readings ride along
        ev = drain_until(dash, lambda x: x.get("event") == "alert")
        assert ev["minute"] == 22

        ws.send_text(json.dumps({"type": "break"}))
        drain_until(ws, lambda x: x.get("type") == "state" and x["status"] == "break")
        cleared = None
        for k in range(1, 20):
            hr = recovery_hr(k)
            ws.send_text(json.dumps({"t": (22 + k) * 60, "minute": 22 + k, "hr": hr, "agg": "min"}))
            msg = drain_until(ws, lambda x: x.get("type") == "state" or x.get("cmd") == "cleared")
            if msg.get("cmd") == "cleared":
                cleared = (k, msg)
                break
        # a cool-down lasts at least 10 min, then ends once HR < 110 and the core estimate has stopped rising
        assert cleared is not None and cleared[0] == 10 and cleared[1]["hr"] < 110


def test_raw_readings_bucket_to_minutes():
    hub.reset()
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone") as ws:
        ws.receive_text()
        for sec in range(0, 125, 5):
            ws.send_text(json.dumps({"t": 1_000_000 + sec, "hr": 120 if sec < 60 else 130}))
        st = drain_until(ws, lambda x: x.get("type") == "state" and len(x["path"]) == 2)
        assert st["path"][0][2] == 120 and st["path"][1][2] == 130
        assert st["source"] == "band"


def test_late_readings_land_in_order():
    """A burst of late band points (a Bluetooth batch, a sync after the phone slept) goes where its timestamp says."""
    hub.reset()
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone") as ws:
        ws.receive_text()
        ws.send_text(json.dumps({"t": 2_000_000, "hr": 100}))
        ws.send_text(json.dumps({"hrs": [[2_000_000 + s, 100] for s in range(30, 0, -1)]}))   # back-filled, newest first
        ws.send_text(json.dumps({"t": 2_000_061, "hr": 140}))
        st = drain_until(ws, lambda x: x.get("type") == "state" and len(x["path"]) == 1)
        assert st["path"][0][2] == 100
        xs = [p[0] for p in hub.s.secs]
        assert xs == sorted(xs) and len(xs) == 32
