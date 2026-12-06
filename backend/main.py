"""Siesta backend. Run: .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000"""
from __future__ import annotations

import json
import logging
import time

import httpx
from fastapi import FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.responses import FileResponse, JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from backend import crew as crewmod
from backend.access import AccessKey
from backend.biometrics import bio
from backend.config import DATA, DEFAULT_LAT, DEFAULT_LON, ROOT, SENSORBIO_BASE, env
from backend.heat import day_hours, heat_source, nws_heat, preview_july
from models import breaks as B
from models.readiness import effective_heat_index, work_plan, zone as heat_zone
from models.strain import check_alert
from backend.live import hub, live_source
from backend import bundle

bundle.unpack()   # hosted server: data files from the private Secret File (no-op locally)

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
log = logging.getLogger("siesta")
app = FastAPI(title="Siesta", version="0.2")
app.add_middleware(AccessKey)
# the hosted console (Vercel) calls this server from its own origin; added last = outermost, so 401s carry CORS too
app.add_middleware(CORSMiddleware, allow_origin_regex=r"https://siesta-sensorbio[a-z0-9-]*\.vercel\.app",
                   allow_methods=["*"], allow_headers=["*"])


@app.get("/healthz")
async def healthz():
    return {"ok": True}


def employer_floor() -> B.Floor:
    """EMPLOYER_BREAK="60/10" = at least 10 min rest after every 60 min of work; "none" = no floor.
    Default: a break every 60 min of work (prototype rule), cleared on heart rate like any reset."""
    v = env("EMPLOYER_BREAK")
    if not v:
        return B.Floor(work_every=60, rest_min=0)
    try:
        w, r = (int(x) for x in v.split("/"))
        return B.Floor(work_every=w, rest_min=r)
    except ValueError:
        return B.Floor()


async def refresh_plan() -> None:
    """Today's zone decides whether every break is a cool-down (Extreme danger); the floor comes from config."""
    try:
        hub.floor = employer_floor()
        hub.s.floor = hub.floor
        heat = await heat_for(DEFAULT_LAT, DEFAULT_LON, None)
        me = crewmod.me_view(await crewmod.get_crew(), heat["heat_index_f"], heat)
        plan = me.get("plan") or {}
        hub.s.extreme_heat = plan.get("zone") == "Extreme danger"
    except Exception as e:  # noqa: BLE001
        log.warning("work plan unavailable (%s)", type(e).__name__)


@app.on_event("startup")
async def _startup() -> None:
    log.info("live source: %s, heat source: %s", live_source(), heat_source())
    await refresh_plan()
    bio.start(crewmod.export_user_ids)       # everyone's real heart rate today, refreshed every 5 min


# ---------------------------------------------------------------- readiness
@app.get("/api/crew")
async def api_crew(source: str | None = Query(None, pattern="^(file|live)$")):
    try:
        return crewmod.public(await crewmod.get_crew(source))
    except FileNotFoundError as e:
        raise HTTPException(503, str(e)) from e


async def heat_for(lat: float, lon: float, preview: str | None, scenario: str | None = None) -> dict:
    if scenario == "hot" or preview == "july" or (preview is None and scenario is None and heat_source() == "july"):
        return preview_july()
    try:
        return await nws_heat(lat, lon)
    except Exception as e:  # noqa: BLE001
        log.warning("NWS unavailable (%s); using July preview", type(e).__name__)
        return {**preview_july(), "source": "preview (NWS unavailable)"}


@app.get("/api/crew/biometrics")
async def api_crew_biometrics():
    """Every wearer's real heart rate (5-min averages) for their most recent ~6 hours today, as Wearer N.
    Served from the cache (memory, then disk) so the console renders even when the network is down."""
    return bio.view(crewmod.export_user_ids())


@app.get("/api/health")
async def api_health():
    """Presenter health check: is everything the demo needs actually up? (no secrets, only booleans)"""
    crew_src = None
    try:
        crew_src = (await crewmod.get_crew()).get("source")
    except Exception:  # noqa: BLE001
        pass
    s = hub.s
    band_live = hub.band_source == "band" and s.source == "band" and bool(s.band.get("connected"))
    view = bio.view(crewmod.export_user_ids())
    return {
        "backend": True,
        "phone": len(hub.phones) > 0,
        "band": band_live,
        "band_source": hub.band_source,
        "api": bool(view["fresh"]) and crew_src == "live",
        "api_detail": {"crew": crew_src, "biometrics_age_s": round(time.time() - view["fetched_at"]) if view["fetched_at"] else None,
                       "wearers_with_hr": sum(1 for w in view["wearers"] if w["points"])},
        "twilio": all(env(k) for k in ("TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN", "TWILIO_FROM_NUMBER", "EMERGENCY_CONTACT_NUMBER")),
        "heat": heat_source(),
    }


