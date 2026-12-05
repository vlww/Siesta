# Siesta: status

_Last updated: Fri Dec 4, 2026 (evening). Submissions due Sun Dec 6, 4:00 pm; demos 6:00 pm._

## Decisions made while building (change any of them)
- **Phone app is Android (Kotlin + Compose).** CLAUDE.md left the demo phone as "[FILL IN]". This Mac has no
  Xcode, only Command Line Tools, so an iOS build couldn't be done. Android SDK + JDK 21 were installed under
  `~/Android/`. **If the demo phone is an iPhone, see "Needs a human" below.**
- **Sensor Bio Android SDK 4.3.1** (`com.sensorbio:sensorbio-sdk`, public Maven repo on GitHub Pages) is compiled
  into the app. 7.0.0 exists but the docs describe 4.3.1. The API was checked against the real AAR (`hapticMotor(pulse,
  intensity 0-100, seconds)`, `userLED(red, green, blue, blink, seconds)`, `hr: SharedFlow<SB_HeartRateSample>`).
- **`data/` is fully gitignored** and was removed from the index. The two computed-metrics zips stay in older history.
- **Wearer numbering:** week-1 export folders, sorted by ID, are Wearer 1-15 (Wearer 5 = `MY_USER_ID`, matching the file
  data). IDs first seen in week 2 get added after them (Wearer 16-20), so numbers never shift.
- **Live crew:** `/api/crew` uses the Sensor Bio API when `SENSORBIO_API_KEY` is set (default `SIESTA_DATA_SOURCE=auto`).
  It scores the last 7 nights per wearer from `GET /v1/sleep` with the validated `readiness.py`, and adds battery
  and last sync from `/v1/device-info`. It falls back to files on any error. `?source=file|live` forces one or the other.
  Tested live: 20 wearers, 16 with a baseline.
- **Server-side alert logic.** The phone only streams heart rate. The backend runs ECTemp, PSI, `check_alert` and
  sends `{"cmd":"alert"}` / `{"cmd":"cleared"}`. "Cleared" = HR < 110 during a break (ACGIH recovery check, from
  `cleared_to_return`). After a cleared break, a new alert can fire after 5 more working minutes.
- **HR rest for PSI = 68 bpm, default age 20** (same as the prototype). Age is set in the app's You screen.
- **July preview heat index** = 98 °F at 39 % RH, which gives 104.2 °F (Danger), labelled "Preview … not a forecast".
  Live NWS uses the hourly forecast, with the Rothfusz heat index computed from temperature and humidity.
- The **T-shirt ride (S1b) also alerts, at minute 30** (core est. 37.87 °C and rising). The test checks it fires
  much later than S2's minute 22.
- Fonts: Android can't load woff2, so `app/android/src/main/res/font/baloo2_extrabold.ttf` was converted from
  `brand/Baloo2-ExtraBold.woff2` (same font, OFL). The logo SVGs are copied as-is from `brand/` at build time.

## What works (verified)
- [x] `models/tests`: 9 tests, including **alert at minute 22 on S2** and **`work_plan(104, 58, False) == ("Danger", 25, 15)`**.
- [x] `backend/tests`: 10 tests (crew, me, heat, emergency, sdk-token guard, WS replay alert→cleared, raw-reading bucketing).
- [x] `GET /api/crew`: 15 wearers from files (live API: 20). Labels "Wearer N" only, no names/emails/birthdays.
- [x] `GET /api/me?hi=104`: score 58, Danger, work 25 / rest 15, effective heat index 109.1, labelled prototype rule.
- [x] `GET /api/heat?preview=july` (104.2 °F, Danger) and live NWS (`GET /api/heat`, cached 1 h, User-Agent sent).
- [x] `POST /api/sdk-token`: mints a real single-use SDK token (tested live). The key stays on the backend.
- [x] `POST /api/emergency`: Twilio call when `TWILIO_*` + `EMERGENCY_CONTACT_NUMBER` are set, else logs `SIMULATED CALL`.
- [x] `WS /ws/live`: replay client gets `alert` at minute 22 of S2 and `cleared` after the break (155→132→110→99).
- [x] Dashboard at `/`: Live (strain map, live path, timeline, alert/break/cleared banners, replay controls, emergency
      test), Crew (tally, sorted list with sparklines, drivers, battery, distribution), Today (risk map, heat source
      NWS / July preview / manual slider, work plan, drivers, week vs Sensor Bio recovery). Headless check: 16/16 pass.
- [x] Android app builds (`./gradlew assembleDebug`) with the real SDK, and also with the stub (`-Psiesta.useSensorBioSdk=false`).
      `ReplayBandSource` unit tests pass (plays S2, holds on alert, plays recovery on break, resumes).
- [x] App screens: Today (readiness, risk map, heat slider, work plan, drivers, Start shift), Live (strain index,
      strain map, core est., HR, Start/Stop shift, ride picker), Crew, You (age, contact, buddy, backend URL, Replay vs
      band, Sign in, Pair band, Simulate collapse). Overlays: Alert (red, phone vibrates, band buzz + red LED),
      Break (recovery curve, "cleared to go back", band green), Collapse countdown (30 s), Calling.
