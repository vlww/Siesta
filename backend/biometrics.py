"""Everyone's real heart rate today, from GET /v1/biometrics (Sensor Bio REST, HTTP/2), cached.

- Pages hold at most 50 rows and density varies by wearer (one row every ~2 min to every ~8 s), so the walk
  is bucketed: each page is folded into 5-minute buckets and the cursor jumps to the next bucket. That is
  one call per 5 minutes of data for dense wearers instead of one per 50 rows.
- Incremental: each refresh (every 5 min) fetches only after the last bucket already cached.
- Disk cache (data/biometrics_cache.json, gitignored) so the console renders from cache if the network drops.
- Privacy: only the user id (to map to "Wearer N") and numbers are kept. Names and emails never enter.
"""
from __future__ import annotations

import asyncio
import datetime as dt
import json
import logging
import os
import time
from typing import Awaitable, Callable

from backend.config import DATA, SENSORBIO_BASE, env

log = logging.getLogger("siesta.bio")
CACHE_FILE = DATA / "biometrics_cache.json"
BUCKET_MS = 5 * 60_000
WINDOW_H = 6            # what the console draws: the most recent ~6 hours of each wearer's data
REFRESH_S = 300
MAX_CALLS = 240         # per wearer per refresh (a full day of dense data is ~200 buckets)
FRESH_S = 15 * 60       # "API data fresh" on the presenter health check

Get = Callable[..., Awaitable[dict | None]]


def bucket_of(ts_ms: int) -> int:
    return ts_ms - ts_ms % BUCKET_MS


async def fetch_user(get: Get, uid: str, since_ms: int, now_ms: int, max_calls: int = MAX_CALLS) -> dict[int, list]:
    """Walk /v1/biometrics forward from since_ms; return {bucket_start_ms: [sum_bpm, n, last_ts]}. 0 = not measured."""
    buckets: dict[int, list] = {}
    cursor = since_ms
    for _ in range(max_calls):
        body = await get("/v1/biometrics", user_id=uid, **{"last-timestamp": cursor, "limit": 50}) or {}
        rows = body.get("data") or []
        if not rows:
            break
        first = last = None
        for r in rows:
            ts = int(r.get("timestamp") or 0)
            if not ts:
                continue
            first = ts if first is None else min(first, ts)
            last = ts if last is None else max(last, ts)
            bpm = r.get("bpm") or 0
            if bpm > 0:
                b = buckets.setdefault(bucket_of(ts), [0.0, 0, 0])
                b[0] += float(bpm)
                b[1] += 1
                b[2] = max(b[2], ts)
        if last is None or last >= now_ms:
            break
        # next call: after this page, and at least the next 5-minute bucket (skip the rest of a dense bucket)
        cursor = max(last + 1, bucket_of(first) + BUCKET_MS)
    return buckets


class BioCache:
    def __init__(self) -> None:
        self.users: dict[str, dict] = {}       # uid -> {"buckets": {start: [sum, n, last_ts]}}
        self.fetched_at: float | None = None
        self.error: str | None = None
        self.task: asyncio.Task | None = None
        self.load()

    # ---- disk
    def load(self) -> None:
        try:
            d = json.loads(CACHE_FILE.read_text())
            self.users = {u: {"buckets": {int(k): v for k, v in x["buckets"].items()}} for u, x in d["users"].items()}
            self.fetched_at = d.get("fetched_at")
        except (OSError, ValueError, KeyError):
            pass

    def save(self) -> None:
        try:
            CACHE_FILE.write_text(json.dumps({"fetched_at": self.fetched_at, "users": {
                u: {"buckets": {str(k): v for k, v in x["buckets"].items()}} for u, x in self.users.items()}}))
        except OSError as e:
            log.warning("biometrics cache not saved (%s)", type(e).__name__)

    # ---- network
    async def refresh(self, ids: list[str]) -> None:
        import httpx

        key = env("SENSORBIO_API_KEY")
        if not key:
            return
        now_ms = int(time.time() * 1000)
        midnight = dt.datetime.combine(dt.date.today(), dt.time()).timestamp() * 1000
        start = int(min(midnight, now_ms - 8 * 3600_000))     # today, or at least the last 8 hours
        async with httpx.AsyncClient(http2=True, base_url=SENSORBIO_BASE, timeout=30,
                                     headers={"Authorization": f"APIKey {key}"}) as c:
            sem = asyncio.Semaphore(6)

            async def get(path: str, **params):
                async with sem:
                    r = await c.get(path, params=params)
                if r.status_code == 204 or not r.content:
                    return None
                r.raise_for_status()
                return r.json()

            async def one(uid: str):
                old = self.users.get(uid, {}).get("buckets", {})
                old = {k: v for k, v in old.items() if k >= start - BUCKET_MS}      # keep today only
                since = max([start] + [v[2] + 1 for v in old.values()])
                try:
                    new = await fetch_user(get, uid, since, now_ms)
                except Exception as e:  # noqa: BLE001  (keep what we had; never log the key)
                    log.warning("biometrics %s… failed (%s)", uid[:4], type(e).__name__)
                    new = {}
                for k, v in new.items():
                    if k in old and old[k][2] < v[2]:
                        old[k] = [old[k][0] + v[0], old[k][1] + v[1], v[2]]
                    elif k not in old:
                        old[k] = v
                self.users[uid] = {"buckets": old}

            await asyncio.gather(*[one(u) for u in ids])
        self.fetched_at = time.time()
        self.error = None
        self.save()

    async def loop(self, ids_fn: Callable[[], list[str]]) -> None:
        while True:
            try:
                t0 = time.time()
                await self.refresh(ids_fn())
                log.info("biometrics refreshed: %d wearers in %.1f s", len(self.users), time.time() - t0)
            except Exception as e:  # noqa: BLE001
                self.error = type(e).__name__
                log.warning("biometrics refresh failed (%s); serving cache", self.error)
            await asyncio.sleep(REFRESH_S)

    def start(self, ids_fn: Callable[[], list[str]]) -> None:
        if os.environ.get("PYTEST_CURRENT_TEST"):
            return                                  # tests never call the real API
        if env("SENSORBIO_API_KEY") and self.task is None:
            self.task = asyncio.create_task(self.loop(ids_fn))

    # ---- public view (numbers only)
    def view(self, ids: list[str]) -> dict:
        out = []
        for i, uid in enumerate(ids, start=1):
            b = self.users.get(uid, {}).get("buckets", {})
            if not b:
                out.append({"w": i, "points": [], "last_ts": None})
                continue
            last = max(v[2] for v in b.values())
            lo = last - WINDOW_H * 3600_000
            pts = [[k + BUCKET_MS // 2, round(v[0] / v[1], 1)] for k, v in sorted(b.items()) if v[1] and k + BUCKET_MS >= lo]
            out.append({"w": i, "points": pts, "last_ts": last})
        age = time.time() - self.fetched_at if self.fetched_at else None
        return {"fetched_at": self.fetched_at, "fresh": age is not None and age < FRESH_S, "window_h": WINDOW_H,
                "bucket_min": BUCKET_MS // 60_000, "wearers": out}


bio = BioCache()
