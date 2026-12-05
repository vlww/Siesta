"""v3.1 personalized breaks on the real ride data (S2 two hoodies, S3 two hoodies with breaks)."""
import json

import pytest

from backend.config import DATA
from models import breaks as B
from models.ectemp import ectemp

RIDES = DATA / "rides_minute.json"
pytestmark = pytest.mark.skipif(not RIDES.exists(), reason="data/rides_minute.json missing")


def work_hr(key):
    return [r[2] for r in json.loads(RIDES.read_text())[key] if r[6] != "break"]


def test_s2_breaks_before_38():
    tl, br = B.simulate(work_hr("S2"))
    first = br[0]
    assert first["start"] == 23                       # after minute 22, the validated alert minute
    assert first["core_at_start"] < 38.0
    raw = [c for c, _ in ectemp(work_hr("S2"))]
    crossed = next(i for i, c in enumerate(raw) if c >= 38.0)
    assert first["start"] < crossed                   # without a break S2 crosses 38.0 at minute 27
    assert max(c for _, _, c, _ in tl) < 38.0         # with Siesta's breaks it never does


def test_s3_rests_less_than_fixed_plan_at_same_heat():
    work = work_hr("S3")
    _, br = B.simulate(work)
    siesta = sum(b["minutes"] for b in br)
    fixed = B.fixed_rest(len(work), 25, 15)           # old Danger plan: 25 work / 15 rest
    assert fixed == 15 and siesta < fixed, (siesta, fixed)


def test_break_lengths():
    assert not B.break_over("reset", 1, 100, 37.5, 37.6)          # 2-min minimum
    assert B.break_over("reset", 2, 100, 37.5, 37.6)
    assert not B.break_over("reset", 3, 115, 37.5, 37.6)          # not cleared
    assert not B.break_over("cooldown", 9, 90, 37.5, 37.6)        # 10-min minimum
    assert not B.break_over("cooldown", 12, 90, 37.62, 37.6)      # core still rising
    assert B.break_over("cooldown", 10, 90, 37.5, 37.6)


def test_kind_follows_core_and_heat():
    m = list(range(8))
    core = [37.1, 37.15, 37.2, 37.3, 37.4, 37.5, 37.6, 37.65]
    hr = [150] * 8
    assert B.break_due(m, core, hr, 20)[0] == "reset"
    assert B.break_due(m, core, hr, 20, extreme_heat=True)[0] == "cooldown"
    assert B.break_due(m, core[:-1] + [37.75], hr, 20)[0] == "cooldown"


def test_employer_floor_default_none_and_enforced():
    assert B.Floor().work_every is None
    _, br = B.simulate([110] * 70, floor=B.Floor(work_every=30, rest_min=5))
    assert [b["reason"] for b in br] == ["Required break", "Required break"] and all(b["minutes"] >= 5 for b in br)


def test_day_plan_resets_and_cooldowns():
    plan = B.day_plan({h: "Danger" for h in range(8, 16)})
    kinds = [b["kind"] for b in plan if b["kind"] != "work"]
    assert "reset" in kinds and "cooldown" in kinds
    assert all(b["end"] - b["start"] == 10 for b in plan if b["kind"] == "cooldown")
    rest = sum(b["end"] - b["start"] for b in plan if b["kind"] != "work")
    from backend.main import plan_blocks   # old fixed blocks at the same heat
    hours = [{"hour": h, "hi": 110} for h in range(8, 17)]
    old = sum(b["end"] - b["start"] for b in plan_blocks(hours, 80, False) if b["kind"] == "rest")
    assert rest < old
