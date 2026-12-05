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

from backend.config import DATA, DEFAULT_AGE, env
from models.strain import CORE_LIMIT, check_alert, cleared_to_return, ectemp, hr_limit, psi

log = logging.getLogger("siesta.live")
RECOVERY = [155, 132, 110, 99]   # ride 3 break: HR by minute after stopping (real data)
HR_REST = 68
SAFETY_BUFFER_MIN = 5            # predicted next break = minutes to the limit minus this buffer
SPEEDS = {1: 1, 2: 15, 3: 30, 4: 60}   # presenter keys 1-4: shift minutes per real minute


def live_source() -> str:
    """Server config only: LIVE_SOURCE=band|replay. With replay the backend plays the recorded shift as if live."""
    return "replay" if env("LIVE_SOURCE", "band").lower() == "replay" else "band"


def strain_zone(v: float) -> str:
    return "very high" if v >= 9 else "high" if v >= 7 else "moderate" if v >= 5 else "low"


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
    # next break
    work_min: int | None = None     # planned work block (from readiness + heat index), None = no plan
    rest_min: int | None = None
    block_start: float = 0.0        # shift minute the current work block began
    next_break: float | None = None # smoothed: only moves down within a work block
    strain_hist: list[float] = field(default_factory=list)   # heat strain per minute (for the stripes)
    on_break: list[bool] = field(default_factory=list)       # per minute: was it a break minute
    speed: float = 1.0              # shift minutes per real minute (1 when live)
    last_ts: float | None = None    # wall time of the last minute added (stale check)
    band: dict = field(default_factory=lambda: {"connected": None, "worn": None, "battery": None})
    checkin: bool = False           # "Are you OK?" running on the phone
    escalation: str | None = None   # None | "lead" (crew lead notified) | "calling" (calling the contact)
    alerts_log: list[dict] = field(default_factory=list)
    started_at: float = field(default_factory=time.time)
    core_v: list[float] = field(default_factory=list)

    def cone(self, minutes: int = 10) -> list[list[float]]:
        """Projected core temp for the next 10 min (heart rate continues its 3-min slope), mean ± 1.96·√v."""
        from models.ectemp import ectemp  # noqa: F401
        if len(self.hr) < 4 or not self.core_v:
            return []
        b2, b1, b0, gamma, sigma = -4.5714, 384.4286, -7887.1, 0.022 ** 2, 18.88
        ct, vm, vc = self.core[-1], self.core_v[-1], self.core_v[-1]
        slope = (self.hr[-1] - self.hr[-4]) / 3
        m0 = self.minutes[-1]
        out = [[m0, round(ct, 3), round(ct - 1.96 * vc ** .5, 3), round(ct + 1.96 * vc ** .5, 3)]]
        for k in range(1, minutes + 1):
            h = min(200, max(50, self.hr[-1] + slope * k))
            vm += gamma
            c = b2 * ct * ct + b1 * ct + b0
            dc = 2 * b2 * ct + b1
            K = vm * dc / (dc * dc * vm + sigma * sigma)
            ct += K * (h - c)
            vm = (1 - K * dc) * vm
            vc += gamma * 4
            w = 1.96 * vc ** .5
            out.append([m0 + k, round(ct, 3), round(ct - w, 3), round(ct + w, 3)])
        return out

    def raw_next_break(self) -> tuple[float | None, float | None, float | None]:
        """(next break, planned, predicted) in minutes, from the current minute; None where unknown."""
        i = len(self.hr) - 1
        if i < 0:
            return None, None, None
        planned = None
        if self.work_min is not None:
            planned = self.work_min - (self.minutes[i] - self.block_start)
        predicted = None
        L = hr_limit(self.age)
        if i >= 1 and self.hr[i] > L and self.hr[i - 1] > L:
            predicted = 0.0
        elif i >= 5 and self.core[i] >= CORE_LIMIT:
            predicted = 0.0
        elif i >= 5:
            slope = (self.core[i] - self.core[i - 5]) / max(1e-9, self.minutes[i] - self.minutes[i - 5])
            if slope > 0:
                predicted = (CORE_LIMIT - self.core[i]) / slope - SAFETY_BUFFER_MIN
        vals = [v for v in (planned, predicted) if v is not None]
        nb = max(0.0, min(vals)) if vals else None
        return nb, planned, predicted

    def cleared_in(self) -> float | None:
        """During a break: minutes until heart rate is under 110, from the recovery trend."""
        if self.status != "break" or not self.break_hr:
            return None
        hr = self.break_hr[-1]
        if hr < 110:
            return 0.0
        drop = (self.break_hr[-2] - hr) if len(self.break_hr) >= 2 else 20.0
        drop = max(drop, 5.0)
        return float(math.ceil((hr - 109) / drop))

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
            # product-facing fields (v2 front ends read only these)
            "worker": "Wearer 5", "shift_state": self.shift_state(), "heart_rate": hr,
            "core_temp": round(core, 2) if core is not None else None,
            "strain": round(v, 1) if v is not None else None, "strain_zone": strain_zone(v) if v is not None else None,
            "next_break_min": round(self.next_break, 2) if self.next_break is not None else None,
            "work_min": self.work_min, "rest_min": self.rest_min, "block_start": self.block_start,
            "cleared_in_min": self.cleared_in(), "hr_cap": hr_limit(self.age),
            "stripes": [{"s": round(x, 1), "rest": b} for x, b in zip(self.strain_hist, self.on_break)],
            "rate": self.speed, "last_reading_age_s": round(time.time() - self.last_ts, 1) if self.last_ts else None,
            "band": self.band, "checkin": self.checkin,
            "escalation": self.escalation, "alerts_log": self.alerts_log[-20:],
            "cone": self.cone() if self.status in ("working", "alert", "cleared") else [],
        }

    def shift_state(self) -> str:
        return {"idle": "off", "working": "working", "cleared": "cleared", "alert": "alert", "break": "break"}[self.status]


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
    plan: tuple[int | None, int | None] = (None, None)   # (work, rest) minutes, set by main.py from /api/me

    finished: list[dict] = []

    def archive(self) -> None:
        s = self.s
        if len(s.minutes) < 3:
            return
        rows = [[m, h, round(c, 3), round(x, 2), int(b)] for m, h, c, x, b in zip(s.minutes, s.hr, s.core, s.strain_hist, s.on_break)]
        self.finished.append({
            "id": f"live{int(s.started_at)}", "start": time.strftime("%Y-%m-%dT%H:%M", time.localtime(s.started_at)),
            "minutes": len(rows), "peak_strain": round(max(s.strain_hist), 1),
            "breaks": sum(1 for i, b in enumerate(s.on_break) if b and (i == 0 or not s.on_break[i - 1])),
            "alerts": [{"minute": a["minute"], "reason": a["reason"], "outcome": a["outcome"] or "No break taken"}
                       for a in s.alerts_log],
            "rows": rows})
        self.finished = self.finished[-20:]

    def reset(self, source: str = "none", ride: str | None = None) -> None:
        self.archive()
        age, speed, band = self.s.age, self.s.speed, self.s.band
        self.s = Session(source=source, ride=ride, age=age, speed=speed, band=band)
        self.s.work_min, self.s.rest_min = self.plan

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
        s.core_v = [float(sd) ** 2 for _, sd in est]
        if len(s.core) >= 2 and s.core[-2] < CORE_LIMIT <= s.core[-1]:
            self.note("Core temp (est.) crossed 38.0 °C.")
        s.strain_hist.append(psi(s.core[-1], hr, HR_REST))
        s.on_break.append(s.status == "break")
        s.last_ts = time.time()
        raw, _, _ = s.raw_next_break()
        if s.status in ("working", "cleared") and raw is not None:
            s.next_break = raw if s.next_break is None else min(s.next_break, raw)

        if s.status in ("working", "cleared"):
            reason = check_alert(s.minutes, s.core, s.hr, s.age)
            if not reason and s.next_break is not None and s.next_break <= 0 and s.work_min is not None \
                    and (minute - s.block_start) >= s.work_min:
                reason = "Planned break"
            if reason and (s.status == "working" or self._rearmed()):
                s.status, s.reason = "alert", reason
                s.alerts += 1
                s.alerts_log.append({"minute": minute, "ts": time.time(), "outcome": None,
                                     "reason": "Heart rate high" if reason.startswith("Heart") else
                                     "Planned break" if reason.startswith("Planned") else "Core temp rising"})
                self.note(f"Break alert at minute {int(minute)}: {reason}.")
                now = {"core_est": round(s.core[-1], 3), "hr": float(hr), "psi": round(psi(s.core[-1], hr, HR_REST), 2)}
                await self.to_phones({"cmd": "alert", "reason": reason, "minute": minute, **now})
                await self.to_dashes({"type": "event", "event": "alert", "reason": reason, "minute": minute})
        elif s.status in ("alert", "break"):
            if s.status == "break":
                s.break_hr.append(float(hr))
            if cleared_to_return(hr):   # under 110: cleared (also if they stopped without tapping "break")
                s.status, s.reason = "cleared", None
                self.outcome("Cleared")
                s.escalation = None
                self.note(f"Cleared to go back: heart rate {int(hr)} is under 110.")
                self.new_block()
                await self.to_phones({"cmd": "cleared", "hr": hr, "minute": minute})
                await self.to_dashes({"type": "event", "event": "cleared", "hr": hr, "minute": minute})
        await self.broadcast_state()

    def new_block(self) -> None:
        s = self.s
        s.block_start = s.minutes[-1] if s.minutes else 0.0
        s.next_break = None
        raw, _, _ = s.raw_next_break()
        s.next_break = raw

    async def end_break(self) -> None:
        """Presenter C / phone 'Back to work': a new work block starts now."""
        if self.s.status in ("break", "cleared", "alert"):
            self.s.status, self.s.reason = "cleared", None
            self.note("Cleared: back to work.")
            self.new_block()
            await self.to_dashes({"type": "event", "event": "back"})
            await self.broadcast_state()

    def _rearmed(self) -> bool:
        """After a cleared break, allow a new alert only once 5 more working minutes have passed."""
        last = next((e["minute"] for e in reversed(self.s.log) if e["msg"].startswith("Cleared")), None)
        return last is None or (self.s.minutes[-1] - last) >= 5

    def outcome(self, text: str) -> None:
        if self.s.alerts_log and self.s.alerts_log[-1]["outcome"] in (None, "Break taken"):
            self.s.alerts_log[-1]["outcome"] = text

    async def start_break(self) -> None:
        if self.s.status in ("alert", "working"):
            if self.s.status == "alert":
                self.outcome("Break taken")
            self.s.escalation = None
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
        """Legacy v1 dashboard replay: `speed` = shift minutes per second."""
        self.s.speed = speed * 60
        await self.feed(ride)

    async def _wait_minute(self) -> None:
        """Sleep one shift minute at the current rate (rate can change mid-wait)."""
        done = 0.0
        while done < 1.0:
            await asyncio.sleep(0.05)
            done += 0.05 * self.s.speed / 60

    async def feed(self, ride: str = "S2") -> None:
        """Play a recorded shift as if live (LIVE_SOURCE=replay): minute vitals + real beat times."""
        rows = json.loads((DATA / "rides_minute.json").read_text())[ride]
        self.reset("replay", ride)
        self.s.band = {"connected": True, "worn": True, "battery": None}
        self.feed_pos = 0.0
        self.start_beats()
        await self.broadcast_state()
        offset = 0.0   # break minutes push the recorded minutes later
        for r in rows:
            while self.s.status == "alert":          # hold until the worker decides
                await asyncio.sleep(0.1)
            while self.s.status == "break":
                offset += await self.play_recovery()
            self.feed_pos = r[0]
            await self.add_minute(r[0] + offset, r[2])
            await self._wait_minute()
        self.note("Shift feed finished.")
        await self.broadcast_state()

    async def play_recovery(self, delay: float | None = None) -> int:
        start = self.s.minutes[-1] if self.s.minutes else 0
        n = 0
        for k, h in enumerate(RECOVERY, start=1):
            await self.add_minute(start + k, h)
            n += 1
            if delay is None:
                await self._wait_minute()
            else:
                await asyncio.sleep(delay)
            if self.s.status != "break":
                break
        if self.s.status == "break":      # recovery list ran out: keep the last value
            self.s.status = "cleared"
        return n

    # ------------------------------------------------------------ heartbeat stream (pulse ribbon)
    beats: list[float] | None = None
    beat_task: asyncio.Task | None = None
    feed_pos: float = 0.0

    def start_beats(self) -> None:
        if self.beats is None:
            f = DATA / "shift_beats.json"
            self.beats = json.loads(f.read_text())["beats_s"] if f.exists() else []
        if self.beat_task and not self.beat_task.done():
            self.beat_task.cancel()
        self.beat_task = asyncio.create_task(self._beat_loop())

    def next_ibi(self) -> float:
        s = self.s
        hr = s.hr[-1] if s.hr else 100.0
        if s.status in ("break",) or not self.beats:
            return 60.0 / max(40.0, hr)
        frac = 0.0
        if s.last_ts:
            frac = min(0.999, (time.time() - s.last_ts) * s.speed / 60)
        pos = (self.feed_pos + frac) * 60
        import bisect
        k = bisect.bisect_left(self.beats, pos)
        if 0 < k < len(self.beats):
            ibi = self.beats[k] - self.beats[k - 1]
            if 0.25 < ibi < 2.0:
                return ibi
        return 60.0 / max(40.0, hr)

    async def _beat_loop(self) -> None:
        while True:
            ibi = self.next_ibi()
            await asyncio.sleep(ibi)
            if self.s.status == "idle" and not self.s.hr:
                continue
            msg = {"type": "beat", "ibi": round(ibi, 3)}
            await self.to_dashes(msg)
            await self.to_phones(msg)

    def cancel_replay(self) -> None:
        if self.replay_task and not self.replay_task.done():
            self.replay_task.cancel()
        self.replay_task = None
        if self.beat_task and not self.beat_task.done():
            self.beat_task.cancel()
        self.beat_task = None

    def start_feed(self) -> None:
        self.cancel_replay()
        self.replay_task = asyncio.create_task(self.feed("S2"))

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
        if cmd == "feed" or (cmd == "start" and role == "phone" and live_source() == "replay"):
            # presenter R / phone "Start shift" with LIVE_SOURCE=replay: the server plays the shift
            self.start_feed()
        elif cmd == "speed":
            x = SPEEDS.get(int(msg.get("key", 0)), msg.get("x"))
            if isinstance(x, (int, float)) and 0 < x <= 600:
                self.s.speed = float(x)
                await self.broadcast_state()
        elif cmd == "resume":
            await self.end_break()
        elif cmd == "checkin":
            self.s.checkin = True
            self.note("Check-in started on the phone.")
            await self.to_phones({"cmd": "checkin"})
            await self.to_dashes({"type": "event", "event": "checkin"})
            await self.broadcast_state()
        elif cmd == "escalate":
            step = msg.get("step")
            self.s.escalation = step if step in ("lead", "calling") else None
            if step == "lead":
                self.note("No response to the alert: crew lead notified.")
                await self.to_dashes({"type": "event", "event": "lead"})
            elif step == "calling":
                self.note("Calling the emergency contact.")
                await self.to_dashes({"type": "event", "event": "calling"})
            await self.broadcast_state()
        elif cmd == "pair":
            await self.to_phones({"cmd": "pair"})
        elif cmd == "call":
            # presenter E (v3): jump straight to "Calling <contact> in 10"
            await self.to_phones({"cmd": "call"})
            await self.to_dashes({"type": "event", "event": "calling"})
            self.s.escalation = "calling"
            await self.broadcast_state()
        elif cmd == "ok":
            self.s.checkin = False
            self.note("Worker answered: OK.")
            await self.to_dashes({"type": "event", "event": "ok"})
            await self.broadcast_state()
        elif cmd == "band":
            self.s.band = {k: msg.get(k) for k in ("connected", "worn", "battery")}
            await self.broadcast_state()
        elif "bbi" in msg and "hr" not in msg:
            await self.to_dashes({"type": "beat", "ibi": round(float(msg["bbi"]) / 1000, 3)})
        elif cmd == "replay":
            self.cancel_replay()
            self.replay_task = asyncio.create_task(self.replay(msg.get("ride", "S2"), float(msg.get("speed", 2))))
        elif cmd in ("stop", "reset"):
            self.cancel_replay()
            self.reset()
            self.s.band = {"connected": None, "worn": None, "battery": None}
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
            self.outcome("Ignored")
            self.s.status = "working"
            self.note("Alert ignored.")
            await self.broadcast_state()
        elif cmd == "collapse":
            self.s.checkin = True
            self.note("Possible collapse detected on the phone (impact, then stillness).")
            await self.to_dashes({"type": "event", "event": "collapse"})
            await self.broadcast_state()
        elif cmd == "emergency":
            self.s.checkin = False
            await self.to_dashes({"type": "event", "event": "emergency", **{k: msg.get(k) for k in ("status",)}})
        elif "hr" in msg:
            if self.s.source == "none":
                self.s.source = "replay" if source == "replay" else "band"
            await self.reading(msg)


hub = Hub()
