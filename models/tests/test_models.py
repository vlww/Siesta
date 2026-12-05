"""Regression tests for the validated models. Ride data lives in data/ (gitignored);
an embedded copy of the S2 heart-rate series keeps the alert test runnable without it."""
import json
from pathlib import Path

import pandas as pd
import pytest

from models.readiness import work_plan, zone, effective_heat_index, score_night, pooled_sd, score_person
from models.strain import ectemp, check_alert, psi, hr_limit, cleared_to_return

ROOT = Path(__file__).resolve().parents[2]
RIDES = ROOT / "data" / "rides_minute.json"

# S2 (two hoodies) heart rate by minute, copied from data/rides_minute.json
S2_HR = [125.5, 129.0, 137.5, 141.0, 149.0, 144.0, 144.0, 150.0, 146.0, 149.0, 155.0, 158.0, 156.5,
         150.0, 151.0, 150.0, 154.0, 158.0, 158.0, 163.0, 155.0, 157.0, 164.0, 164.5, 164.0, 168.0,
         166.0, 164.0, 162.0, 159.5, 163.0]


def first_alert(hr, age=20):
    core = [c for c, _ in ectemp(hr)]
    mins = list(range(len(hr)))
    for i in range(len(hr)):
        reason = check_alert(mins[: i + 1], core[: i + 1], hr[: i + 1], age)
        if reason:
            return i, reason
    return None, None


def test_work_plan_regression():
    assert work_plan(104, 58, False) == ("Danger", 25, 15)


def test_work_plan_sick_and_extreme():
    assert work_plan(104, 90, True) == ("Danger", None, None)
    assert work_plan(130, 90, False) == ("Extreme danger", None, None)
    assert work_plan(85, 90, False) == ("Caution", 50, 10)


def test_low_readiness_acts_like_hotter_day():
    assert effective_heat_index(100, 75) == 100
    assert effective_heat_index(100, 55) == pytest.approx(106)
    assert zone(effective_heat_index(100, 55)) == "Danger"


def test_alert_fires_at_minute_22_on_s2():
    minute, reason = first_alert(S2_HR)
    assert minute == 22
    assert "38.0" in reason


@pytest.mark.skipif(not RIDES.exists(), reason="data/ not present")
def test_alert_minute_22_from_data_file_and_core_matches():
    rides = json.loads(RIDES.read_text())
    hr = [r[2] for r in rides["S2"]]
    assert hr == S2_HR
    core = [c for c, _ in ectemp(hr)]
    for r, c in zip(rides["S2"], core):
        assert c == pytest.approx(r[4], abs=0.002)
    assert first_alert(hr)[0] == 22


def test_tshirt_ride_alerts_much_later_than_hoodies():
    if not RIDES.exists():
        pytest.skip("data/ not present")
    hr = [r[2] for r in json.loads(RIDES.read_text())["S1b"]]
    assert first_alert(hr)[0] >= 29   # T-shirt: only at the very end of 30 min


def test_psi_bounds_and_limits():
    assert psi(37.1, 68) == 0
    assert psi(39.5, 180) == 10
    assert 0 <= psi(38.0, 160) <= 10
    assert hr_limit(20) == 160


def test_cleared_to_return_uses_ride3_recovery():
    recovery = [155, 132, 110, 99]
    assert [cleared_to_return(h) for h in recovery] == [False, False, False, True]


def test_readiness_scoring():
    nights = pd.DataFrame({"date": list("abcd"), "asleep": [480, 470, 490, 300],
                           "rhr": [50, 51, 50, 58], "hrv": [80, 78, 82, 50], "rr": [15, 15.1, 15, 16.5]})
    sd = pooled_sd({"x": nights})
    out = score_person(nights, sd)
    assert len(out) == 4
    assert out[-1]["score"] < out[0]["score"]
    assert all(20 <= o["score"] <= 100 for o in out)
    s, sick, z = score_night(nights.iloc[3], nights.iloc[:3][["asleep", "rhr", "hrv", "rr"]].median(),
                             {"asleep": 129.47, "rhr": 2.93, "hrv": 15.18, "rr": 0.39})
    assert sick and s == 20
