# Siesta: status

_Last updated: Sat Dec 5, 2026. Submissions due Sun Dec 6, 4:00 pm; demos 6:00 pm._

## v3 (SPEC_V3.md): the phone app is the hero

Shots: `screenshots/v3/` (phone = iPhone 14 simulator, iOS 18.6; console = 1920×1080). Each was viewed and
critiqued against the §5 checklist, fixed, and re-shot (three shoots: see "Critique log").

### MVP feature checklist
- [x] Onboarding welcome with a Metal heat-shimmer shader (`Shaders/Shimmer.metal`): `welcome.png`
- [x] Pair: animated search → band card with signal → Paired; `ReplayBandSource` when no SDK: `pair.png`
- [x] About you (age → 180−age limit, days in the heat), emergency contact + crew lead, alert permissions (in the onboarding flow)
- [x] Today: readiness dial animated from 0, word Ready / Take it easy / Not today: `today.png`
- [x] Four Why chips centered on your normal → sheet with 14 nights and shaded normal: `today.png`, `why.png`
- [x] 14-night strip, acclimatization "Day 3 of 14" arc + "First week: highest risk": `today_risk.png`
- [x] NWS hourly heat curve with bands, dashed "For you" curve, "Danger from 10 AM": `today_heat.png`
- [x] Plan timeline (work blocks by zone, shade breaks): `today_risk.png`
- [x] Risk map (HI × readiness, zone edges, today's dot + yesterday's faded dot, tap → one-line rule): `today_risk.png`
- [x] Shift: "Next break" hero in a ring, "Planned 2:27 AM · Strain could cut it short": `shift.png`, `shift_near_hero.png`
- [x] Pulse ribbon with the 180−age limit line: `shift_pulse.png`
- [x] Thermometer 36.8–39 °C with 38.0/38.5 marks and the 10-min prediction cone (±1.96√v): `shift_near.png`
- [x] Strain map with comet trail; heat stripes; Start/End shift: `shift_strain.png`
- [x] Break now: deep-red takeover, heavy haptic, band signal, time-sensitive notification, Live Activity turns red: `break_now.png`, `island_break_now.png`
- [x] After 60 s: crew lead notified (console row + "Crew lead Sam notified" on the phone): `break_now_lead.png`, `console_alert_lead.png`
- [x] After 2 min (or HR still rising): "Calling Maria in 10…" with Cancel + countdown ring, then the call: `calling_countdown.png`, `calling.png`
- [x] Break: recovery chart with the exponential fit drawn ahead, "~2 min until cleared": `break_fit.png`
- [x] Cleared: green ring, success haptic, hydration nudge, Back to work: `cleared.png`
- [x] Recovery τ learned per user (running mean); Me shows "Your recovery 2.7 min": `me.png`
- [x] History: shift cards with stripes, duration, peak strain, breaks, alerts; alerts log: `history.png`
- [x] Scrubbable shift view (slider drives stripes, numbers, strain map, thermometer): `shift_replay.png`
- [x] Me: recovery, band status, age/limit, first heat day, units, contact, crew lead, privacy line, server, sign out: `me.png`
- [x] Live Activity + Dynamic Island: compact flame + "12m" / "Break" / "2m" / "OK": `island_working.png`, `island_break_now.png`, `flow/*_island.png`
- [x] Lock Screen Live Activity, normal + Break now: `lock_activity.png`, `lock_break_now.png` (see decision 3)
- [x] Widget small (dial) + medium (dial + heat curve with danger window): `home_widget.png` (see decision 3)
- [x] States: off wrist `state_offwrist.png`, stale/reconnecting `state_stale.png`, building baseline `state_baseline.png`;
      also handled: not paired, offline (banner + outbox queue), low battery banner, manual heat index (`manualHeat`)
- [x] Fall check: CoreMotion impact > 3 g then ~5 s still → "Are you OK?" 30 s → call (presenter `F` triggers it)
- [x] On-device models in Swift (`Models/`): ECTemp, strain, alert rule, next break, cone, recovery fit. XCTest parity vs Python on S2
- [x] Console: "Today's plan" (readiness grid, heat curve, plan bars) `console_plan.png`; "Live" `console_live.png`;
      "No live band" rows for wearers without a band; the alert row slides to the top with a red pulse (measured 4–15 ms after the
      alert state), escalation steps in the row: `console_alert.png`, `console_alert_lead.png`; cone on the thermometer
- [x] Presenter: keys drive phone, console and Live Activity: `flow/1_countdown_*`, `flow/2_alert_*`, `flow/3_break_*`, `flow/4_cleared_*`

