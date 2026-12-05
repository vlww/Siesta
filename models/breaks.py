"""Personalized breaks (v3.1): two kinds instead of fixed work/rest blocks.

- Reset: fired by the existing next-break rule (check_alert: core on track to reach 38.0 C within 5 min,
  or HR over 180-age for 2 min). Ends when cleared (HR < 110), never before 2 minutes.
- Cool-down: a break that fires while core (est.) is within 0.3 C of 38.0, or while the heat is Extreme
  danger. At least 10 minutes; ends only when cleared AND the core estimate has stopped rising.
  (A bare 37.7 C trigger re-fired 2-3 min after every return, because the estimate falls only ~0.2 C in
  a 10-min cool-down, and it moved the validated minute-22 alert on S2 to minute 20. See STATUS.md.)

Employer-required breaks are a floor (work_every, rest_min), default none.
The validated rules in strain.py / ectemp.py are reused unchanged.
"""
from __future__ import annotations

import math
from dataclasses import dataclass

from models.ectemp import ectemp
from models.strain import CORE_LIMIT, RECOVERY_LIMIT, check_alert

COOLDOWN_MARGIN = 0.3          # C below the 38.0 limit
COOLDOWN_AT = CORE_LIMIT - COOLDOWN_MARGIN
RESET_MIN = 2                  # minutes
COOLDOWN_MIN = 10              # minutes
HR_REST = 68.0
RECOVERY = [155, 132, 110, 99]  # real heart rate by minute after stopping (ride 3, first break)


@dataclass
class Floor:
    """Employer-required minimum breaks: rest `rest_min` after every `work_every` minutes of work."""
    work_every: int | None = None
    rest_min: int = 0


def break_due(minutes, core, hr, age: int, extreme_heat: bool = False,
              worked_since_break: float = 0.0, floor: Floor | None = None):
    """(kind, reason) of the break due now, or None. kind = 'cooldown' | 'reset'.

    A break is due when the validated next-break rule fires (check_alert), when core (est.) is at the
    38.0 limit, or when the employer floor says so. It is a cool-down when core (est.) is within 0.3 C of
    38.0 or the heat is Extreme danger; otherwise a reset.
    """
    if not core:
        return None
    near = core[-1] >= COOLDOWN_AT or extreme_heat
    kind = "cooldown" if near else "reset"
    if core[-1] >= CORE_LIMIT and len(core) >= 6:
        return "cooldown", "Core temp at limit"
    reason = check_alert(minutes, core, hr, age)
    if reason:
        return kind, ("Heart rate high" if reason.startswith("Heart") else "Core temp rising")
    if floor and floor.work_every and worked_since_break >= floor.work_every:
        return kind, "Required break"
    return None


def break_over(kind: str, minutes_on_break: int, hr_now: float, core_now: float, core_prev: float | None) -> bool:
    cleared = hr_now < RECOVERY_LIMIT
    if kind == "cooldown":
        return minutes_on_break >= COOLDOWN_MIN and cleared and core_prev is not None and core_now <= core_prev
    return minutes_on_break >= RESET_MIN and cleared


def recovery_hr(k: int, start_hr: float | None = None) -> float:
    """Heart rate k minutes into a break: the real recovery for minutes 1-4, then the fitted curve toward rest."""
    if k <= len(RECOVERY):
        return float(RECOVERY[k - 1])
    tau = recovery_tau(RECOVERY)
    a = (RECOVERY[-1] - HR_REST) * math.exp(len(RECOVERY) / tau)
    return HR_REST + a * math.exp(-k / tau)


def recovery_tau(hrs, rest: float = HR_REST) -> float:
    """Least-squares time constant of HR(t) = rest + A e^(-t/tau), t = 1, 2, ... (same as Recovery.swift)."""
    pts = [(i + 1, math.log(h - rest)) for i, h in enumerate(hrs) if h - rest > 1]
    n = len(pts)
    mx = sum(p[0] for p in pts) / n
    my = sum(p[1] for p in pts) / n
    sxx = sum((p[0] - mx) ** 2 for p in pts)
    slope = sum((p[0] - mx) * (p[1] - my) for p in pts) / sxx
    return min(15.0, max(0.5, -1 / slope))


