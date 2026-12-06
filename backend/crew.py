"""Crew readiness: every wearer's latest night, from data/ files or live from the Sensor Bio API.

Privacy: wearers are only ever "Wearer N" (or "Team N" when opted in via data/team_labels.json).
Names, emails, birthdays, height and weight from the API are dropped on arrival; only id + age are kept.
"""
from __future__ import annotations

import asyncio
import datetime as dt
import json
import logging
import time
import zipfile
from pathlib import Path

import pandas as pd

from backend.config import DATA, DEFAULT_AGE, SENSORBIO_BASE, data_source, env
from models.readiness import SIGNALS, pooled_sd, score_person, work_plan, effective_heat_index

log = logging.getLogger("siesta.crew")
CACHE: dict[str, tuple[float, dict]] = {}
LIVE_TTL = 15 * 60


def band(score: int | None) -> str | None:
    if score is None:
        return None
    return "Good" if score >= 75 else "Fair" if score >= 55 else "Low"


def _labels_file(name: str) -> dict[int, str]:
    f = DATA / name
    if not f.exists():
        return {}
    try:
        return {int(k): str(v) for k, v in json.loads(f.read_text()).items()}
    except Exception:  # noqa: BLE001
        return {}


def team_labels() -> dict[int, str]:
    """Labels by wearer number. First names (data/display_names.json, written by scripts/make_display_names.py with the
    crew's permission for the demo; gitignored) win over team labels; DISPLAY_NAMES=off hides them."""
    teams = _labels_file("team_labels.json")
    if env("DISPLAY_NAMES", "on").lower() != "off":
        teams.update(_labels_file("display_names.json"))
    return teams


def label(w: int, me: bool, teams: dict[int, str]) -> str:
    return teams.get(w) or f"Wearer {w}"


def export_user_ids() -> list[str]:
    """User IDs from the export folders. Week 1 IDs, sorted, are Wearer 1-15 (the numbering in the
    file data); IDs first seen in later weeks are appended in sorted order so numbers never shift."""
    ordered: list[str] = []
    root = DATA / "computed_metrics"
    for week in sorted(p for p in root.glob("*") if p.is_dir()) if root.exists() else []:
        ids: set[str] = set()
        for z in sorted(week.glob("*.zip")):
            try:
                with zipfile.ZipFile(z) as zf:
                    for n in zf.namelist():
                        parts = n.split("/")
                        if len(parts) >= 2 and parts[1]:
                            ids.add(parts[1])
            except zipfile.BadZipFile:
                continue
        for d in week.iterdir():
            if d.is_dir():
                ids |= {x.name for x in d.iterdir() if x.is_dir()}
        ordered += sorted(ids - set(ordered))
    if not ordered and (DATA / "user_ids.json").exists():
        # hosted server: no export folders, just the ordered ID list from the deploy bundle
        ordered = json.loads((DATA / "user_ids.json").read_text())
    return ordered


def drivers(h: dict, base: dict) -> list[dict]:
    rows = [("Sleep", "asleep", "min", h.get("z", {}).get("asleep", 0) < -0.5),
            ("Resting heart rate", "rhr", "bpm", h.get("z", {}).get("rhr", 0) > 0.5),
            ("HRV", "hrv", "ms", h.get("z", {}).get("hrv", 0) < -0.5),
            ("Breathing rate", "rr", "/min", h.get("z", {}).get("rr", 0) > 0.5)]
    return [{"name": n, "value": h.get(k), "normal": base.get(k), "unit": u, "worse": bool(bad)}
            for n, k, u, bad in rows]


REASONS = [("asleep", -1, "Short sleep"), ("rhr", 1, "High resting heart rate"), ("hrv", -1, "Low HRV"),
           ("rr", 1, "Fast breathing")]


def night_reason(h: dict) -> str | None:
    """The one main reason a night scored low: the driver furthest on the bad side of normal."""
    z = h.get("z") or {}
    worst = max(((sign * (z.get(k) or 0), txt) for k, sign, txt in REASONS), default=(0, None))
    if h.get("sick"):
        return "Possible illness"
    return worst[1] if worst[0] > 0.5 else None


