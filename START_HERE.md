# Setup (your folder already has data/, .gitignore and .env)

1. Unzip `siesta_handoff.zip`. Copy everything **inside** its `siesta/` folder into your project
   folder (merge). It's fine to replace `.gitignore` (same rules plus a few more). Your `.env` is
   not touched, since the zip only has `.env.example`.
2. Check these exist in your project folder:
   - `CLAUDE.md`, `GOAL.txt`, `START_HERE.md`, `.claude/settings.json`
   - `models/`, `brand/`, `reference/`
   - `data/readiness_and_rides.json`, `data/rides_minute.json`
   - `data/computed/...` (your computed-metrics export, unzipped)
   - `.env` with SENSORBIO_API_KEY, SENSORBIO_SDK_KEY, MY_USER_ID
3. Optional but useful: `reference/openapi.json` (developers.sensorbio.com → "Download OpenAPI
   Document" → JSON).
4. In `CLAUDE.md`, replace `[FILL IN: iPhone or Android]` with your demo phone.
5. Terminal (in the project folder):
   ```
   git init
   git add -A
   git status        # .env and data/ must NOT be listed
   git commit -m "Siesta handoff"
   ```
6. Keep the laptop awake and plugged in. Mac: `caffeinate -dims` in a separate terminal.
7. Claude Code panel: set the permission mode (bottom of the prompt box) to **Auto**.
8. Paste the whole of `GOAL.txt` as your message and send. Leave it running.

# When you're back
- `/goal` shows progress; `/goal clear` stops it.
- Read `STATUS.md` first.
- You still need to do: pair the band, sign the iOS app with your Apple ID, verify Twilio numbers.
- Undo a bad step: hover a message → "Rewind code to here".