### Real / estimated / simulated
| | |
|---|---|
| **Real** | Readiness from the Sensor Bio API (20 wearers, 14 nights; `SENSORBIO_API_KEY`); NWS hourly heat index (`HEAT_SOURCE=nws`); the three gym rides' heart rate; Live Activity / Dynamic Island (system-rendered on the 15 Pro simulator); learned recovery τ; haptics |
| **Estimated** | Core temp (ECTemp from heart rate, labelled "est."); strain; the 10-min cone; recovery fit / "cleared in"; readiness shift and work/rest splits (prototype rules, labelled) |
| **Simulated / stand-in** | Shifts in the simulator are the recorded S2/S3 rides streamed by the backend (`LIVE_SOURCE=replay`), labelled "Sample shift"; band pairing without the SDK is a scripted walkthrough (labelled); the call is "Not a real call" unless Twilio is set; screenshots use `HEAT_SOURCE=july` (labelled "Preview: typical July afternoon…") because December has no danger window |

### Decisions (v3)
1. Adopted the user's Xcode project (`app/ios/Siesta.xcodeproj`, synchronized folders). The SiestaWidgets folder is also
   compiled into the app (minus the bundle entry, plist, assets, fonts) so the activity attributes exist once, and the app
   can render the widget/Live Activity views for screenshots.
2. Fonts: Baloo 2 ExtraBold for numbers/titles; Instrument Sans (static instances cut with fontTools, OFL) for labels.
3. **Lock Screen and Home Screen widget shots are in-app renders** (`Live/SystemPreview.swift`, only reachable with
   `-shot lock|lockbreak|widget`) of the very same SwiftUI views the extension uses, with live data, on a stand-in Lock
   Screen. `simctl` can't lock the simulator or add a widget, and driving the Simulator menu needs macOS Accessibility
   permission for the terminal (the AppleScript attempt hung on that prompt). The Dynamic Island shots are real
   system captures (app backgrounded on an iPhone 15 Pro simulator).
4. Background updates: in the simulator the app is suspended in the background, so the Live Activity updates only while
   the app runs. On the iPhone the BLE background mode keeps it alive with a paired band. (Not verified on device.)
5. Copy: the forbidden-word rule (PRODUCT_SPEC §2) wins over the words "replay/simulated" in UI; honesty is kept with
   "Sample shift", "Not a real call · Twilio not set up", "no SDK in this build", "est.", and the July preview label.
6. Presenter `E` now jumps to the call countdown (SPEC_V3); the phone-drop check-in moved to `F`; `P` = pairing on the phone.
7. "Cleared in" differs slightly between console (server rule) and phone (per-user exponential fit, τ prior); the phone is
   the source of truth for the worker.
8. Call message now matches the reason ("has not responded to a heat break alert" vs "may have collapsed").

### Critique log (§5)
- Shoot 1 → fixes: notification prompt over shots (skip in shot mode); crimson 47 unreadable (bone number, ember word);
  risk map zones blurred (edge lines); °C marks on a °F screen (all temps via the unit setting); pulse trace clipped at the
  top; content under the status bar (solid strip); Break/Cleared overflowed (compact hero "~2 min until cleared").
- Shoot 2 → fixes: strain-map 38.0° label in °C; calling screen empty (caller rings); welcome shimmer showed seams at
  edges; Why chart axis from 0; History labels wrapped; console heat curve collapsed; escalation hidden by the toast;
  console rail said Working when Cleared; Lock Screen clock showed "AM".
- Shoot 3: wording pass for check_copy; all shots re-taken.

### Run (v3)
```bash
HEAT_SOURCE=july LIVE_SOURCE=replay .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
scripts/sim.sh build                                   # build + install on the booted simulator (SIM_UDID to pick one)
cd app/ios && xcodebuild test -project Siesta.xcodeproj -scheme Siesta -destination 'platform=iOS Simulator,name=Siesta iPhone 14' -derivedDataPath build -only-testing:SiestaTests CODE_SIGNING_ALLOWED=NO
.venv/bin/python scripts/phone_shots_v3.py             # live phone shots (shift → alert → call → break → cleared)
scripts/sim.sh shot <name> -shot today|why|history|pastshift|me|baseline|lock|lockbreak|widget [-onboarding]
cd dashboard-v2 && npm run build && node scripts/shots_v3.mjs && node scripts/presenter_flow.mjs <15-Pro-udid>
scripts/check_copy.sh
```

