"""v2: next break counts down to 0 at the minute-22 alert; presenter feed plays the shift, break ends cleared."""
import json

from fastapi.testclient import TestClient

from backend.live import hub
from backend.main import app
from backend.tests.test_live import drain_until
from models.tests.test_models import S2_HR


def test_next_break_counts_down_to_alert():
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone&source=replay") as ws:
        hub.plan = (25, 15)
        hub.reset()
        ws.receive_text()
        ws.send_text(json.dumps({"type": "start"}))
        seen = []
        for m, hr in enumerate(S2_HR):
            ws.send_text(json.dumps({"t": m * 60, "minute": m, "hr": hr, "agg": "min"}))
            st = drain_until(ws, lambda x: x.get("type") == "state" and x["minute"] == m)
            seen.append(st["next_break_min"])
            if st["shift_state"] == "alert":
                break
        assert m == 22
        assert seen[0] == 25 and seen[-1] == 0
        assert all(a >= b for a, b in zip(seen, seen[1:])), seen   # only ever moves down
        assert st["strain"] is not None and len(st["stripes"]) == 23


def test_presenter_feed_alert_then_cleared():
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=dashboard") as dash:
        hub.plan = (25, 15)
        dash.receive_text()
        dash.send_text(json.dumps({"cmd": "speed", "x": 600}))
        dash.send_text(json.dumps({"cmd": "feed"}))
        ev = drain_until(dash, lambda x: x.get("event") == "alert", limit=2000)
        assert ev["minute"] == 22
        drain_until(dash, lambda x: x.get("type") == "beat", limit=2000)
        dash.send_text(json.dumps({"cmd": "break"}))
        st = drain_until(dash, lambda x: x.get("type") == "state" and x["shift_state"] == "break", limit=2000)
        st = drain_until(dash, lambda x: x.get("type") == "state" and x["shift_state"] == "cleared", limit=2000)
        assert st["heart_rate"] < 110 and st["stripes"][-1]["rest"] is True
        dash.send_text(json.dumps({"cmd": "reset"}))
        drain_until(dash, lambda x: x.get("type") == "state" and x["shift_state"] == "off", limit=2000)


def test_heat_outlook_has_8_hours():
    with TestClient(app) as c:
        h = c.get("/api/heat").json()
        assert len(h["hourly"]) == 9 and h["peak_f"] >= h["heat_index_f"]
