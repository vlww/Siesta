"""Live strain hub behind WS /ws/live.

Phones (or a replay client) publish readings; the hub aggregates them to 1-minute heart rate,
runs ECTemp + PSI + check_alert, broadcasts state to dashboards, and sends {"cmd":"alert"} /
{"cmd":"cleared"} to phones so the band buzzes red / glows green.

Message formats (JSON):
  phone -> hub   {"t": <seconds>, "hr": 143, "hrv"?: .., "rr"?: ..}        raw reading (bucketed by minute)
                 {"t": <seconds>, "hr": 143, "agg": "min"}                  an already-aggregated minute
                 {"type": "profile", "age": 20}
                 {"type": "start"} | {"type": "stop"} | {"type": "break"} | {"type": "ignore"}
                 {"type": "collapse"}                                        phone saw impact + stillness
  dash -> hub    {"cmd": "replay", "ride": "S2", "speed": 4} | {"cmd": "stop"} | {"cmd": "break"} | {"cmd": "reset"}
  hub -> phone   {"cmd": "alert", "reason": ".."} | {"cmd": "cleared"} | {"type": "state", ...}
  hub -> dash    {"type": "state", ...} | {"type": "event", ...}
"""
from __future__ import annotations

import asyncio
import json
import logging
import math
import time
from dataclasses import dataclass, field

from fastapi import WebSocket

from backend.config import DATA, DEFAULT_AGE
from models.strain import CORE_LIMIT, check_alert, cleared_to_return, ectemp, hr_limit, psi

log = logging.getLogger("siesta.live")
RECOVERY = [155, 132, 110, 99]   # ride 3 break: HR by minute after stopping (real data)
HR_REST = 68


def psi_band(v: float) -> str:
    return "Very high" if v >= 9 else "High" if v >= 7 else "Moderate" if v >= 5 else "Low"


@dataclass
class Session:
    source: str = "none"            # "band", "replay", "none"
    ride: str | None = None
    age: int = DEFAULT_AGE
    minutes: list[float] = field(default_factory=list)
    hr: list[float] = field(default_factory=list)
    core: list[float] = field(default_factory=list)
    core_sd: list[float] = field(default_factory=list)
    status: str = "idle"            # idle | working | alert | break | cleared
    reason: str | None = None
    alerts: int = 0
    log: list[dict] = field(default_factory=list)
    bucket_min: int | None = None
    bucket: list[float] = field(default_factory=list)
    t0: float | None = None
    last_hrv: float | None = None
    last_rr: float | None = None
    break_hr: list[float] = field(default_factory=list)

    def snapshot(self) -> dict:
        i = len(self.hr) - 1
        core = self.core[i] if i >= 0 else None
        hr = self.hr[i] if i >= 0 else None
        v = psi(core, hr, HR_REST) if i >= 0 else None
        eta = None
        if i >= 5 and core is not None and core < CORE_LIMIT:
            slope = (self.core[i] - self.core[i - 5]) / max(1e-9, self.minutes[i] - self.minutes[i - 5])
            if slope > 0:
                eta = round((CORE_LIMIT - core) / slope, 1)
        return {
            "type": "state", "source": self.source, "ride": self.ride, "status": self.status,
            "reason": self.reason, "minute": self.minutes[i] if i >= 0 else None, "hr": hr,
            "hrv": self.last_hrv, "rr": self.last_rr,
            "core_est": round(core, 3) if core is not None else None,
            "core_sd": round(self.core_sd[i], 3) if i >= 0 else None,
            "psi": round(v, 2) if v is not None else None, "psi_band": psi_band(v) if v is not None else None,
            "eta_38_min": eta, "hr_limit": hr_limit(self.age), "age": self.age,
            "path": [[m, round(c, 3), h] for m, c, h in zip(self.minutes, self.core, self.hr)],
            "break_hr": self.break_hr, "log": self.log[-30:], "ts": time.time(),
        }


