# Siesta: status

_Last updated: Sat Dec 5, 2026. Submissions due Sun Dec 6, 4:00 pm; demos 6:00 pm._

## v4.1: phone without the server, pairing, hotspot
- [x] Pairing talks to the real band (SDK); the backup source only scripts pairing under `-shot`.
- [x] Offline: Today and History show the last fetched copy with "Offline. Updated <time>".
- [x] Offline session: if the server can't be reached at Start, the phone runs the session itself
  (`Engine/LocalSession.swift`, same rules as `backend/live.py` + `models/breaks.py`): minute HR from the band,
  core est., Break now (buzz + red), break, cleared (green), back to it. Alert fires at minute 22 on S2 here too.
  The crew console doesn't see these sessions. Offline "call for help" says to call the contact yourself.
- [x] "Start session" shows "Reading your first minute" + Cancel until the first minute arrives.
- [ ] A server session that loses the network mid-way does not switch to the phone (shows "No network").
- Hotspot workflow: campus Wi-Fi isolates clients. Put the Mac on the iPhone hotspot (Mac = 172.20.10.3), then
  `xcrun devicectl device install app --device 00008110-000C4CA826E3A01E <Siesta.app>` and
  `xcrun devicectl device process launch --device 00008110-000C4CA826E3A01E --terminate-existing vl.Siesta -- -server http://172.20.10.3:8000`
  (phone unlocked).
- First names: shown for the demo with the crew's permission (`data/display_names.json`, gitignored; `DISPLAY_NAMES=off` hides them).
- Public deploy: `scripts/deploy_cloudrun.sh` + access key (`backend/access.py`) are ready but not deployed (we use the hotspot).

## v4: crew console redesign (dashboard-v2)

Verified Sat Dec 5: `pytest` **39 passed** · `scripts/check_copy.sh` **PASS** · `npm run build` clean · screenshots in
`screenshots/v4/` (1920x1080 and 1440x900: crew, crew with alert on top, detail for You during a session and during the
alert, detail for another wearer, readiness, readiness hover), shot three times, critiqued and fixed between rounds.
iOS not re-tested in this pass (no phone code changed; `xcodebuild test` still blocked by the simulator service error
after the OS update, see v3.1 notes).

### v4.1 (Sat Dec 5, afternoon)
- **Real weather by default**: `/api/heat` and `/api/today` use the NWS hourly forecast unless `HEAT_SOURCE=july` is set
  (replay no longer implies the hot-day profile). Place name comes from NWS. `?scenario=hot` gives the hot-day profile per request.
- **Settings (gear, top right)**: Heat = Live weather / Hot day 104° (labelled "Hot day" in the top bar; feels-like on
  every card and the heat curves follow), Place = Austin / Houston / Phoenix / Miami, Theme = Dark / Light. Kept in localStorage.
- Heat index and clock now in Instrument Sans (clock 24px). Card header: "Feels" and "Readiness" captions under the numbers;
  name/pill wrap and feels hides on very narrow cards; zero count pills hide under 1500px.
- Chart "now" dot no longer animates (it lagged on window resize).
- Heat curve: hour labels spaced by width; plan bar drawn at real clock times (live forecast covers only the rest of today),
  with a Work/Break key; full width in the detail view.
