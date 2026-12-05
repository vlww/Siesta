"""Siesta backend. Run: .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000"""
from __future__ import annotations

import json
import logging
from html import escape

import httpx
from fastapi import FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from backend import crew as crewmod
from backend.config import DATA, DEFAULT_LAT, DEFAULT_LON, ROOT, SENSORBIO_BASE, env
from backend.heat import day_hours, heat_source, nws_heat, preview_july
from models.readiness import effective_heat_index, work_plan, zone as heat_zone
from models.strain import check_alert
from backend.live import hub, live_source

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
log = logging.getLogger("siesta")
app = FastAPI(title="Siesta", version="0.2")


async def refresh_plan() -> None:
    """The shift's planned work block comes from today's readiness + heat index (same as /api/me)."""
    try:
        heat = await heat_for(DEFAULT_LAT, DEFAULT_LON, None)
        me = crewmod.me_view(await crewmod.get_crew(), heat["heat_index_f"], heat)
        plan = me.get("plan") or {}
        hub.plan = (plan.get("work_min"), plan.get("rest_min"))
        hub.s.work_min, hub.s.rest_min = hub.plan
    except Exception as e:  # noqa: BLE001
        log.warning("work plan unavailable (%s)", type(e).__name__)


@app.on_event("startup")
async def _startup() -> None:
    log.info("live source: %s, heat source: %s", live_source(), heat_source())
    await refresh_plan()


# ---------------------------------------------------------------- readiness
@app.get("/api/crew")
async def api_crew(source: str | None = Query(None, pattern="^(file|live)$")):
    try:
        return crewmod.public(await crewmod.get_crew(source))
    except FileNotFoundError as e:
        raise HTTPException(503, str(e)) from e


async def heat_for(lat: float, lon: float, preview: str | None) -> dict:
    if preview == "july" or (preview is None and heat_source() == "july"):
        return preview_july()
    try:
        return await nws_heat(lat, lon)
    except Exception as e:  # noqa: BLE001
        log.warning("NWS unavailable (%s); using July preview", type(e).__name__)
        return {**preview_july(), "source": "preview (NWS unavailable)"}


@app.get("/api/heat")
async def api_heat(lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON, preview: str | None = None):
    return await heat_for(lat, lon, preview)


@app.get("/api/me")
async def api_me(hi: float | None = Query(None, ge=60, le=140), preview: str | None = None,
                 lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON):
    heat = {"heat_index_f": hi, "source": "manual", "label": "Heat index chosen by hand"} if hi is not None \
        else await heat_for(lat, lon, preview)
    c = await crewmod.get_crew()
    try:
        return crewmod.me_view(c, heat["heat_index_f"], heat)
    except LookupError as e:
        raise HTTPException(404, str(e)) from e


def readiness_word(score: int | None) -> str | None:
    return None if score is None else "Ready" if score >= 75 else "Take it easy" if score >= 55 else "Not today"


