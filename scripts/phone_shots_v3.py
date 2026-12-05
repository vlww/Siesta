"""Drive the replayed shift with presenter commands and screenshot the iPhone app at each moment (v3).
Usage: .venv/bin/python scripts/phone_shots_v3.py   (backend running with LIVE_SOURCE=replay, app installed)
Writes screenshots/v3/<name>.png."""
import asyncio, json, subprocess, sys, time
import websockets

OUT = "screenshots/v3"
import os
UDID = os.environ.get("SIM_UDID") or subprocess.run("xcrun simctl list devices booted | grep -o '[0-9A-F-]\\{36\\}' | head -1", shell=True, capture_output=True, text=True).stdout.strip()
ONLY = set(sys.argv[1:])


def shot(name):
    subprocess.run(["xcrun", "simctl", "io", UDID, "screenshot", f"{OUT}/{name}.png"], check=True, capture_output=True)
    print(time.strftime("%H:%M:%S"), "shot", name, flush=True)


def launch(arg):
    subprocess.run(["xcrun", "simctl", "terminate", UDID, "vl.Siesta"], capture_output=True)
    subprocess.run(["xcrun", "simctl", "launch", UDID, "vl.Siesta", "-shot", arg], check=True, capture_output=True)


async def main():
    async with websockets.connect("ws://localhost:8000/ws/live?role=dashboard", max_size=None) as ws:
        last = {}

        async def until(pred, timeout=180):
            nonlocal last
            end = time.time() + timeout
            while time.time() < end:
                m = json.loads(await asyncio.wait_for(ws.recv(), timeout))
                if m.get("type") == "state":
                    last = m
                    if pred(m):
                        return m
            raise TimeoutError(last.get("shift_state"))

        async def drain(sec):
            end = time.time() + sec
            while time.time() < end:
                try:
                    await asyncio.wait_for(ws.recv(), max(0.05, end - time.time()))
                except asyncio.TimeoutError:
                    pass

        send = lambda m: ws.send(json.dumps(m))
        working = lambda m: lambda s: s["shift_state"] == "working" and (s["minute"] or 0) >= m

        await send({"cmd": "reset"})
        await until(lambda s: s["shift_state"] == "off")
        launch("shift")
        await drain(5)
        await send({"cmd": "speed", "key": 4})
        await send({"cmd": "feed"})
        s = await until(working(11))
        await send({"cmd": "speed", "key": 1})
        await drain(4)
        shot("shift"); print("  minute", s["minute"], "next break", s.get("next_break_min"))
        launch("shift@pulse"); await drain(6); shot("shift_pulse")
        await send({"cmd": "speed", "key": 4})
        s = await until(working(19))
        await send({"cmd": "speed", "key": 1})
        launch("shift@pulse"); await drain(6); shot("shift_near")
        launch("shift@strain"); await drain(6); shot("shift_strain")
        launch("stale"); await drain(6); shot("state_stale")
        launch("offwrist"); await drain(6); shot("state_offwrist")
        launch("shift"); await drain(4); shot("shift_near_hero"); print("  minute", last.get("minute"), "next", last.get("next_break_min"))
        await send({"cmd": "speed", "key": 4})
        s = await until(lambda s: s["shift_state"] == "alert")
        await send({"cmd": "speed", "key": 1})
        await drain(2.5)
        shot("break_now"); print("  alert at minute", s["minute"])
        await drain(62)
        shot("break_now_lead")
        await send({"cmd": "call"})
        await drain(3.7)
        shot("calling_countdown")
        await drain(12)
        shot("calling")
        launch("shift")                     # clears the call screen; alert re-raised from state
        await drain(5)
        await send({"cmd": "speed", "key": 2})
        await send({"cmd": "break"})
        s = await until(lambda s: s["shift_state"] == "break" and len(s["break_hr"]) >= 2)
        await send({"cmd": "speed", "key": 1})
        await drain(2)
        shot("break_fit"); print("  break hr", s["break_hr"])
        await send({"cmd": "speed", "key": 3})
        s = await until(lambda s: s["shift_state"] == "cleared")
        await send({"cmd": "speed", "key": 1})
        await drain(2)
        shot("cleared"); print("  cleared at hr", s["heart_rate"])
        if "--keep" not in ONLY:
            await send({"cmd": "reset"})


asyncio.run(main())
