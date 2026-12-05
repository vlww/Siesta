"""Crew biometrics: bucketed walk of /v1/biometrics, incremental view, privacy, health check."""
import asyncio

from fastapi.testclient import TestClient

from backend import biometrics as bm
from backend.main import app

MIN = 60_000


def fake_api(rows_by_user, page=50):
    calls = []

    async def get(path, user_id, limit, **kw):
        cur = kw["last-timestamp"]
        calls.append(cur)
        rows = [r for r in rows_by_user[user_id] if r["timestamp"] >= cur][:min(page, limit)]
        return {"data": rows}
    return get, calls


def test_dense_wearer_one_call_per_bucket_and_zero_is_missing():
    t0 = 1_000_000 * bm.BUCKET_MS
    rows = [{"timestamp": t0 + i * 8000, "bpm": 0 if i % 10 == 0 else 80 + (i // 40)} for i in range(450)]  # 1 h @ 8 s
    get, calls = fake_api({"u": rows})
    b = asyncio.run(bm.fetch_user(get, "u", t0, t0 + 3600_000))
    assert len(calls) <= 14                       # ~12 buckets, not 450/50 = 9 pages per bucket walk
    assert all(v[1] > 0 for v in b.values())       # 0 bpm rows are not counted
    assert all(k % bm.BUCKET_MS == 0 for k in b)


def test_sparse_wearer_pages_through_everything():
    t0 = 1_000_000 * bm.BUCKET_MS
    rows = [{"timestamp": t0 + i * 2 * MIN, "bpm": 60} for i in range(180)]   # 6 h @ 2 min
    get, calls = fake_api({"u": rows})
    b = asyncio.run(bm.fetch_user(get, "u", t0, t0 + 7 * 3600_000))
    assert sum(v[1] for v in b.values()) == 180
    assert len(calls) <= 5


def test_view_is_numbers_only_and_last_six_hours():
    c = bm.BioCache.__new__(bm.BioCache)
    t0 = 1_000_000 * bm.BUCKET_MS
    c.users = {"id-a": {"buckets": {t0 + i * bm.BUCKET_MS: [70.0 * 2, 2, t0 + i * bm.BUCKET_MS + 1] for i in range(120)}}}
    c.fetched_at = None
    v = c.view(["id-a", "id-b"])
    a, b = v["wearers"]
    assert a["w"] == 1 and b["w"] == 2 and b["points"] == []
    assert set(a) == {"w", "points", "last_ts"}           # no ids, names or emails
    assert len(a["points"]) == bm.WINDOW_H * 12 + 1 and a["points"][-1][1] == 70.0
    assert v["fresh"] is False


def test_endpoints_render_without_network():
    with TestClient(app) as c:
        r = c.get("/api/crew/biometrics")
        assert r.status_code == 200 and "wearers" in r.json()
        h = c.get("/api/health").json()
        assert h["backend"] is True and set(h) >= {"phone", "band", "api", "twilio"}
        assert "key" not in str(h).lower()