def plan_blocks(hours: list[dict], score: int, sick: bool, start: int = 8, end: int = 16) -> list[dict]:
    """Work/rest blocks from shift start to end; each block uses the work plan for that hour's heat."""
    by_hour = {h["hour"]: h["hi"] for h in hours}
    out, t = [], start * 60
    while t < end * 60:
        hi = by_hour.get(t // 60, by_hour.get(max(by_hour) if by_hour else 12, 90))
        z, w, r = work_plan(hi, score, sick)
        if w is None:
            out.append({"start": t, "end": end * 60, "kind": "light", "zone": z})
            break
        w_end = min(end * 60, t + w)
        out.append({"start": t, "end": w_end, "kind": "work", "zone": z})
        t = w_end
        if t >= end * 60:
            break
        r_end = min(end * 60, t + r)
        out.append({"start": t, "end": r_end, "kind": "rest", "zone": z})
        t = r_end
    return out


@app.get("/api/today")
async def api_today(lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON, hi: float | None = None):
    """Everything the phone's Today tab (and the widget) needs in one call."""
    heat = await heat_for(lat, lon, None)
    hours = day_hours(heat)
    if hi is not None:   # manual heat index (no location): scale the day's curve so "now" = hi
        shift = hi - heat["heat_index_f"]
        hours = [{"hour": h["hour"], "hi": round(h["hi"] + shift, 1)} for h in hours]
    c = await crewmod.get_crew()
    me = crewmod.me_view(c, hi if hi is not None else heat["heat_index_f"], heat)
    score, sick = me.get("score"), me.get("sick", False)
    for h in hours:
        h["eff"] = round(effective_heat_index(h["hi"], score), 1) if score is not None else h["hi"]
        h["zone"] = heat_zone(h["eff"])

    def first_at(key: str, lo: float):
        return next((h["hour"] for h in hours if h[key] >= lo), None)

    return {
        "score": score, "word": readiness_word(score), "sick": sick, "nights": me.get("nights", 0),
        "nights_needed": max(0, 3 - (me.get("nights") or 0)) if score is None else 0,
        "history": me.get("history", []), "normal": me.get("normal", {}), "drivers": me.get("drivers", []),
        "age": me.get("age"), "device": me.get("device"),
        "heat": {"now": heat["heat_index_f"], "band": heat.get("band"), "label": heat.get("label"),
                 "source": heat.get("source")},
        "hours": hours,
        "danger_from": {"heat": first_at("hi", 103), "you": first_at("eff", 103)},
        "extreme_from": {"heat": first_at("hi", 90), "you": first_at("eff", 90)},
        "plan": me.get("plan"),
        "blocks": plan_blocks(hours, score, sick) if score is not None else [],
    }


SESSIONS = [("S2", "2026-12-01T22:29"), ("S3", "2026-12-02T09:56"), ("S1b", "2026-12-02T14:47")]


@app.get("/api/history")
async def api_history():
    """Past shifts: the recorded sessions on file plus shifts finished since the server started."""
    out = list(reversed(hub.finished))
    f = DATA / "rides_minute.json"
    if f.exists():
        rides = json.loads(f.read_text())
        for key, start in SESSIONS:
            rows = rides.get(key) or []
            mins = [r[0] for r in rows]
            core = [r[4] for r in rows]
            hr = [r[2] for r in rows]
            alerts, fired = [], False
            for i, r in enumerate(rows):
                if r[6] == "break":
                    if fired and alerts and alerts[-1]["outcome"] == "No break taken":
                        alerts[-1]["outcome"] = "Break taken"
                    fired = False
                    continue
                if not fired and check_alert(mins[: i + 1], core[: i + 1], hr[: i + 1], 20):
                    fired = True
                    alerts.append({"minute": r[0], "reason": "Core temp rising", "outcome": "No break taken"})
            breaks = sum(1 for i, r in enumerate(rows) if r[6] == "break" and (i == 0 or rows[i - 1][6] != "break"))
            out.append({"id": key.lower(), "start": start, "minutes": len(rows),
                        "peak_strain": round(max((r[5] for r in rows), default=0), 1), "breaks": breaks,
                        "alerts": alerts,
                        "rows": [[r[0], r[2], round(r[4], 3), round(r[5], 2), int(r[6] == "break")] for r in rows]})
    return out


@app.get("/api/rides")
async def api_rides():
    """The three recorded gym rides, minute by minute: [min, clock, hr, skin_C, core_C_est, psi, phase]."""
    f = DATA / "rides_minute.json"
    if not f.exists():
        raise HTTPException(503, "data/rides_minute.json is missing")
    return json.loads(f.read_text())


# ---------------------------------------------------------------- SDK token
@app.post("/api/sdk-token")
async def api_sdk_token():
    """Mint a single-use Sensor Bio SDK token. The SDK key never leaves the backend."""
    key = env("SENSORBIO_SDK_KEY")
    if not key:
        raise HTTPException(503, "SENSORBIO_SDK_KEY is not configured")
    async with httpx.AsyncClient(http2=True, timeout=20) as c:
        r = await c.post(f"{SENSORBIO_BASE}/sdk/v1/token", json={}, headers={"Authorization": f"SDKKey {key}"})
    if r.status_code != 200:
        log.warning("sdk-token mint failed: HTTP %s", r.status_code)
        raise HTTPException(502, f"Sensor Bio returned HTTP {r.status_code}")
    b = r.json()
    return {"sdk_token": b.get("sdk_token"), "organization_id": b.get("organization_id"),
            "expires_at": b.get("expires_at"), "user_id": env("MY_USER_ID") or None}


# ---------------------------------------------------------------- emergency
class Emergency(BaseModel):
    reason: str = "Possible collapse detected"
    core_est: float | None = None
    hr: float | None = None
    location: str | None = None
    contact_name: str | None = None
    buddy: str | None = None


def emergency_message(e: Emergency) -> str:
    what = ("may have collapsed during work." if "collapse" in (e.reason or "").lower()
            else "has not responded to a heat break alert.")
    parts = ["This is Siesta, a heat safety app.", f"Your contact {what}"]
    if e.core_est:
        parts.append(f"Estimated core temperature about {e.core_est:.1f} degrees Celsius.")
    if e.hr:
        parts.append(f"Heart rate {int(e.hr)}.")
    if e.location:
        parts.append(f"Location: {e.location}.")
    if e.buddy:
        parts.append(f"Their crew lead is {e.buddy}.")
    return " ".join(parts)


@app.post("/api/emergency")
async def api_emergency(e: Emergency):
    msg = emergency_message(e)
    sid, token = env("TWILIO_ACCOUNT_SID"), env("TWILIO_AUTH_TOKEN")
    frm, to = env("TWILIO_FROM_NUMBER"), env("EMERGENCY_CONTACT_NUMBER")
    if sid and token and frm and to:
        twiml = f'<Response><Say voice="alice">{escape(msg)}</Say><Pause length="1"/><Say>{escape(msg)}</Say></Response>'
        async with httpx.AsyncClient(timeout=20) as c:
            r = await c.post(f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Calls.json",
                             auth=(sid, token), data={"To": to, "From": frm, "Twiml": twiml})
        ok = r.status_code in (200, 201)
        log.info("emergency call via Twilio: HTTP %s", r.status_code)
        out = {"status": "calling" if ok else "failed", "simulated": False, "message": msg,
               "call_sid": r.json().get("sid") if ok else None}
    else:
        log.info("SIMULATED CALL to emergency contact: %s", msg)
        out = {"status": "simulated", "simulated": True, "message": msg}
    await hub.to_dashes({"type": "event", "event": "emergency", **out})
    return out


# ---------------------------------------------------------------- live websocket
@app.websocket("/ws/live")
async def ws_live(ws: WebSocket, role: str = "phone", source: str = "band"):
    await ws.accept()
    try:
        await hub.handle(ws, role, source)
    except WebSocketDisconnect:
        pass


@app.get("/api/live")
async def api_live():
    return hub.s.snapshot()


@app.get("/api/config")
async def api_config():
    """Front-end config (no secrets)."""
    return {"site": env("SITE_NAME", "Austin, TX"), "worker": "Wearer 5"}


# ---------------------------------------------------------------- dashboard
@app.get("/healthz")
async def healthz():
    return {"ok": True}


app.mount("/brand", StaticFiles(directory=ROOT / "brand"), name="brand")
if (ROOT / "dashboard").exists():
    app.mount("/static", StaticFiles(directory=ROOT / "dashboard"), name="static")   # v1 dashboard at /v1
V2 = ROOT / "dashboard-v2" / "dist"
if (V2 / "assets").exists():
    app.mount("/assets", StaticFiles(directory=V2 / "assets"), name="assets")


@app.get("/v1")
async def index_v1():
    return FileResponse(ROOT / "dashboard" / "index.html")


@app.get("/presenter")
@app.get("/presenter/compare")
async def presenter():
    f = V2 / "presenter.html"
    if not f.exists():
        raise HTTPException(404, "dashboard-v2 not built")
    return FileResponse(f)


@app.get("/")
async def index():
    for f in (V2 / "index.html", ROOT / "dashboard" / "index.html"):
        if f.exists():
            return FileResponse(f)
    return JSONResponse({"siesta": "dashboard not built yet"})