def _num(v):
    """JSON-safe number: None for missing/NaN."""
    try:
        f = float(v)
    except (TypeError, ValueError):
        return None
    return None if f != f else round(f, 2)


def summarize(p: dict, teams: dict[int, str], device: dict | None = None) -> dict:
    hist = p.get("hist") or []
    h = hist[-1] if hist else None
    return {
        "w": p["w"],
        "label": label(p["w"], p.get("me", False), teams),
        "me": bool(p.get("me")),
        "nights": p.get("nights", len(hist)),
        "date": h["date"] if h else None,
        "score": h["score"] if h else None,
        "band": band(h["score"]) if h else None,
        "sick": bool(h["sick"]) if h else False,
        "last7": [x["score"] for x in hist[-7:]],
        "history": [{"date": x["date"], "score": x["score"], "sick": x["sick"],
                     "sensorbio_recovery": x.get("sens"), "reason": night_reason(x),
                     "signals": {k: _num(x.get(k)) for k in ("asleep", "rhr", "hrv", "rr")}} for x in hist[-14:]],
        "normal": {k: _num((p.get("base") or {}).get(k)) for k in ("asleep", "rhr", "hrv", "rr")},
        "drivers": drivers(h, p.get("base") or {}) if h else [],
        "device": device or {"battery": None, "last_sync": None},
        # heart-rate limit 180 - age for the chart's limit line (the age itself is not sent)
        "hr_limit": (180 - int(p["age"])) if p.get("age") else None,
    }


# ---------------------------------------------------------------- file source
def load_file() -> dict:
    f = DATA / "readiness_and_rides.json"
    if not f.exists():
        raise FileNotFoundError("data/readiness_and_rides.json is missing")
    return json.loads(f.read_text())


def crew_from_file() -> dict:
    d = load_file()
    teams = team_labels()
    wearers = [summarize(p, teams) for p in d["people"]]
    return {"source": "file", "as_of": max((w["date"] or "") for w in wearers), "count": len(wearers),
            "sd": d.get("sd"), "corr": d.get("corr"), "n_pairs": d.get("nPairs"), "n_nights": d.get("nNights"),
            "wearers": wearers, "_people": d["people"]}


# ---------------------------------------------------------------- live source
def _age(birthday: str | None) -> int | None:
    if not birthday:
        return None
    try:
        b = dt.date.fromisoformat(str(birthday)[:10])
    except ValueError:
        return None
    t = dt.date.today()
    return t.year - b.year - ((t.month, t.day) < (b.month, b.day))


def _night_from_sleep(day: str, body) -> dict | None:
    """One night from GET /v1/sleep. 0 means 'not measured' in Sensor Bio biometrics."""
    rows = (body or {}).get("data") or []
    if not rows:
        return None
    s = max(rows, key=lambda r: (r.get("deep_sleep_mins") or 0) + (r.get("light_sleep_mins") or 0)
            + (r.get("rem_sleep_mins") or 0))
    asleep = sum((s.get(k) or 0) for k in ("deep_sleep_mins", "light_sleep_mins", "rem_sleep_mins"))
    bio = s.get("biometrics") or {}
    nz = lambda v: v if v else None  # noqa: E731
    night = {"date": day.replace("-", ""), "asleep": asleep or None, "rhr": nz(bio.get("resting_bpm")),
             "hrv": nz(bio.get("resting_hrv")), "rr": nz(bio.get("brpm"))}
    score = s.get("score")
    if isinstance(score, dict):
        score = score.get("value")
    night["sens"] = score
    return night if night["asleep"] else None


