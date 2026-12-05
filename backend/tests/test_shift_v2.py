"""Next break counts down to 0 at the minute-22 alert (no fixed plan); presenter feed plays the shift, break ends cleared;
crew lead can send a break; "I feel unwell" starts a cool-down."""
import time
import json

from fastapi.testclient import TestClient

from backend.live import hub
from backend.main import app
from backend.tests.test_live import drain_until
from models.tests.test_models import S2_HR


def test_next_break_counts_down_to_alert():
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone&source=replay") as ws:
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
        known = [v for v in seen if v is not None]
        assert seen.index(known[0]) <= 6 and known[-1] == 0        # predicted from the core trend, no fixed block
        assert all(a >= b for a, b in zip(known, known[1:])), seen   # only ever moves down
        assert st["strain"] is not None and len(st["stripes"]) == 23


def test_presenter_feed_alert_then_cleared():
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=dashboard") as dash:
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


def _working(ws, minutes=6):
    ws.send_text(json.dumps({"type": "start"}))
    for m in range(minutes):
        ws.send_text(json.dumps({"t": m * 60, "minute": m, "hr": 120, "agg": "min"}))
        drain_until(ws, lambda x: x.get("type") == "state" and x["minute"] == m)


def test_crew_lead_sends_break_within_a_second():
    hub.reset()
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone&source=band") as ws, \
            c.websocket_connect("/ws/live?role=dashboard") as dash:
        ws.receive_text(); dash.receive_text()
        _working(ws)
        t0 = time.time()
        dash.send_text(json.dumps({"cmd": "send_break", "w": 5}))
        alert = drain_until(ws, lambda x: x.get("cmd") == "alert")
        assert time.time() - t0 < 1.0
        assert alert["from"] == "lead" and alert["reason"] == "Crew lead" and alert["kind"] == "reset"
        st = drain_until(ws, lambda x: x.get("type") == "state" and x["shift_state"] == "alert")
        assert st["break_from"] == "lead"


def test_unwell_starts_cooldown_and_alerts_console():
    hub.reset()
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone&source=band") as ws, \
            c.websocket_connect("/ws/live?role=dashboard") as dash:
        ws.receive_text(); dash.receive_text()
        _working(ws)
        ws.send_text(json.dumps({"type": "unwell"}))
        ev = drain_until(dash, lambda x: x.get("event") == "unwell")
        st = drain_until(dash, lambda x: x.get("type") == "state" and x["shift_state"] == "break")
        assert st["break_kind"] == "cooldown" and st["break_from"] == "worker"
        assert st["alerts_log"][-1]["reason"] == "Feels unwell"
        # cool-down: HR under 110 after 2 min is not enough
        for k in range(1, 4):
            ws.send_text(json.dumps({"t": (5 + k) * 60, "minute": 5 + k, "hr": 90, "agg": "min"}))
            st = drain_until(ws, lambda x: x.get("type") == "state" and x["minute"] == 5 + k)
        assert st["shift_state"] == "break" and st["cleared_in_min"] >= 7


def test_band_source_switch_reaches_phone():
    with TestClient(app) as c, c.websocket_connect("/ws/live?role=phone") as ws, \
            c.websocket_connect("/ws/live?role=dashboard") as dash:
        ws.receive_text(); dash.receive_text()
        dash.send_text(json.dumps({"cmd": "band_source", "use": "band"}))
        assert drain_until(ws, lambda x: x.get("cmd") == "source")["use"] == "band"
        dash.send_text(json.dumps({"cmd": "band_source", "use": "backup"}))
        assert drain_until(ws, lambda x: x.get("cmd") == "source")["use"] == "backup"