### Pitch cheat sheet (technical highlights)
1. Readiness from the band's nights vs. your own 14-night normal shifts the NWS heat index: same weather, different plan.
2. The Army's ECTemp Kalman filter runs on the phone, parity-tested against Python to 0.02 °C; alert fires at minute 22.
3. A 10-minute prediction cone (±1.96√v) and "next break" = min(planned block, predicted limit − 5 min).
4. Recovery is fitted live (HR = rest + A·e^(−t/τ)) and τ is learned per worker: "cleared in ~2 min".
5. Escalation ladder: band buzz + Live Activity → crew lead at 60 s → automated call at 2 min, all visible on the console.

---

## v2 (PRODUCT_SPEC.md): product front ends
PRODUCT_SPEC.md overrides CLAUDE.md where they conflict. The backend, models and tests were kept and extended.
New front ends: **`dashboard-v2/`** (crew console, Vite + React + TypeScript + d3-scale/d3-shape) and
**`app/ios/`** (SwiftUI iPhone app for the iPhone 14). The v1 dashboard is still at `/v1`; the v1 Android app in
`app/android/` is kept but no longer the demo app.

### Decisions (v2)
- **iPhone app in SwiftUI** (`app/ios/Siesta.xcodeproj`, iOS 18+, iPhone only). Xcode 16.4 + the iOS 18.6 simulator
  runtime are now installed. The project file is hand-written (XcodeGen install was blocked) and uses a
  file-system-synchronized group, so new `.swift` files in `app/ios/Siesta/` are picked up automatically.
- **Band behind `BandSource`.** `SensorBioBandSource` uses the real SDK API (checked against the SDK's
  `SDK_INTERFACE.md` v7.0.0: `SB_SDK.sdkCredentials`, `registerUser(userId:)`, `beginPairing/selectDevice/endPairing`,
  `hr`/`hrv`/`rr`/`bbi` subjects, `hapticMotor(pulse:intensity:for:)`, `userLED(red:green:blue:blink:for:)`). It is
  compiled only when the `SensorBioSDK` package is linked (`#if canImport(SensorBioSDK)`). Without it the app uses
  `ServerFeedBandSource`: the server's shift stream drives the screens. v2 has no phone-side replay: per the spec,
  replay is server config only.
- **`LIVE_SOURCE=band|replay`** in `.env` (server only). With `replay`, phone "Start shift" or presenter `R` plays
  `rides_minute.json["S2"]` at the chosen speed, plus real beat times from `data/shift_beats.json` streamed as
  `{"type":"beat"}` at real time. During a break the replay uses the real ride-3 recovery (155→132→110→99), and
  beats there are spaced at the current heart rate, because the beat file doesn't cover a break.
- **`HEAT_SOURCE=nws|july`.** The default is `july` when `LIVE_SOURCE=replay` and NWS otherwise. July gives 104 °F now and
  a typical Austin July hourly curve for the 8-hour outlook. The (i) sheet on the console's heat index shows the source label.
- **Next break (backend, `backend/live.py`).**
  - `planned` = work block (from `/api/me` work plan, 25 min at 104 °F / readiness 58) minus the minutes elapsed in the block.
  - `predicted` = minutes to 38.0 °C on the 5-min core trend (0 if HR is above 180−age for 2 min), minus a 5-min buffer.
  - Next break = min of the two, clamped at 0. It only moves down within a block and resets after a break.
  - It reaches 0 exactly when the validated alert fires (minute 22 on S2). The planned block running out also raises "Break now".
  - The UI counts down smoothly between minute updates, using the feed rate.
- **Product-facing state fields**: `shift_state`, `heart_rate`, `core_temp`, `strain`, `strain_zone`, `next_break_min`,
  `cleared_in_min`, `stripes`, `band`, `checkin`, `rate`. The v2 front ends read only these. The old fields stay for v1 and the tests.
- **"Cleared in ~N min"** = minutes until HR is under 110, from the last recovery drop.
- **Crew now:** only Wearer 5 has a live feed. Everyone else is listed as Off shift with their heat readiness. Nobody is
  shown as working without data.
- **Emergency call** without Twilio shows "Call line not set up" on the Calling screen. This is the honest wording
  that avoids the forbidden word "simulated".
- `scripts/check_copy.sh` scans:
  - the built console (our chunks; vendor libraries and `presenter*` excluded);
  - the console source (`src/presenter` excluded);
  - every string literal in the Swift app.
  It's a whole-word, case-insensitive match. It does not OCR screenshots.

### Definition of done (PRODUCT_SPEC §10)
- [x] `pytest`: 22 passed, including **alert at minute 22 on S2**, **`work_plan(104,58,False) == ("Danger",25,15)`**, next
      break counting down to 0 at minute 22, and presenter feed → alert → break → cleared.
