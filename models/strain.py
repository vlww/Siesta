"""Live heat strain: Army core-temp estimate, strain index, alert rules.

- ectemp(): US Army ECTemp Kalman filter (Buller et al.), core temp from 1-min HR.
  Published accuracy: RMSE ~0.30 C, within +/-0.5 C ~85% of the time.
- psi(): Physiological Strain Index 0-10 (Moran 1998). Bands: <5 low, 5-7 moderate,
  7-9 high, 9+ very high.
- check_alert(): the break-alert rule validated on the two-hoodie ride (fires at minute 22,
  five minutes before core est. crossed 38.0 C).
"""
from models.ectemp import ectemp  # noqa: F401  (Kalman filter lives there)

CT0 = 37.1      # starting core temp assumption
CORE_LIMIT = 38.0   # NIOSH/ACGIH design limit, workers not used to heat
CORE_STOP = 38.5    # ACGIH stop criterion
RECOVERY_LIMIT = 110  # ACGIH: HR 1 min after peak effort should be under this


def psi(core_c: float, hr: float, hr_rest: float = 68, ct0: float = CT0) -> float:
    v = 5 * (core_c - ct0) / (39.5 - ct0) + 5 * (hr - hr_rest) / (180 - hr_rest)
    return max(0.0, min(10.0, v))


def hr_limit(age: int) -> int:
    """ACGIH: stop if HR stays above 180 - age for several minutes."""
    return 180 - age


def check_alert(minutes, core, hr, age: int):
    """Given minute series so far, return None or a reason string for a break alert.

    Rule: core est. on track to reach 38.0 C within 5 min (slope over last 5 min),
    or HR above 180-age for 2 consecutive minutes.
    """
    i = len(core) - 1
    L = hr_limit(age)
    if i >= 1 and hr[i] > L and hr[i - 1] > L:
        return f"Heart rate above {L} for 2 minutes"
    if i >= 5 and core[i] < CORE_LIMIT:
        slope = (core[i] - core[i - 5]) / (minutes[i] - minutes[i - 5])
        if slope > 0 and (CORE_LIMIT - core[i]) / slope <= 5:
            eta = (CORE_LIMIT - core[i]) / slope
            return f"On track to reach {CORE_LIMIT} C core in ~{max(1, round(eta))} min"
    return None


def cleared_to_return(hr_now: float) -> bool:
    return hr_now < RECOVERY_LIMIT