@app.get("/api/heat")
async def api_heat(lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON, preview: str | None = None,
                   scenario: str | None = Query(None, pattern="^(hot|live)$")):
    return await heat_for(lat, lon, preview, scenario)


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
async def api_today(lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON, hi: float | None = None,
                    scenario: str | None = Query(None, pattern="^(hot|live)$")):
    """Everything the phone's Today tab (and the widget) needs in one call. scenario=hot: the hot-day profile."""
    heat = await heat_for(lat, lon, None, scenario)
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
        "blocks": day_blocks(hours, sick),
    }


def learned_reset_len() -> int:
    """Clearing time from the wearer's real breaks (S3: both breaks cleared in 3 min)."""
    f = DATA / "rides_minute.json"
    if not f.exists():
        return 3
    rows = json.loads(f.read_text()).get("S3") or []
    runs, n = [], 0
    for r in rows:
        if r[6] == "break":
            n += 1
        elif n:
            runs.append(n); n = 0
    return max(B.RESET_MIN, round(sum(runs) / len(runs))) if runs else 3


def day_blocks(hours: list[dict], sick: bool, start: int = 8, end: int = 16) -> list[dict]:
    """Today's plan: work, expected resets and planned cool-downs (prototype rule, see models/breaks.py)."""
    if sick:
        return [{"start": start * 60, "end": end * 60, "kind": "light", "zone": "Extreme danger"}]
    zones = {h["hour"]: h["zone"] for h in hours}
    return B.day_plan(zones, start, end, reset_len=learned_reset_len(), floor=employer_floor())


# The three recorded sessions: start and end from the band's own workout records (export week 2, UTC-6).
SESSIONS = [("S1b", "2026-12-02T14:47", "2026-12-02T15:17"), ("S3", "2026-12-02T09:56", "2026-12-02T10:33"),
            ("S2", "2026-12-01T22:29", "2026-12-01T22:59")]