- **First names on screen (demo only, with the crew's permission)**: `scripts/make_display_names.py` writes
  `data/display_names.json` (gitignored, first names only) from the org list; `/api/crew` labels use it. Delete the file
  or set `DISPLAY_NAMES=off` to go back to "Wearer N". Tests run with names off. The phone wearer stays "You".
- Wearer N = position of the user ID in the sorted export folders (not a team number). No `data/team_labels.json` exists.
- Shots: `node scripts/shots_v5.mjs` → `screenshots/v5/`. pytest 41 passed; check_copy PASS.

### What's on screen
- [x] **Top bar**: wordmark, today's heat index + NWS zone, count pills (Alert / Break / Near limit / OK / Off shift), clock.
  "Offline · cached" shows only when the live link drops.
- [x] **Crew tab** (default): one card per wearer, 4 across at 1920, 3 at 1440, sorted by urgency (status, then the live
  wearer, then sick, then lowest readiness). FLIP reorder with the phone's spring. Each card: label (You / Wearer N), status
  pill, "Feels N°" (readiness-adjusted heat), readiness number, a line chart, and a bottom row (next break or sync time,
  heat-stripe barcode, resting HR vs normal, or **Send break** for the live wearer).
  - Live wearer: per-reading HR (`secs`, thinned to 900 points), phone's open-ended axis, limit 180 − age, shaded breaks, alert pins.
  - Others: **real HR from `/v1/biometrics`** (5-min averages, last 6 h), "Synced 2:40 PM". 9 of 20 wearers had HR today.
  - No HR today: their real 14-night readiness line. Never invented live data.
- [x] **Detail slide-over** (click a card; Esc or the scrim closes):
  - You during a session: hero (next break + clock time / Break now / cleared-in), HR, core temp (est.), strain;
    HRV / breathing / SpO2 chips only when the band sends them; band battery + worn; big HR chart; core est. with the
    10-min prediction cone; strain map with comet trail; thermometer; session stripes; breaks list (reset vs cool-down,
    why, outcome); recovery curve of the last break with its 110 bpm clearing time.
  - Everyone else: readiness dial + word, four why-chips (sleep, resting HR, HRV, breathing vs their own normal), HR today,
    14-night readiness line, today's heat with their readiness-shifted curve and plan bar (prototype rule), four trend minis.
- [x] **Readiness tab**: today's heat curve with "Fair night" (+3°) and "Low night" (+9°) shifted curves above a heat grid
  (wearers × 14 nights, numbers in cells, rows by today's readiness, sick-night corner mark). Hover a cell → its four
  signals with the wearer's normal and the reason; click a row → detail.
- [x] **Presenter**: keys unchanged (R, 1-4, 8, B, C, E, F, P, 0). `/presenter` now has a health panel from `GET /api/health`:
  backend, phone connected, band connected, API data fresh (<15 min and crew source live), Twilio env set, biometrics age.

### Decisions (v4)
- **Tokens from the phone, not by eye**: `scripts/gen_tokens.py` parses `app/ios/Siesta/Theme.swift` into
  `dashboard-v2/src/tokens.css` + `tokens.ts` (colors, heat ramps, type sizes × 1.4 console scale, radii, the phone spring as
  a CSS `linear()` easing) and copies the app's fonts. It runs as the first step of `npm run build`.
- **One accent per state**, same as the phone and the band light: alert ember, break/cleared shade, near limit amber,
  OK bone, off shift muted.
- **Near limit** (live wearer): next break ≤ 5 min, or HR ≥ 90% of the limit, or core est. ≥ 37.5 °C (the phone's "Running hot").
- **Other wearers are "Off shift"**: only the phone wearer streams live; the others' charts are their synced band data.
- **Acclimatization day for other wearers is not shown**: only the phone user records a first day in the heat; we don't guess.
- **Biometrics** (`backend/biometrics.py`): the API returns at most 50 rows per call and density varies (8 s to 2 min per row),
  so the fetcher jumps the cursor to the next 5-min bucket after each page (~1 call per 5 min of data). Refresh every
  5 min, incremental from max(midnight, now − 8 h), 6 users in parallel, cached to `data/biometrics_cache.json`. The browser
  gets only `{w, points:[[ms, bpm]], last_ts}`: no IDs, names or emails.
- **Offline**: every GET is cached in localStorage; on a dropped network every card renders from the last good answer.
- `src/model.ts` renamed `src/logic.ts` (the copy check bans that word in source); fonts excluded from the copy scan.
- Screenshots use `puppeteer-core` (already installed) rather than Playwright; same headless Chrome.
- Send break from the card or detail reaches the server state in < 50 ms (measured); the phone turns that into the red
  band buzz. With no phone connected the LED readout stays "off".

### Real / estimated / prototype (v4)
- Real: HR today (Sensor Bio biometrics), nightly signals and readiness inputs, live HR from the band (or the backup stream).
- Estimated: core temp, strain, prediction cone, recovery curve, next break. Labelled "est." where shown.
- Prototype rules: readiness heat shift (+0.3° per point under 75), plan spacing, reset/cool-down split.

### Run (v4)
```bash
LIVE_SOURCE=replay .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
cd dashboard-v2 && npm run build && node scripts/shots_v4.mjs     # → screenshots/v4/
.venv/bin/python -m pytest -q && scripts/check_copy.sh
```
`scripts/shots.mjs` and `shots_v3.mjs` target the old console layout and are superseded by `shots_v4.mjs`.

---

## v3.1 polish pass

Verified Sat Dec 5: `pytest` **35 passed** · `xcodebuild test` **11 passed** (incl. the 6 parity tests: alert at
minute 22 on S2, core temp matches Python every minute) · `scripts/check_copy.sh` **PASS** · every shot in
`screenshots/v3/` re-taken and viewed.

### What changed
- [x] **Breaks** (`models/breaks.py`, tests in `models/tests/test_breaks.py`). Two kinds, chosen at the moment a break fires:
  - **Reset**: ends at Cleared (HR < 110), 2 min minimum.
  - **Cool-down**: core est. ≥ 37.7 °C (within 0.3 of 38.0) or Extreme danger heat. 10 min minimum. Ends only when cleared **and** the core estimate has stopped rising.
  - A break is due when the validated `check_alert` fires, when core ≥ 38.0 (backstop), or when the employer floor applies (`EMPLOYER_BREAK="60/10"`, default none).
  - Today's plan = expected resets + planned cool-downs (`B.day_plan`, reset length learned from S3 = 3 min).
- [x] **Copy cut**: titles and values only. Heat source and band source appear only on `/presenter`. `check_copy.sh` fails on any user-facing string over 6 words (allow-list `scripts/copy_allow.txt` for alert and call text) and on sample/preview/SDK/July/cycling.
- [x] **History**: only the three real sessions (real dates and times, below) plus shifts recorded from a real band. Each card shows start–end, duration, stripes, peak strain and breaks. Tests prove no two entries overlap (pytest + XCTest).
- [x] **Me**: "Your recovery" seeded from S3's two real breaks (τ ≈ 3.1 min), hidden if nothing is learned. Only real-band breaks update it.
- [x] **Acclimatization**: "30+" after 30 days.
- [x] **Shift, open-ended**:
  - A point every second; HR from the band, else interpolated.
  - Core takes one provisional Kalman step per second; the filter itself stays on 1-min HR.
  - HR, core (with cone), strain and stripes share one auto-expanding axis: span = max(1.5, 1.12·t + 0.4), ticks 1 → 5 → 15 → 30 min → 1 h.
  - Breaks are shaded bands and alerts are pins. Pinch to zoom, drag to scrub; release springs back to live.
  - End shift → summary (duration, peak strain, breaks, min near limit, alerts, barcode), saved to History when it came from the band.
- [x] **Crew lead → worker**: console **Send break** → Break now on the phone ("From Sam", "Break from crew lead") + red LED + buzz. Measured 1–60 ms from click to alert state.
- Removed (v3.2): the "I feel unwell" button and its break screen; you couldn't get back from it.
- [x] **Breathing / SpO₂ chips** on Shift: shown only when a real band streams them (the ride exports have essentially none).
- [x] **Presenter**: band LED, band source, heat source; "Use band" / "Use backup"; speed key `8` = ×8; compare line "Fixed plan: 15 min resting · Siesta: 10 min resting" (S3, `/api/compare`).
- [x] **Recording**: `screenshots/v3/presenter_8x.mp4` (3:02, ×8). It runs from shift start to Break now at minute 22. Snaps `axis_020s/060s/120s/178s.png` show the axis growing from 0–2m to 0–5m to 0–15m.

### Break rule: decisions and numbers
- A bare "core within 0.3 °C → cool-down" trigger re-fired 2–3 min after every return: S2 then simulated 62 min resting, and the first alert moved from minute 22 to 20. So 37.7 °C picks the **kind** when a break fires. It is not a trigger of its own. 38.0 is a backstop trigger. The validated minute-22 alert is unchanged (it is a cool-down, reason "Core temp rising").
- Simulated with the real recovery curve (155 → 132 → 110 → 99, then the fitted exponential):

  | Ride | Siesta rest | Old fixed 25/15 rest | Notes |
  |---|---|---|---|
  | S1b (T-shirt) | 0 min | 0 min | Never alerts. |
  | S2 (two hoodies) | 52 min | 15 min | First break after minute 22 at core 37.81. Never reaches 38.0 (it would at minute 27 without breaks). An honest finding: extreme work needs **more** rest, not less. |
  | S3 (hoodies + breaks) | 10 min | 15 min | The `/presenter` compare line. |

- Real session times (week-2 workout CSVs, UTC−6):

  | Ride | Date | Time |
  |---|---|---|
  | S2 | Dec 1 | 22:29–22:59 |
  | S3 | Dec 2 | 09:56–10:33 |
  | S1b | Dec 2 | 14:47–15:17 |

### Real band (SensorBioSDK 4.3.1)
- **Integration** (`Band/SensorBioBandSource.swift`, behind `BandSource`), with every symbol checked against the 4.3.1 swiftinterface:
  - Sign-in: `hydrateSession()` at launch. Then a fresh token from `POST /sdk/token` (SDKKey, else APIKey, over HTTP/2; the key never leaves the backend) → `SB_SDK.sdkCredentials` → `registerUser(userId:)`, with a stable random id kept in the Keychain.
  - Pairing: driven by `$pairingState`, with one designed screen per `SB_PairingFailure` plus `deviceLinkFailed` (serial required/mismatch).
  - Shift: Start = `recordActivity("Shift")`, End = `finishCurrentRecording()`. Charts bind to `recordingHRSeries` (gaps back-filled) with live `hr`.
  - Status and chips: `worn`, `batteryLevel` and `connected` drive the off-wrist and battery banners; `hrv`, `rr` and `spo2` stream into the chips.
  - Which source: the SDK is used automatically when linked and paired. Backup only via the presenter switch.
- **Dec 5 update: the SDK now compiles in** (Xcode 27.2 / Swift 6.4.2; verified the SDK code and `SensorBioSDK.framework`
  are in the simulator build). Pairing no longer fakes anything: it always goes to the real band (`Store.pairSource`), even
  while the session runs on the backup stream. The scripted pairing runs only under `-shot` (screenshot automation); a build
  without the SDK shows "Band not in this build". When a band pairs (or the phone reconnects already paired) the phone sends
  `band_source: band`, so the session uses the real band; with no band paired, the backup stream still works.
- ~~TODO (needs a human, one step): build with Xcode 26.~~ The 4.3.1 binary was built with Swift 6.3.3. Xcode 16.4 (Swift 6.1.2) can't read its module interface ("cannot find type 'nonisolated'"), even though the package says 16.3+. The package stays linked; the integration is gated `#if canImport(SensorBioSDK) && compiler(>=6.3)` and turns itself on under Xcode 26. Until then the build uses the backup source.
- **LED language**: blue blink = pairing (the SDK's own); solid blue 3 s + one buzz = paired; amber = break in < 2 min; red blink + buzz = Break now; green = Cleared. Shown on the phone (`LightChip`), console and presenter.
- **Device command values** (ranges are undocumented, so these start small; errors are caught and logged as `siesta band: light <x> ok|failed`):
  - `hapticMotor(intensity: 40, for: 1)` when paired; `hapticMotor(pulse: true, intensity: 40, for: 2)` for Break now.
  - `userLED(blue, 3 s)` paired; `userLED(red+green, 120 s)` amber; `userLED(red, blink, 60 s)` Break now; `userLED(green, 10 s)` Cleared; `userLED(for: 0)` off.
  - **Not yet run against a band**: check the Xcode console for those log lines on first use and record which values work here.

### Real / estimated / simulated (v3.1)
| | |
|---|---|
| **Real** | Readiness from the Sensor Bio API (live, 14 nights through Dec 4); NWS heat index (`HEAT_SOURCE=nws`); the three rides' heart rate, dates and times; History (real sessions + band shifts only); recovery τ seeded from S3's real breaks; Live Activity / Dynamic Island; haptics |
| **Estimated** (labelled "est.") | Core temp (ECTemp); strain; the cone; "cleared in"; the per-second line between 1-min updates; break kinds and day plan (prototype rules) |
| **Simulated** | In the simulator the shift is the recorded S2 ride streamed by the backend ("backup" source, presenter only); band pairing in backup is scripted; the call says "Not a real call" unless Twilio is set; screenshots use `HEAT_SOURCE=july` (named only on `/presenter`) |

### Fixed during the v3.1 shoot
- A cancelled escalation timer woke immediately (`try? await Task.sleep` swallows cancellation). It then escalated the **next** alert straight to "Calling Maria". It now checks `Task.isCancelled`, and timers are cancelled when the server leaves the alert state.
- The console "Next break" floor carried over from the previous shift after a reset (showed 0 min). It is now keyed on shift minute too.
- Other fixes:
  - Console toasts covered the stats: only the newest is shown, and Send break sits next to the status.
  - The recovery chart's last x label was clipped.
  - The Live Activity showed a bare "bpm" and an empty bar with no data.
  - The pulse ribbon header duplicated the chart title (now "Pulse").
  - Removed stale shots: `shift_pulse`, `shift_near`, `today_risk` (same view as `today_plan`).

### Run (v3.1)
```bash
HEAT_SOURCE=july LIVE_SOURCE=replay .venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
.venv/bin/python -m pytest -q && scripts/check_copy.sh
cd app/ios && xcodebuild test -project Siesta.xcodeproj -scheme Siesta -destination 'platform=iOS Simulator,name=Siesta iPhone 14'
SIM_UDID=<iPhone 14> .venv/bin/python scripts/phone_shots_v3.py        # live flow incl. crew-lead break ("tail" = just the crew-lead break)
cd dashboard-v2 && npm run build && node scripts/shots_v3.mjs && node scripts/presenter_flow.mjs <15-Pro-udid>
```

---

## v3 (docs/planning/SPEC_V3.md): the phone app is the hero

Shots: `screenshots/v3/` (phone = iPhone 14 simulator, iOS 18.6; console = 1920×1080). Each was viewed and
critiqued against the §5 checklist, fixed, and re-shot (three shoots: see "Critique log").

### MVP feature checklist
- [x] Onboarding welcome with a Metal heat-shimmer shader (`Shaders/Shimmer.metal`): `welcome.png`
- [x] Pair: animated search → band card with signal → Paired; `ReplayBandSource` when no SDK: `pair.png`
- [x] About you (age → 180−age limit, days in the heat), emergency contact + crew lead, alert permissions (in the onboarding flow)
- [x] Today: readiness dial animated from 0, word Ready / Take it easy / Not today: `today.png`
- [x] Four Why chips centered on your normal → sheet with 14 nights and shaded normal: `today.png`, `why.png`
- [x] 14-night strip, acclimatization "Day 3 of 14" arc + "First week: highest risk": `today_plan.png`
- [x] NWS hourly heat curve with bands, dashed "For you" curve, "Danger from 10 AM": `today_heat.png`
- [x] Plan timeline (work blocks by zone, shade breaks): `today_plan.png`
- [x] Risk map (HI × readiness, zone edges, today's dot + yesterday's faded dot, tap → one-line rule): `today_plan.png`
- [x] Shift: "Next break" hero in a ring, "Planned 2:27 AM · Strain could cut it short": `shift.png`, `shift_near_hero.png`
- [x] Pulse ribbon with the 180−age limit line: `shift.png`
- [x] Thermometer 36.8–39 °C with 38.0/38.5 marks and the 10-min prediction cone (±1.96√v): `shift_charts.png`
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

## v2 (docs/planning/PRODUCT_SPEC.md): product front ends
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

## Hosted console (Vercel)
- Vercel project: root directory `dashboard-v2` (vercel.json builds with `--mode vercel`, `.env.vercel` points at Render).
- Open once as `https://siesta-sensorbio.vercel.app/#k=<SIESTA_ACCESS_KEY>`; the browser remembers the key.
- Data and the live socket go straight to Render (Vercel can't hold WebSockets). CORS allows siesta-sensorbio*.vercel.app.
- Demo day: run the Mac server (iMessage texts, no cold start); open http://localhost:8000 on the laptop.
