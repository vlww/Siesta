"""Siesta heat readiness: score each night against the person's own normal.

Validated on week 1 (Nov 20-26) computed metrics for 15 wearers; this exact logic
produced the numbers in reference/siesta_prototype.html (agrees with Sensor Bio's
recovery score at r = 0.58 over 68 nights).

Inputs per night: asleep minutes, resting HR (bpm), resting HRV (rmssd ms),
overnight breathing rate (median of 5-min biometrics between sleep onset and wake).
"""
from __future__ import annotations
import numpy as np
import pandas as pd

SIGNALS = ["asleep", "rhr", "hrv", "rr"]


def pooled_sd(nights_by_person: dict[str, pd.DataFrame]) -> dict[str, float]:
    """Typical night-to-night swing, learned across ALL wearers (needs >=3 nights each)."""
    out = {}
    for col in SIGNALS:
        devs = []
        for d in nights_by_person.values():
            if len(d) >= 3:
                v = d[col].dropna()
                devs += list(v - v.median())
        out[col] = float(np.std(devs)) if devs else np.nan
    return out


def score_night(row: pd.Series, base: pd.Series, sd: dict[str, float]):
    """Return (score 20-100, sick_flag, z-scores). base = person's normal (median of OTHER nights)."""
    z = {}
    for c in SIGNALS:
        z[c] = (row[c] - base[c]) / sd[c] if pd.notna(row[c]) and pd.notna(base[c]) and sd[c] else 0.0
    penalty = (8 * max(0, z["rhr"]) + 8 * max(0, -z["hrv"]) + 8 * max(0, z["rr"])
               + 8 * max(0, -z["asleep"]) + (10 if row["asleep"] < 360 else 0))
    score = int(round(max(20, min(100, 95 - penalty))))
    sick = bool(z["rhr"] >= 1.5 and z["rr"] >= 1.5)
    return score, sick, {k: round(v, 2) for k, v in z.items()}


def score_person(nights: pd.DataFrame, sd: dict[str, float]) -> list[dict]:
    """Score every night of one person (leave-one-out baseline). Needs >=3 nights."""
    if len(nights) < 3:
        return []
    out = []
    for k, row in nights.iterrows():
        base = nights.drop(k)[SIGNALS].median()
        s, sick, z = score_night(row, base, sd)
        out.append({"date": row["date"], "score": s, "sick": sick, "z": z})
    return out


# --- Risk map: readiness x heat index (prototype rule, label as such in UI) ---
NWS_BANDS = [(0, 90, "Caution"), (90, 103, "Extreme caution"), (103, 125, "Danger"), (125, 999, "Extreme danger")]
WORK_REST = {"Caution": (50, 10), "Extreme caution": (40, 15), "Danger": (25, 15), "Extreme danger": None}


def effective_heat_index(heat_index_f: float, readiness: int) -> float:
    """Low readiness acts like a hotter day: +0.3 F per point below 75 (prototype rule)."""
    return heat_index_f + max(0, 75 - readiness) * 0.3


def zone(eff_hi: float) -> str:
    return next(name for lo, hi, name in NWS_BANDS if lo <= eff_hi < hi)


def work_plan(heat_index_f: float, readiness: int, sick: bool):
    """(zone, work_min, rest_min) or (zone, None, None) for light duty only."""
    z = zone(effective_heat_index(heat_index_f, readiness))
    if sick or WORK_REST[z] is None:
        return z, None, None
    return (z, *WORK_REST[z])
