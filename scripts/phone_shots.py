"""Drive the replayed shift with presenter commands and screenshot the iPhone simulator at each moment.
Usage: .venv/bin/python scripts/phone_shots.py <simulator-udid>   (backend running with LIVE_SOURCE=replay)"""
import asyncio, json, subprocess, sys, time
import websockets

UDID = sys.argv[1]
OUT = "screenshots"


def shot(name):
    subprocess.run(["xcrun", "simctl", "io", UDID, "screenshot", f"{OUT}/{name}.png"], check=True, capture_output=True)
    print(time.strftime("%H:%M:%S"), "shot", name)


async def main():
    async with websockets.connect("ws://localhost:8000/ws/live?role=dashboard") as ws:
        last = {}

        async def until(pred, timeout=120):
            nonlocal last
            end = time.time() + timeout
            while time.time() < end:
                m = json.loads(await asyncio.wait_for(ws.recv(), timeout))
                if m.get("type") == "state":
                    last = m
                    if pred(m):
                        return m
            raise TimeoutError(last.get("shift_state"))

        send = lambda m: ws.send(json.dumps(m))
        await send({"cmd": "reset"})
        await until(lambda s: s["shift_state"] == "off")
        await asyncio.sleep(2)
        await send({"cmd": "speed", "key": 4})
        await send({"cmd": "feed"})
        s = await until(lambda s: s["shift_state"] == "working" and s["minute"] >= 12)
        await send({"cmd": "speed", "key": 2})
        await asyncio.sleep(3)
        shot("phone_shift"); print("  minute", s["minute"], "next break", s["next_break_min"])
        await send({"cmd": "speed", "key": 4})
        s = await until(lambda s: s["shift_state"] == "alert")
        await asyncio.sleep(2)
        shot("phone_break_now"); print("  alert at minute", s["minute"])
        await send({"cmd": "speed", "key": 2})
        await send({"cmd": "break"})
        s = await until(lambda s: s["shift_state"] == "break" and len(s["break_hr"]) >= 2)
        await asyncio.sleep(1.5)
        shot("phone_break"); print("  break hr", s["break_hr"], "cleared in", s["cleared_in_min"])
        await send({"cmd": "speed", "key": 4})
        s = await until(lambda s: s["shift_state"] == "cleared")
        await asyncio.sleep(0.5)
        shot("phone_cleared"); print("  cleared at hr", s["heart_rate"])
        await send({"cmd": "checkin"})
        await asyncio.sleep(3)
        shot("phone_are_you_ok")
        await asyncio.sleep(30)
        shot("phone_calling")
        await send({"cmd": "reset"})


asyncio.run(main())