class Hub:
    def __init__(self) -> None:
        self.phones: set[WebSocket] = set()
        self.dashes: set[WebSocket] = set()
        self.s = Session()
        self.replay_task: asyncio.Task | None = None
        self.lock = asyncio.Lock()

    # ------------------------------------------------------------ transport
    async def _send(self, ws: WebSocket, msg: dict) -> None:
        try:
            await ws.send_text(json.dumps(msg))
        except Exception:  # noqa: BLE001
            self.phones.discard(ws)
            self.dashes.discard(ws)

    async def to_phones(self, msg: dict) -> None:
        await asyncio.gather(*[self._send(w, msg) for w in list(self.phones)])

    async def to_dashes(self, msg: dict) -> None:
        await asyncio.gather(*[self._send(w, msg) for w in list(self.dashes)])

    async def broadcast_state(self) -> None:
        snap = self.s.snapshot()
        await self.to_dashes(snap)
        await self.to_phones(snap)

    def note(self, msg: str) -> None:
        m = self.s.minutes[-1] if self.s.minutes else None
        self.s.log.append({"minute": m, "msg": msg, "ts": time.time()})
        log.info("live: %s", msg)

    # ------------------------------------------------------------ model step
    def reset(self, source: str = "none", ride: str | None = None) -> None:
        age = self.s.age
        self.s = Session(source=source, ride=ride, age=age)

    async def add_minute(self, minute: float, hr: float) -> None:
        s = self.s
        if s.status == "idle":
            s.status = "working"
            self.note(f"Shift started ({s.source}{' ' + s.ride if s.ride else ''}).")
        s.minutes.append(float(minute))
        s.hr.append(float(hr))
        est = ectemp(s.hr)   # full re-run keeps the filter exact; 1-min series are short
        s.core = [c for c, _ in est]
        s.core_sd = [float(sd) for _, sd in est]
        if len(s.core) >= 2 and s.core[-2] < CORE_LIMIT <= s.core[-1]:
            self.note("Core temp (est.) crossed 38.0 °C.")

        if s.status in ("working", "cleared"):
            reason = check_alert(s.minutes, s.core, s.hr, s.age)
            if reason and (s.status == "working" or self._rearmed()):
                s.status, s.reason = "alert", reason
                s.alerts += 1
                self.note(f"Break alert at minute {int(minute)}: {reason}.")
                now = {"core_est": round(s.core[-1], 3), "hr": float(hr), "psi": round(psi(s.core[-1], hr, HR_REST), 2)}
                await self.to_phones({"cmd": "alert", "reason": reason, "minute": minute, **now})
                await self.to_dashes({"type": "event", "event": "alert", "reason": reason, "minute": minute})
        elif s.status in ("alert", "break"):
            if s.status == "break":
                s.break_hr.append(float(hr))
            if cleared_to_return(hr):   # under 110: cleared (also if they stopped without tapping "break")
                s.status, s.reason = "cleared", None
                self.note(f"Cleared to go back: heart rate {int(hr)} is under 110.")
                await self.to_phones({"cmd": "cleared", "hr": hr, "minute": minute})
                await self.to_dashes({"type": "event", "event": "cleared", "hr": hr, "minute": minute})
        await self.broadcast_state()

    def _rearmed(self) -> bool:
        """After a cleared break, allow a new alert only once 5 more working minutes have passed."""
        last = next((e["minute"] for e in reversed(self.s.log) if e["msg"].startswith("Cleared")), None)
        return last is None or (self.s.minutes[-1] - last) >= 5

    async def start_break(self) -> None:
        if self.s.status in ("alert", "working"):
            self.s.status = "break"
            self.s.break_hr = []
            self.note("Break started.")
            await self.to_dashes({"type": "event", "event": "break"})
            await self.broadcast_state()

    async def reading(self, msg: dict) -> None:
        hr = msg.get("hr")
        if hr is None or (isinstance(hr, float) and math.isnan(hr)) or hr <= 0:
            return   # 0 = not measured
        if msg.get("hrv"):
            self.s.last_hrv = msg["hrv"]
        if msg.get("rr"):
            self.s.last_rr = msg["rr"]
        t = float(msg.get("t", time.time()))
        if self.s.t0 is None:
            self.s.t0 = t
        if msg.get("agg") == "min":
            minute = msg["minute"] if "minute" in msg else round((t - self.s.t0) / 60, 2)
            await self.add_minute(minute, hr)
            return
        m = int((t - self.s.t0) // 60)
        if self.s.bucket_min is None:
            self.s.bucket_min = m
        if m != self.s.bucket_min and self.s.bucket:
            avg = sum(self.s.bucket) / len(self.s.bucket)
            done = self.s.bucket_min
            self.s.bucket, self.s.bucket_min = [], m
            await self.add_minute(done, avg)
        self.s.bucket.append(float(hr))

    # ------------------------------------------------------------ server-side replay (dashboard fallback)
    async def replay(self, ride: str, speed: float = 2.0) -> None:
        rides = json.loads((DATA / "rides_minute.json").read_text())
        rows = rides[ride]
        self.reset("replay", ride)
        await self.broadcast_state()
        delay = max(0.05, 1.0 / max(0.1, speed))
        for r in rows:
            while self.s.status == "alert":          # hold the ride while the alert waits for a decision
                await asyncio.sleep(0.1)
            if self.s.status == "break":
                await self.play_recovery(delay)
                continue
            await self.add_minute(r[0], r[2])
            await asyncio.sleep(delay)
        self.note("Replay finished.")
        await self.broadcast_state()

    async def play_recovery(self, delay: float) -> None:
        start = self.s.minutes[-1] if self.s.minutes else 0
        for k, h in enumerate(RECOVERY, start=1):
            await self.add_minute(start + k, h)
            await asyncio.sleep(delay)
            if self.s.status != "break":
                break

    def cancel_replay(self) -> None:
        if self.replay_task and not self.replay_task.done():
            self.replay_task.cancel()
        self.replay_task = None

    # ------------------------------------------------------------ socket handlers
    async def handle(self, ws: WebSocket, role: str, source: str) -> None:
        group = self.dashes if role == "dashboard" else self.phones
        group.add(ws)
        await self._send(ws, self.s.snapshot())
        try:
            while True:
                msg = json.loads(await ws.receive_text())
                async with self.lock:
                    await self.dispatch(msg, role, source)
        finally:
            group.discard(ws)

    async def dispatch(self, msg: dict, role: str, source: str) -> None:
        cmd = msg.get("cmd") or msg.get("type")
        if cmd == "replay":
            self.cancel_replay()
            self.replay_task = asyncio.create_task(self.replay(msg.get("ride", "S2"), float(msg.get("speed", 2))))
        elif cmd in ("stop", "reset"):
            self.cancel_replay()
            self.reset()
            await self.broadcast_state()
        elif cmd == "start":
            self.cancel_replay()
            self.reset("replay" if source == "replay" else "band", msg.get("ride"))
            await self.broadcast_state()
        elif cmd == "profile":
            if isinstance(msg.get("age"), (int, float)) and 10 < msg["age"] < 100:
                self.s.age = int(msg["age"])
            await self.broadcast_state()
        elif cmd == "break":
            await self.start_break()
        elif cmd == "ignore":
            self.s.status = "working"
            self.note("Alert ignored.")
            await self.broadcast_state()
        elif cmd == "collapse":
            self.note("Possible collapse detected on the phone (impact, then stillness).")
            await self.to_dashes({"type": "event", "event": "collapse"})
        elif cmd == "emergency":
            await self.to_dashes({"type": "event", "event": "emergency", **{k: msg.get(k) for k in ("status",)}})
        elif "hr" in msg:
            if self.s.source == "none":
                self.s.source = "replay" if source == "replay" else "band"
            await self.reading(msg)


hub = Hub()
