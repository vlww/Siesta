"""Drive the backup shift stream with presenter commands and screenshot the iPhone app at each moment (v3.1).
Usage: .venv/bin/python scripts/phone_shots_v3.py   (backend running with LIVE_SOURCE=replay, app installed)
Writes screenshots/v3/<name>.png."""
import asyncio, json, os, subprocess, sys, time
import websockets

OUT = "screenshots/v3"
UDID = os.environ.get("SIM_UDID") or subprocess.run("xcrun simctl list devices booted | grep -o '[0-9A-F-]\\{36\\}' | head -1",
                                                    shell=True, capture_output=True, text=True).stdout.strip()
ONLY = set(sys.argv[1:])


def shot(name):
    subprocess.run(["xcrun", "simctl", "io", UDID, "screenshot", f"{OUT}/{name}.png"], check=True, capture_output=True)
    print(time.strftime("%H:%M:%S"), "shot", name, flush=True)


def launch(arg):
    subprocess.run(["xcrun", "simctl", "terminate", UDID, "vl.Siesta"], capture_output=True)
    subprocess.run(["xcrun", "simctl", "launch", UDID, "vl.Siesta", "-shot", arg], check=True, capture_output=True)


async def main():
    async with websockets.connect("ws://localhost:8000/ws/live?role=dashboard", max_size=None) as ws, \
            websockets.connect("ws://localhost:8000/ws/live?role=phone&source=band", max_size=None, ping_interval=None) as phone:
        last = {}

        async def until(pred, timeout=240):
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


        async def tail():
            # crew lead sends a break from the console
            await send({"cmd": "resume"})
            await drain(3)
            t0 = time.time()
            await send({"cmd": "send_break", "w": 5})
            st = await until(lambda s: s["shift_state"] == "alert")
            print(f"  send_break -> alert state in {time.time() - t0:.3f}s, from {st.get('break_from')}")
            await drain(2); shot("break_from_lead")
            # worker taps "I feel unwell" (sent exactly as the phone sends it)
            await send({"cmd": "break"})
            await send({"cmd": "speed", "key": 3})
            await until(lambda s: s["shift_state"] == "cleared")
            await send({"cmd": "resume"})
            back = last.get("minute") or 0          # tap "unwell" a couple of minutes after going back
            await until(lambda s: s["shift_state"] != "break" and (s["minute"] or 0) >= back + 2)
            await send({"cmd": "speed", "key": 1})
            await drain(2)
            await phone.send(json.dumps({"type": "unwell"}))
            st = await until(lambda s: s["shift_state"] == "break")
            await drain(3); shot("unwell_break"); print("  unwell ->", st.get("break_kind"), st.get("break_from"))
            if "--keep" not in ONLY:
                await send({"cmd": "reset"})

        await send({"cmd": "band_source", "use": "backup"})
        if "tail" in ONLY:
            await send({"cmd": "reset"}); await until(lambda s: s["shift_state"] == "off")
            launch("shift"); await drain(4)
            await send({"cmd": "speed", "x": 600}); await send({"cmd": "feed"})
            await until(lambda s: s["shift_state"] == "alert")
            await send({"cmd": "break"})
            await until(lambda s: s["shift_state"] == "cleared")
            await send({"cmd": "speed", "key": 1})
            await tail()
            return
        await send({"cmd": "reset"})
        await until(lambda s: s["shift_state"] == "off")
        launch("shift")
        await drain(5)
        await send({"cmd": "speed", "key": 4})
        await send({"cmd": "feed"})
        s = await until(working(13))
        await send({"cmd": "speed", "key": 1})
        await drain(5)
        shot("shift"); print("  minute", s["minute"], "next break", s.get("next_break_min"))
        launch("shift@charts"); await drain(7); shot("shift_charts")
        launch("shift@strain"); await drain(7); shot("shift_strain")
        launch("shift@actions"); await drain(7); shot("shift_actions")
        launch("stale"); await drain(6); shot("state_stale")
        launch("offwrist"); await drain(6); shot("state_offwrist")
        launch("summary"); await drain(7); shot("summary")
        launch("shift")
        await send({"cmd": "speed", "key": 4})
        s = await until(working(19))
        await send({"cmd": "speed", "key": 1})
        await drain(5); shot("shift_near_hero"); print("  minute", last.get("minute"), "next", last.get("next_break_min"))
        await send({"cmd": "speed", "key": 4})
        s = await until(lambda s: s["shift_state"] == "alert")
        await send({"cmd": "speed", "key": 1})
        await drain(2.5)
        shot("break_now"); print("  alert at minute", s["minute"], s.get("break_kind"))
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
        s = await until(lambda s: s["shift_state"] == "break" and len(s["break_hr"]) >= 3)
        await send({"cmd": "speed", "key": 1})
        await drain(2)
        shot("break_fit"); print("  break hr", s["break_hr"], "cleared in", s.get("cleared_in_min"))
        await send({"cmd": "speed", "key": 3})
        s = await until(lambda s: s["shift_state"] == "cleared")
        await send({"cmd": "speed", "key": 1})
        await drain(2)
        shot("cleared"); print("  cleared at hr", s["heart_rate"], "after", len(s["break_hr"]), "min")
        await tail()


asyncio.run(main())
