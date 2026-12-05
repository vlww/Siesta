"""Heat index from the National Weather Service (cached 1 h), with a July preview for the demo."""
from __future__ import annotations

import time

import httpx

from backend.config import env

CACHE: dict[tuple, tuple[float, dict]] = {}
TTL = 3600
# A typical Austin July afternoon, used only when ?preview=july (labelled as a preview in the UI).
JULY = {"temp_f": 98, "rh": 39}
# Typical Austin July day by hour (temp F, RH %), 2 pm = the values above. For the 8-hour outlook.
JULY_HOURS = {6: (79, 78), 7: (80, 76), 8: (83, 70), 9: (87, 62), 10: (90, 55), 11: (93, 49), 12: (95, 45), 13: (97, 41), 14: (98, 39), 15: (99, 37), 16: (99, 37),
              17: (98, 38), 18: (96, 41), 19: (93, 46), 20: (89, 53), 21: (86, 58), 22: (84, 62)}


def day_hours(heat: dict) -> list[dict]:
    """Today's heat index by hour, 6 AM-8 PM: [{"hour": 6, "hi": 81.2}, ...]."""
    if heat.get("day"):
        return heat["day"]
    return [{"hour": h, "hi": heat_index_f(*JULY_HOURS[h])} for h in range(6, 21)]


def heat_source() -> str:
    """HEAT_SOURCE=nws|july. Default: the real NWS forecast; the hot-day profile is opt-in (HEAT_SOURCE=july or
    ?scenario=hot per request, the console's "Hot day" setting)."""
    src = env("HEAT_SOURCE", "").lower()
    return "july" if src == "july" else "nws"


def heat_index_f(temp_f: float, rh: float) -> float:
    """NWS heat index (Rothfusz regression with the NWS adjustments)."""
    T, R = temp_f, rh
    simple = 0.5 * (T + 61.0 + (T - 68.0) * 1.2 + R * 0.094)
    if (simple + T) / 2 < 80:
        return round(simple, 1)
    hi = (-42.379 + 2.04901523 * T + 10.14333127 * R - 0.22475541 * T * R - 0.00683783 * T * T
          - 0.05481717 * R * R + 0.00122874 * T * T * R + 0.00085282 * T * R * R - 0.00000199 * T * T * R * R)
    if R < 13 and 80 <= T <= 112:
        hi -= ((13 - R) / 4) * ((17 - abs(T - 95)) / 17) ** 0.5
    elif R > 85 and 80 <= T <= 87:
        hi += ((R - 85) / 10) * ((87 - T) / 5)
    return round(hi, 1)


def nws_band(hi: float) -> str:
    if hi < 80:
        return "Below caution"
    if hi < 90:
        return "Caution"
    if hi < 103:
        return "Extreme caution"
    if hi < 125:
        return "Danger"
    return "Extreme danger"


def preview_july() -> dict:
    hi = heat_index_f(JULY["temp_f"], JULY["rh"])
    hourly = [{"hour": f"{h}:00", "heat_index_f": heat_index_f(*JULY_HOURS[h])} for h in range(14, 23)]
    return {"heat_index_f": hi, "temp_f": JULY["temp_f"], "rh": JULY["rh"], "band": nws_band(hi),
            "hourly": hourly, "peak_f": max(heat_index_f(*v) for v in JULY_HOURS.values()), "place": "Austin, TX",
            "source": "preview", "label": "Preview: typical July afternoon in Austin (not a forecast)"}


async def nws_heat(lat: float, lon: float, client: httpx.AsyncClient | None = None) -> dict:
    key = (round(lat, 2), round(lon, 2))
    hit = CACHE.get(key)
    if hit and time.time() - hit[0] < TTL:
        return {**hit[1], "cached": True}
    headers = {"User-Agent": env("NWS_USER_AGENT", "Siesta heat-safety hackathon app"),
               "Accept": "application/geo+json"}
    own = client is None
    client = client or httpx.AsyncClient(timeout=15, headers=headers)
    try:
        pts = (await client.get(f"https://api.weather.gov/points/{lat:.4f},{lon:.4f}", headers=headers)).json()
        url = pts["properties"]["forecastHourly"]
        rel = ((pts["properties"].get("relativeLocation") or {}).get("properties") or {})
        place = f"{rel['city']}, {rel['state']}" if rel.get("city") and rel.get("state") else "Austin, TX"
        periods = (await client.get(url, headers=headers)).json()["properties"]["periods"]
        per = periods[0]

        def hi_of(x):
            t = x["temperature"] * 9 / 5 + 32 if x.get("temperatureUnit", "F") == "C" else x["temperature"]
            return t, (x.get("relativeHumidity") or {}).get("value") or 50

        t, rh = hi_of(per)
        hi = heat_index_f(t, rh)
        hourly = [{"hour": x.get("startTime", "")[11:16], "heat_index_f": heat_index_f(*hi_of(x))} for x in periods[:9]]
        # the coming working day, 6 AM-8 PM (today, or tomorrow once today's is over)
        day, seen = [], None
        for x in periods[:48]:
            st = x.get("startTime", "")
            h = int(st[11:13] or 0)
            if 6 <= h <= 20 and (seen is None or st[:10] == seen):
                seen = st[:10]
                day.append({"hour": h, "hi": heat_index_f(*hi_of(x))})
            elif seen and st[:10] != seen:
                break
        out = {"heat_index_f": hi, "temp_f": t, "rh": rh, "band": nws_band(hi), "source": "nws",
               "hourly": hourly, "day": day, "peak_f": max([x["hi"] for x in day] or [hi]), "place": place,
               "label": f"NWS hourly forecast, {per.get('startTime', '')[:16]}"}
        CACHE[key] = (time.time(), out)
        return {**out, "cached": False}
    finally:
        if own:
            await client.aclose()