- [x] `dashboard-v2` builds (`npm run build`). Screenshots at 1920×1080 and 1440×900 in `screenshots/`:
  - `console_alert_*`: Crew now with Wearer 5 in Alert;
  - `console_work_*`: during work;
  - `console_break_*`: during a break;
  - `console_readiness_*`: Readiness tab.

  Fixed after review: hero row overlap at 1440 ("Break now" now wraps to 2 lines, stats 80 px at ≤1600 wide), core temp
  truncation, strain-map zone labels inside their own zones, grid fits 900 px height, "Last night" label clipped, wrong
  font on "No nights yet". Automated check: no text under 14 px at either size.
- [x] iPhone app builds from the CLI. Simulator (iPhone 14, iOS 18.6) screenshots:
  `phone_today`, `phone_shift`, `phone_break`, `phone_break_now`, `phone_are_you_ok`, `phone_calling` (+ `phone_cleared`).
  Fixed after review: alarm screens under the status bar, "Break now" line spacing, ribbon too cramped, background.
- [x] `scripts/check_copy.sh` passes.
- [x] Presenter keys (console) and `/presenter` (buttons) drive the replayed shift: next break counts down, alert at
      minute 22, `B` → recovery → cleared (`dashboard-v2/scripts/shots.mjs`, `dashboard-v2/scripts/presenter_check.mjs`).

### Presenter controls (no on-screen hint)
| Key on the console | `/presenter` button | Does |
|---|---|---|
| `R` | R | start / restart the shift feed |
| `1` `2` `3` `4` | speeds | ×1, ×15, ×30, ×60 shift minutes per real minute |
| `B` | B | start break |
| `C` | C | end break (back to work, new work block) |
| `E` | E | v3: straight to "Calling Maria in 10…" on the phone, then the call |
| `F` | F | phone-drop check-in: "Are you OK?" 30-s countdown, then calls |
| `P` | P | pairing walkthrough opens on the phone |
| `0` | 0 | reset |

`/presenter/compare` is the experiment slide: three heat-stripe bands labelled T-shirt / Two hoodies / Two hoodies + breaks.
It's not linked from the product.

### Run (v2)
```bash
cd ~/Desktop/siesta
# backend in replay mode (or put LIVE_SOURCE=replay in .env)
LIVE_SOURCE=replay .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
.venv/bin/python -m pytest

# console: build once, then it's served at http://localhost:8000/ (presenter: /presenter)
cd dashboard-v2 && npm install && npm run build && cd ..
cd dashboard-v2 && node scripts/shots.mjs && node scripts/presenter_check.mjs && cd ..   # screenshots + presenter check
scripts/check_copy.sh

# iPhone app (simulator)
cd app/ios
xcodebuild -project Siesta.xcodeproj -scheme Siesta -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcrun simctl boot "Siesta iPhone 14"; open -a Simulator
xcrun simctl install "Siesta iPhone 14" build/Build/Products/Debug-iphonesimulator/Siesta.app
xcrun simctl launch "Siesta iPhone 14" com.siesta.app
cd ../.. && .venv/bin/python scripts/phone_shots.py <udid>   # phone screenshots, driven by presenter commands
```

### Needs a human (v2)
1. **Run on the real iPhone 14.** Open `app/ios/Siesta.xcodeproj` in Xcode → target Siesta → Signing & Capabilities
   → pick your team (free Apple ID works). Plug in the phone, turn on Developer Mode, Run. In the app go to Me → Server
   and enter `http://<laptop LAN IP>:8000` (`ipconfig getifaddr en0`), then tap Reconnect. Allow local-network access when asked.
2. **Add the band SDK.** In Xcode: File → Add Package Dependencies →
   `https://github.com/GetSensr-io/mobile_sensorbio_sdk_ios_binary` (v7.0.0) → add `SensorBioSDK` to the Siesta
   target. Then `SensorBioBandSource` compiles in. Check one guess first: `SB_DiscoveredDevice` is used as `.id` /
   `.name`, which the interface doc doesn't spell out. Then Me → Sign in → Pair → press the band's button.
   Quit the official Sensor Bio app first.
3. For the live band demo, set `LIVE_SOURCE=band`. For the safe fallback, set `LIVE_SOURCE=replay`; the app looks the same.
4. Twilio and `NWS_USER_AGENT` as below. The emergency contact's phone number is entered on the phone (Me).
5. Raw Sensor Bio exports in `data/raw_data/` were lost on Dec 4 and need re-exporting. Nothing in the app needs them.

---

# v1 notes (kept for reference)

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