async def crew_from_api(days: int = 14) -> dict:
    import httpx  # local import: only needed for live mode

    key = env("SENSORBIO_API_KEY")
    headers = {"Authorization": f"APIKey {key}"}
    async with httpx.AsyncClient(http2=True, headers=headers, timeout=30, base_url=SENSORBIO_BASE) as c:
        sem = asyncio.Semaphore(8)

        async def get(path, **params):
            async with sem:
                r = await c.get(path, params=params)
            if r.status_code == 204 or not r.content:
                return None
            r.raise_for_status()
            return r.json()

        # org members: id + age only
        ages: dict[str, int | None] = {}
        page = 1
        while True:
            body = await get("/v1/organizations/users", page=page) or {}
            users = body.get("users") or []
            for u in users:
                ages[u["id"]] = _age(u.get("birthday"))
            pg = body.get("pagination") or {}
            if not users or page >= int(pg.get("total_pages") or pg.get("last_page") or page):
                break
            page += 1

        ids = export_user_ids() or sorted(ages)
        me_id = env("MY_USER_ID")
        today = dt.date.today()
        dates = [(today - dt.timedelta(days=i)).isoformat() for i in range(days, -1, -1)]

        async def nights_for(uid):
            res = await asyncio.gather(*[get("/v1/sleep", user_id=uid, date=d) for d in dates],
                                       return_exceptions=True)
            out = [_night_from_sleep(d, b) for d, b in zip(dates, res) if not isinstance(b, Exception)]
            return pd.DataFrame([n for n in out if n])

        async def device_for(uid):
            try:
                b = await get("/v1/device-info", user_id=uid) or {}
            except Exception:  # noqa: BLE001
                return None
            devs = b.get("devices") or []
            if not devs:
                return None
            d0 = devs[0]
            return {"battery": d0.get("battery_percentage"), "last_sync": d0.get("last_data_uploaded_at_ts")}

        frames = await asyncio.gather(*[nights_for(u) for u in ids])
        devices = await asyncio.gather(*[device_for(u) for u in ids])

    by_person = {u: f for u, f in zip(ids, frames) if len(f)}
    sd = pooled_sd({u: f for u, f in by_person.items()}) if by_person else {}
    teams = team_labels()
    people, wearers = [], []
    for i, (uid, f, dev) in enumerate(zip(ids, frames, devices), start=1):
        hist, base = [], {}
        if len(f) >= 3:
            for col in SIGNALS:
                f[col] = pd.to_numeric(f[col], errors="coerce")
            scored = score_person(f.reset_index(drop=True), sd)
            for row, s in zip(f.to_dict("records"), scored):
                hist.append({**s, **{k: row.get(k) for k in SIGNALS}, "sens": row.get("sens")})
            base = {k: (float(f[k].median()) if f[k].notna().any() else None) for k in SIGNALS}
        p = {"w": i, "me": uid == me_id, "nights": len(f), "hist": hist, "base": base,
             "age": ages.get(uid)}
        people.append(p)
        wearers.append(summarize(p, teams, dev))
    return {"source": "live", "as_of": today.isoformat(), "count": len(wearers), "sd": sd,
            "wearers": wearers, "_people": people}


# ---------------------------------------------------------------- facade
async def get_crew(force_source: str | None = None) -> dict:
    src = force_source or data_source()
    if src == "live":
        hit = CACHE.get("live")
        if hit and time.time() - hit[0] < LIVE_TTL:
            return hit[1]
        try:
            out = await crew_from_api()
            if out["count"] and any(w["score"] is not None for w in out["wearers"]):
                CACHE["live"] = (time.time(), out)
                return out
            log.warning("live crew returned no scores; using files")
        except Exception as e:  # noqa: BLE001  (never log the key; the error text has none)
            log.warning("live crew failed (%s); using files", type(e).__name__)
        out = crew_from_file()
        out["source"] = "file (live unavailable)"
        return out
    return crew_from_file()


def public(crew: dict) -> dict:
    return {k: v for k, v in crew.items() if not k.startswith("_")}


def me_view(crew: dict, heat_index_f: float, heat_meta: dict | None = None) -> dict:
    people = crew["_people"]
    p = next((x for x in people if x.get("me")), None)
    if p is None:
        raise LookupError("no wearer marked as me")
    s = summarize(p, team_labels())
    out = {**s, "label": "You", "age": p.get("age") or DEFAULT_AGE, "heat": heat_meta or {},
           "heat_index_f": heat_index_f}
    if s["score"] is None:
        out["plan"] = None
        return out
    zone, work, rest = work_plan(heat_index_f, s["score"], s["sick"])
    out["plan"] = {"zone": zone, "work_min": work, "rest_min": rest,
                   "effective_heat_index_f": round(effective_heat_index(heat_index_f, s["score"]), 1),
                   "light_duty_only": work is None, "rule": "prototype rule (not an official standard)"}
    return out