- [x] Collapse detection on the phone accelerometer: impact > 3 g, then 5 s still.
- [x] **Ran end to end on an Android 15 emulator** (AVD `siesta`, Pixel 7) against the backend: Today showed readiness 58,
      risk map, Danger 25/15. Live replay of S2 → **red alert overlay at minute 22** (37.81 °C est., 164 bpm, PSI 5.8) →
      Start break → recovery 155→132→110→99 → **"Cleared to go back"**. You → Simulate a collapse → countdown → Call now →
      "Calling Mom", simulated (backend logged `SIMULATED CALL`). The real accelerometer drop wasn't tested (emulator).

## Stubbed / simulated / not yet verified
- **Band actions are untested on hardware.** `SensorBioBandSource` signs in, pairs, streams HR and HRV, buzzes and
  sets the LED through the real SDK, but it hasn't been run against a band yet.
- **SDK sign-in `userId`:** the app calls `registerUser(userId = MY_USER_ID)` (the backend returns it with the token).
  Docs say the first call for a userId registers and later calls sign in. Check that this links to the wearer's
  existing band account rather than creating a new one.
- **Emergency call is simulated** until Twilio env vars are set (UI and log both say "simulated").
- The no-SDK stub (`app/android/src/nosdk`) exists only for builds where the SDK can't be fetched. It reports
  "unavailable", and the app runs on Replay.
- Buddy alert after an ignored alert (prototype feature) isn't built. The call message only names the buddy.

## Needs a human
1. **Which phone?** If the demo phone is an **iPhone**: install Xcode (App Store, ~15 GB), then either port `app/`
   to SwiftUI (same `BandSource` design; the Swift SDK has the same calls) or demo the Android app on an emulator
   or a borrowed Android phone. If it's **Android**, nothing changes.
2. **Pair the band.** In the app: You → Heart rate source "Sensor Bio band" → Sign in → Pair band → tap the band →
   press the band's button. Quit the official Sensor Bio app first (one Bluetooth app at a time).
3. **Install on the phone.** Turn on Developer options + USB debugging, then
   `~/Android/sdk/platform-tools/adb install -r app/android/build/outputs/apk/debug/android-debug.apk`.
   Debug builds are signed with the debug key automatically. Release signing isn't needed for the demo.
4. **Backend URL on the phone.** Laptop and phone on the same Wi-Fi. In the app's You screen set
   `http://<laptop LAN IP>:8000` (find it with `ipconfig getifaddr en0`) and Save. The emulator default is `http://10.0.2.2:8000`.
5. **Twilio.** Put `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER`, `EMERGENCY_CONTACT_NUMBER` in
   `.env`. Trial accounts can only call **verified** numbers, so verify the contact's number in the Twilio console.
6. `NWS_USER_AGENT` in `.env` should include a real contact email (NWS asks for one).
7. Optional: `data/team_labels.json` like `{"9": "Team 3"}` for teams that opted in to being named.

## Run commands
```bash
# one-time: Python env
cd ~/Desktop/siesta
python3.14 -m venv .venv && .venv/bin/pip install -r requirements.txt

# tests (models + backend)
.venv/bin/python -m pytest

# backend + dashboard (http://localhost:8000)
.venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
#   force file data:  SIESTA_DATA_SOURCE=file .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000

# curl checks
curl -s localhost:8000/api/crew | head -c 400
curl -s "localhost:8000/api/me?hi=104"
curl -s "localhost:8000/api/heat?preview=july"

# replay client (acts as the phone: alert at minute 22, then cleared after a simulated break)
.venv/bin/python -m backend.replay_client --ride S2

# dashboard headless check (backend must be running)
cd dashboard && npm install && npm run check && cd ..

# Android app
cd app
export JAVA_HOME=$(echo ~/Android/jdk/*/Contents/Home) ANDROID_HOME=~/Android/sdk
./gradlew assembleDebug                                   # real Sensor Bio SDK
./gradlew assembleDebug -Psiesta.useSensorBioSdk=false    # Replay-only stub build
./gradlew testDebugUnitTest                               # ReplayBandSource tests
#   emulator: ~/Android/sdk/emulator/emulator -avd siesta &
#   ~/Android/sdk/platform-tools/adb install -r android/build/outputs/apk/debug/android-debug.apk
```

## Demo checklist (3 min)
1. Dashboard → **Crew** (real nights, anonymized). 2. **Today** → July preview → Danger 25/15.
3. Phone → Today → **Start shift** (band, or replay S2 as fallback) → dashboard **Live** follows the strain map.
4. Alert at minute 22: phone goes red, band buzzes and glows red → Start break → HR recovers → **Cleared to go back**,
   band green. 5. Drop the phone on a cushion → "Are you OK?" countdown → call (simulated unless Twilio is set).
