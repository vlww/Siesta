"""Replay client: acts like the phone, publishing a recorded ride to /ws/live, and reacts to commands.

    .venv/bin/python -m backend.replay_client --ride S2 [--url ws://localhost:8000/ws/live] [--delay 0.05]

On {"cmd":"alert"} it simulates the wearer taking a shade break: sends {"type":"break"} and then the
real ride-3 break recovery (HR 155 -> 132 -> 110 -> 99), until the server answers {"cmd":"cleared"}.
"""
from __future__ import annotations

import argparse
import asyncio
import json

import websockets

from backend.config import DATA
from backend.live import RECOVERY


async def run(url: str, ride: str, delay: float) -> int:
    rows = json.loads((DATA / "rides_minute.json").read_text())[ride]
    got_alert = got_cleared = None
    async with websockets.connect(f"{url}?role=phone&source=replay") as ws:
        await ws.recv()   # initial state
        await ws.send(json.dumps({"type": "profile", "age": 20}))
        await ws.send(json.dumps({"type": "start", "ride": ride}))
        print(f"replay {ride}: {len(rows)} minutes, publishing as source=replay")

        async def until_state(any_state=False):
            nonlocal got_alert, got_cleared
            while True:
                m = json.loads(await ws.recv())
                if m.get("cmd") == "alert":
                    got_alert = m
                    print(f"  <- {{'cmd': 'alert'}} at minute {m['minute']:g}: {m['reason']}")
                elif m.get("cmd") == "cleared":
                    got_cleared = m
                    print(f"  <- {{'cmd': 'cleared'}} at minute {m['minute']:g}: HR {m['hr']:g} < 110")
                elif m.get("type") == "state" and (any_state or m.get("minute") is not None):
                    return m

        await until_state(True); await until_state(True)   # profile + start acknowledgements
        last = 0
        for r in rows:
            minute, hr = r[0], r[2]
            await ws.send(json.dumps({"t": minute * 60, "minute": minute, "hr": hr, "agg": "min"}))
            st = await until_state()
            print(f"  -> minute {minute:>4g}  HR {hr:>5g}   core est {st['core_est']:.2f} C  PSI {st['psi']:.1f}  [{st['status']}]")
            last = minute
            if got_alert:
                break
            await asyncio.sleep(delay)
        if got_alert:
            print("  wearer stops for a shade break (simulated) -> {'type': 'break'}")
            await ws.send(json.dumps({"type": "break"}))
            await until_state(True)
            for k, hr in enumerate(RECOVERY, start=1):
                await ws.send(json.dumps({"t": (last + k) * 60, "minute": last + k, "hr": hr, "agg": "min"}))
                st = await until_state()
                print(f"  -> break minute {k}  HR {hr:>5g}   [{st['status']}]")
                if got_cleared:
                    break
                await asyncio.sleep(delay)
    print("RESULT:", f"alert at minute {got_alert['minute']:g}" if got_alert else "no alert",
          "| cleared" if got_cleared else "| not cleared")
    return 0 if got_alert and got_cleared else 1


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="ws://localhost:8000/ws/live")
    ap.add_argument("--ride", default="S2", choices=["S1b", "S2", "S3"])
    ap.add_argument("--delay", type=float, default=0.02)
    a = ap.parse_args()
    raise SystemExit(asyncio.run(run(a.url, a.ride, a.delay)))
