"""Heat index from the National Weather Service (cached 1 h), with a July preview for the demo."""
from __future__ import annotations

import time

import httpx

from backend.config import env

CACHE: dict[tuple, tuple[float, dict]] = {}
TTL = 3600
# A typical Austin July afternoon, used only when ?preview=july (labelled as a preview in the UI).
JULY = {"temp_f": 98, "rh": 39}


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
    return {"heat_index_f": hi, "temp_f": JULY["temp_f"], "rh": JULY["rh"], "band": nws_band(hi),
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
        per = (await client.get(url, headers=headers)).json()["properties"]["periods"][0]
        t = per["temperature"]
        if per.get("temperatureUnit", "F") == "C":
            t = t * 9 / 5 + 32
        rh = (per.get("relativeHumidity") or {}).get("value") or 50
        hi = heat_index_f(t, rh)
        out = {"heat_index_f": hi, "temp_f": t, "rh": rh, "band": nws_band(hi), "source": "nws",
               "label": f"NWS hourly forecast, {per.get('startTime', '')[:16]}"}
        CACHE[key] = (time.time(), out)
        return {**out, "cached": False}
    finally:
        if own:
            await client.aclose()