@app.get("/api/history")
async def api_history():
    """Past shifts: the recorded sessions on file plus shifts finished since the server started."""
    out = list(reversed(hub.finished))
    f = DATA / "rides_minute.json"
    if f.exists():
        rides = json.loads(f.read_text())
        for key, start, end in SESSIONS:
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
            from datetime import datetime
            dur = int((datetime.fromisoformat(end) - datetime.fromisoformat(start)).total_seconds() // 60)
            out.append({"id": key.lower(), "start": start, "end": end, "minutes": dur,
                        "peak_strain": round(max((r[5] for r in rows), default=0), 1), "breaks": breaks,
                        "alerts": alerts,
                        "rows": [[r[0], r[2], round(r[4], 3), round(r[5], 2), int(r[6] == "break")] for r in rows]})
    return out


@app.get("/api/compare")
async def api_compare():
    """Presenter only: rest under the old fixed Danger plan vs Siesta's breaks, on S3's real working minutes."""
    f = DATA / "rides_minute.json"
    if not f.exists():
        raise HTTPException(503, "data/rides_minute.json is missing")
    work = [r[2] for r in json.loads(f.read_text())["S3"] if r[6] != "break"]
    _, br = B.simulate(work)
    return {"ride": "S3", "work_min": len(work), "fixed_rest_min": B.fixed_rest(len(work), 25, 15),
            "siesta_rest_min": sum(b["minutes"] for b in br),
            "breaks": [{"kind": b["kind"], "minutes": b["minutes"], "at": b["start"]} for b in br]}


@app.get("/api/rides")
async def api_rides():
    """The three recorded gym rides, minute by minute: [min, clock, hr, skin_C, core_C_est, psi, phase]."""
    f = DATA / "rides_minute.json"
    if not f.exists():
        raise HTTPException(503, "data/rides_minute.json is missing")
    return json.loads(f.read_text())


# ---------------------------------------------------------------- SDK token
async def mint_sdk_token() -> dict:
    """Mint a fresh single-use SDK token (HTTP/2). SDKKey if set, else the org APIKey. Keys never leave here."""
    sdk_key, api_key = env("SENSORBIO_SDK_KEY"), env("SENSORBIO_API_KEY")
    if sdk_key:
        auth = f"SDKKey {sdk_key}"
    elif api_key:
        auth = f"APIKey {api_key}"
    else:
        raise HTTPException(503, "no Sensor Bio key configured")
    async with httpx.AsyncClient(http2=True, timeout=20) as c:
        r = await c.post(f"{SENSORBIO_BASE}/sdk/v1/token", json={}, headers={"Authorization": auth})
    if r.status_code not in (200, 201):
        log.warning("sdk-token mint failed: HTTP %s", r.status_code)
        raise HTTPException(502, f"Sensor Bio returned HTTP {r.status_code}")
    b = r.json()
    return {"sdk_token": b.get("sdk_token"), "organization_id": b.get("organization_id"),
            "expires_at": b.get("expires_at")}


@app.post("/sdk/token")
async def sdk_token():
    """Single-use token for one registerUser call. The app mints a new one for every call."""
    return await mint_sdk_token()


@app.post("/api/sdk-token")
async def api_sdk_token():
    return await mint_sdk_token()


# ---------------------------------------------------------------- emergency
class Emergency(BaseModel):
    reason: str = "Possible collapse detected"
    core_est: float | None = None
    hr: float | None = None
    location: str | None = None
    contact_name: str | None = None
    contact_phone: str | None = None   # typed in the app (Me > Their phone); else EMERGENCY_CONTACT_NUMBER
    buddy: str | None = None


def e164(raw: str | None) -> str | None:
    """A US number as +1XXXXXXXXXX, or an already international +number; None if it doesn't look like one."""
    if not raw:
        return None
    digits = "".join(ch for ch in raw if ch.isdigit())
    if raw.strip().startswith("+") and 8 <= len(digits) <= 15:
        return "+" + digits
    if len(digits) == 10:
        return "+1" + digits
    if len(digits) == 11 and digits.startswith("1"):
        return "+" + digits
    return None


def emergency_message(e: Emergency, name: str = "Your contact") -> str:
    """The text the emergency contact gets: who, what happened, and the latest numbers."""
    r = (e.reason or "").lower()
    what = ("may have collapsed during work." if "collapse" in r
            else "asked for help during work, they may be showing signs of fatigue." if "asked" in r
            else "has not responded to a heat break alert, they may be showing signs of fatigue.")
    parts = [f"Siesta heat alert: {name} {what}"]
    if e.hr:
        parts.append(f"Heart rate {int(e.hr)}.")
    if e.core_est:
        parts.append(f"Core temp about {e.core_est:.1f} C.")   # "about": it is an estimate (the app labels it so)
    if e.location:
        parts.append(f"Location: {e.location}.")
    return " ".join(parts)


async def _wearer_name() -> str:
    """Our wearer's label (first name when display names are on), for the text."""
    try:
        crew = await crewmod.get_crew()
        me = next((w for w in crew["wearers"] if w.get("me")), None)
        return me["label"] if me else "Your contact"
    except Exception:  # noqa: BLE001
        return "Your contact"


async def text_via_twilio(to: str, body: str) -> tuple[bool, str]:
    sid, token, frm = env("TWILIO_ACCOUNT_SID"), env("TWILIO_AUTH_TOKEN"), env("TWILIO_FROM_NUMBER")
    if not (sid and token and frm):
        return False, "Twilio not set up"
    async with httpx.AsyncClient(timeout=20) as c:
        r = await c.post(f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json",
                         auth=(sid, token), data={"To": to, "From": frm, "Body": body})
    ok = r.status_code in (200, 201)
    why = "" if ok else (r.json().get("message", str(r.status_code))
                         if r.headers.get("content-type", "").startswith("application/json") else str(r.status_code))
    log.info("emergency text via Twilio: HTTP %s %s", r.status_code, why)
    return ok, why


IMESSAGE_SCRIPT = """
on run argv
    tell application "Messages"
        set svc to 1st account whose service type = iMessage
        send (item 2 of argv) to participant (item 1 of argv) of svc
    end tell
end run
"""


async def text_via_imessage(to: str, body: str) -> tuple[bool, str]:
    """Free fallback: the Mac running this server sends the text from its Messages app (the signed-in Apple ID).
    macOS asks once to allow controlling Messages. IMESSAGE_FALLBACK=off disables it."""
    import asyncio
    import sys
    if sys.platform != "darwin" or env("IMESSAGE_FALLBACK", "on").lower() == "off":
        return False, "Messages not available"
    try:
        p = await asyncio.create_subprocess_exec("osascript", "-e", IMESSAGE_SCRIPT, to, body,
                                                 stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        _, err = await asyncio.wait_for(p.communicate(), timeout=20)
    except Exception as ex:  # noqa: BLE001
        log.info("emergency text via Messages failed: %s", type(ex).__name__)
        return False, "Messages did not answer"
    ok = p.returncode == 0
    log.info("emergency text via Messages: %s", "sent" if ok else err.decode(errors="ignore")[:200])
    return ok, "" if ok else "Messages could not send it"


@app.post("/api/emergency")
async def api_emergency(e: Emergency):
    """Texts the emergency contact: Twilio when set up, else the Mac's Messages app; simulated when neither works."""
    msg = emergency_message(e, await _wearer_name())
    to = e164(e.contact_phone) or env("EMERGENCY_CONTACT_NUMBER")
    out = {"status": "simulated", "simulated": True, "message": msg, "via": None}
    if to:
        ok, why = await text_via_twilio(to, msg)
        via = "twilio"
        if not ok:
            ok, why2 = await text_via_imessage(to, msg)
            via, why = ("imessage", why2) if ok or why2 != "Messages not available" else (via, why)
        if ok:
            out = {"status": "sent", "simulated": False, "message": msg, "via": via}
        elif why not in ("Twilio not set up",):
            out = {"status": "failed", "simulated": False, "message": f"Text failed: {why}", "via": via}
    if out["simulated"]:
        log.info("SIMULATED TEXT to emergency contact: %s", msg)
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
    return hub.snap()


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