def simulate(work_hr, age: int = 20, extreme_heat: bool = False, floor: Floor | None = None):
    """Play a shift's working heart rate through the Siesta policy.

    Work minutes come from `work_hr` in order; when a break is due, break minutes are inserted with
    recovery heart rate until the break is over. Returns (timeline, breaks) where timeline rows are
    (minute, hr, core, on_break) and breaks are dicts {kind, reason, start, minutes, core_at_start}.
    """
    hr, on_break, breaks = [], [], []
    j, worked = 0, 0.0
    while j < len(work_hr):
        hr.append(float(work_hr[j]))
        on_break.append(False)
        j += 1
        worked += 1
        core = [c for c, _ in ectemp(hr)]
        mins = list(range(len(hr)))
        wi = [i for i, b in enumerate(on_break) if not b]   # rule sees working minutes only
        due = break_due([mins[i] for i in wi], [core[i] for i in wi], [hr[i] for i in wi], age,
                        extreme_heat, worked, floor)
        if due and j < len(work_hr):
            kind, reason = due
            b = {"kind": kind, "reason": reason, "start": len(hr), "core_at_start": round(core[-1], 3), "minutes": 0}
            k = 0
            while True:
                k += 1
                hr.append(recovery_hr(k))
                on_break.append(True)
                core = [c for c, _ in ectemp(hr)]
                if break_over(kind, k, hr[-1], core[-1], core[-2]) or k >= 30:
                    break
            if floor and floor.rest_min:
                while k < floor.rest_min:
                    k += 1
                    hr.append(recovery_hr(k))
                    on_break.append(True)
            b["minutes"] = k
            breaks.append(b)
            worked = 0.0
    core = [c for c, _ in ectemp(hr)]
    return [(i, h, c, ob) for i, (h, c, ob) in enumerate(zip(hr, core, on_break))], breaks


def fixed_rest(work_minutes: int, work: int = 25, rest: int = 15) -> int:
    """Rest minutes the old fixed plan (e.g. Danger 25/15) asks for over `work_minutes` of work."""
    return (max(0, work_minutes - 1) // work) * rest


# --- Today's plan: expected resets + planned cool-downs (prototype rule) ---
RESET_EVERY = {"Caution": 50, "Extreme caution": 40, "Danger": 25, "Extreme danger": 20}


def day_plan(zones_by_hour: dict[int, str], start: int = 8, end: int = 16, reset_len: int = 3,
             floor: Floor | None = None) -> list[dict]:
    """Expected breaks across a shift. Resets come every RESET_EVERY[zone] minutes of work and last
    `reset_len` (the person's learned clearing time, at least 2). In Danger every other break is a planned
    cool-down; in Extreme danger every break is one."""
    reset_len = max(RESET_MIN, reset_len)
    out, t, n = [], start * 60, 0
    last_zone = None
    while t < end * 60:
        z = zones_by_hour.get(t // 60, last_zone or "Caution")
        last_zone = z
        every = RESET_EVERY[z]
        if floor and floor.work_every:
            every = min(every, floor.work_every)
        w_end = min(end * 60, t + every)
        out.append({"start": t, "end": w_end, "kind": "work", "zone": z})
        t = w_end
        if t >= end * 60:
            break
        n += 1
        cool = z == "Extreme danger" or (z == "Danger" and n % 2 == 0)
        length = COOLDOWN_MIN if cool else reset_len
        if floor and floor.rest_min:
            length = max(length, floor.rest_min)
        r_end = min(end * 60, t + length)
        out.append({"start": t, "end": r_end, "kind": "cooldown" if cool else "reset", "zone": z})
        t = r_end
    return out
