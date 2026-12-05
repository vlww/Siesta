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
from backend.heat import nws_heat, preview_july
from backend.live import hub

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
log = logging.getLogger("siesta")
app = FastAPI(title="Siesta", version="0.1")


# ---------------------------------------------------------------- readiness
@app.get("/api/crew")
async def api_crew(source: str | None = Query(None, pattern="^(file|live)$")):
    try:
        return crewmod.public(await crewmod.get_crew(source))
    except FileNotFoundError as e:
        raise HTTPException(503, str(e)) from e


async def heat_for(lat: float, lon: float, preview: str | None) -> dict:
    if preview == "july":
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
    parts = ["This is Siesta, a heat safety app.", "Your contact may have collapsed during work."]
    if e.core_est:
        parts.append(f"Estimated core temperature about {e.core_est:.1f} degrees Celsius.")
    if e.hr:
        parts.append(f"Heart rate {int(e.hr)}.")
    if e.location:
        parts.append(f"Location: {e.location}.")
    if e.buddy:
        parts.append(f"Their buddy {e.buddy} has been alerted.")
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


# ---------------------------------------------------------------- dashboard
@app.get("/healthz")
async def healthz():
    return {"ok": True}


app.mount("/brand", StaticFiles(directory=ROOT / "brand"), name="brand")
if (ROOT / "dashboard").exists():
    app.mount("/static", StaticFiles(directory=ROOT / "dashboard"), name="static")


@app.get("/")
async def index():
    f = ROOT / "dashboard" / "index.html"
    if not f.exists():
        return JSONResponse({"siesta": "dashboard not built yet"})
    return FileResponse(f)
