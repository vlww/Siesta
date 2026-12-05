# Siesta: project brief for Claude Code

**Siesta** is a heat-stroke prevention app built on the Sensor Bio wearable.
Devpost line: *"Heat-stroke prevention tailored to your body's acclimatization."*
Pitch: "The weather app says how hot it is. Siesta says how much heat *you* can take today."

Context: SHP x Sensor Bio "Hack the Waveform" hackathon, Dec 4-6, 2026. Submissions due **Sun Dec 6,
4:00 pm**; demos 6:00 pm (3-min pitch + 2-min Q&A). Judges (Sensor Bio) score: **Inventive** (new?),
**Innovative** (real user problem?), **Health outcome** (could it save lives?). Their first suggested
direction: "projects that use the Sensor Bio SDK in a new way". 1st prize includes a Sensor Bio internship.

Why it matters: OSHA reports almost half of heat-related worker deaths happen on the first day on the
job and over 70% in the first week, before the body acclimatizes. Austin's 10-minute water-break
ordinance was voided by Texas HB 2127. Siesta gives each worker a personal, data-driven break schedule.

## The demo we are building toward (3 minutes)
1. Problem (20 s).
2. The gym experiment (20 s): our wearer rode a stationary bike 30 min in a T-shirt, then in two
   hoodies, then in two hoodies with breaks. The band showed the hoodie ride crossed two heat-safety
   limits. Data in `data/rides_minute.json`.
3. Crew view (25 s): heat readiness for all ~15 hackathon wearers from their real nights.
4. Live (60 s): laptop dashboard shows the wearer's live heart rate on the strain map; the alert fires,
   **the band on the wrist buzzes and glows red** (SDK `hapticMotor` + `userLED`), then "cleared to go
   back" turns it green. Replay of the recorded hoodie ride is the fallback.
5. Emergency (25 s): phone dropped onto a cushion → "Are you OK?" 30-s countdown → automated call
   to the emergency contact (Twilio; simulated if not configured).
6. Why Sensor Bio (30 s).

## Architecture
```
band ──BLE/SDK──> phone app ──WebSocket──> backend (FastAPI) <──WebSocket── laptop dashboard
                     ^  buzz/LED commands  │  Sensor Bio REST (org key), NWS weather, Twilio
```
Folders (create as needed):
- `models/`: Python science, already validated. **Reuse, don't rewrite.**
  - `readiness.py`: nightly readiness score, sick-day flag, risk-map zones, work plan.
  - `strain.py` + `ectemp.py`: Army core-temp estimate, strain index (PSI), break-alert rule
    (fires at minute 22 on the hoodie ride: keep that as a regression test).
  - `hr_viterbi.py`: heart rate from raw PPG with pedal-cadence rejection (used to make the ride data).
  - `read_computed.py`: parser for Sensor Bio computed-metric CSV exports (sleep CSVs contain
    unquoted bracket lists; this parser handles it).
- `backend/`: FastAPI app. Endpoints:
  - `GET /api/crew`: latest readiness for every wearer (label, score, band, sick flag, last 7 scores,
    drivers vs. normal, band battery + last sync). Live from the Sensor Bio API when
    `SENSORBIO_API_KEY` is set, else from files in `data/`.
  - `GET /api/me`: the wearer's readiness + work plan for a heat index.
  - `GET /api/heat?lat=&lon=`: NWS heat index (cached 1 h) with `?preview=july` override.
  - `POST /api/sdk-token`: mints a single-use SDK token via `POST /sdk/v1/token` with the SDK key.
  - `WS /ws/live`: phone publishes readings `{t, hr, hrv?, rr?}`; backend aggregates to 1-min HR, runs
    ECTemp + PSI + `check_alert`, broadcasts state to dashboards, and sends `{"cmd":"alert"}` /
    `{"cmd":"cleared"}` to the phone so it buzzes/lights the band. Also accepts `source=replay`.
  - `POST /api/emergency`: Twilio call if `TWILIO_*` env vars exist, else logs `SIMULATED CALL`.
  - Tests with pytest in `backend/tests/` and `models/tests/`.
- `dashboard/`: the laptop view. Plain HTML/JS (no heavy framework needed) served by the backend at
  `/`. Port the look and the two plots from `reference/siesta_prototype.html`: **risk map**
  (readiness × heat index, NWS bands) and **strain map** (core temp est. × heart rate, PSI bands, live
  path). Screens: Live, Crew, Today. Connects to `/ws/live`; replay button for recorded rides.
- `app/`: the phone app. **Demo phone: iPhone 14**.
  - iPhone → native **SwiftUI** (the Sensor Bio SDK is a Swift Package). Android → **Kotlin + Compose**.
  - Put all SDK calls behind a `BandSource` protocol with two implementations:
    `SensorBioBandSource` (real SDK) and `ReplayBandSource` (plays `rides_minute.json`).
    The app must build and run with Replay even if the SDK package can't be fetched.
  - Screens (port from prototype): Today (readiness number + risk map + work plan), Live (strain
    number + strain map + Start/Stop shift), Crew, You (age, emergency contact, buddy). Alert
    overlay (full-screen red, haptic), Break overlay with "cleared to go back", Collapse countdown
    (phone accelerometer: impact spike > ~3 g followed by ~5 s of stillness), Calling screen.
  - Talks to backend over WebSocket; on `alert` → `hapticMotor` + red `userLED`; on `cleared` → green LED.
- `brand/`: logos (SVG). `reference/`: prototype, API notes, openapi.json, kickoff slides.
- `data/`: **gitignored**. Exports and derived JSON.

## Data we have
- `data/readiness_and_rides.json`: 15 wearers (`w` 1-15, `me: true` = our wearer, Wearer 5), nightly
  scores Nov 20-26 with drivers and Sensor Bio recovery score for comparison; `rides` = the three
  gym rides minute-by-minute: `[min, clock, hr, skin_C, core_C_est, psi, phase]`.
- `data/rides_minute.json`: same rides keyed `S1b` (T-shirt), `S2` (two hoodies), `S3` (hoodies + 2 breaks).
- `data/computed/…`: Sensor Bio computed-metrics export (folders named by user ID). Week 2 may be added.
- Ride 3 break recovery (HR by minute after stopping): 155 → 132 → 110 → 99.
- Wearer IDs are random strings. Map to people only via `/v1/organizations/users` (id + age only).

## Rules
- **Secrets**: keys only in `.env` (gitignored). Never print, log, or commit them. Never in app code.
- **Privacy**: never display names, emails, birthdays, height or weight of other wearers. Label wearers
  "Wearer N", or "Team N" only for teams listed in `data/team_labels.json` (opt-in).
- **Honesty in the UI**: label estimates as estimates ("core temp, est."), label the risk-map
  readiness shift and work/rest splits as prototype rules, label simulated features as simulated.
  Never invent data and present it as measured. Replay must say "replay".
- **Don't rewrite the validated models.** If you change one, keep the regression tests passing:
  alert fires at minute 22 on S2; `work_plan(104, 58, False) == ("Danger", 25, 15)`.
- NWS requests need a `User-Agent` header. Sensor Bio requests need HTTP/2.
- Commit after each working milestone with a clear message (small commits, never commit `data/` or `.env`).
- Keep `STATUS.md` updated: checklist of what works, what's stubbed, what needs a human (pairing the
  band, Xcode signing, Twilio verified numbers), and exact run commands.

## Design system (heat theme, must not look template-made)
- Colors: brand crimson-pink `#6d1530` (logo, app icon, headers), ground dried-blood `#2a0806`, app background near-black `#110807`, surface `#1b0e0b`,
  rules `#33201b`, text bone `#f3e9df`, muted `#a8968c`. Heat ramp: amber `#f2b45a` → orange
  `#ef7a2a` → ember `#e0401c` → crimson `#b0120c`. The only cool color is shade `#8db7b9`
  (rest, "good", cleared).
- Type: **Baloo 2 ExtraBold** for titles and big numbers (matches the logo; `brand/Baloo2-ExtraBold.woff2`,
  SIL Open Font License, also on Google Fonts), Instrument Sans or the system font for body text.
- Big condensed numbers, thin rules, flat color. **No** gradients, glows, pill badges everywhere,
  emoji, drop shadows, or generic rounded-card grids.
- **Logo (final):** "siesta" in Baloo 2 ExtraBold, with a short i whose dot is a flame. White on brand
  crimson-pink `#6d1530`. Files in `brand/`: `siesta_wordmark.svg` (with background), `siesta_wordmark_white.svg`
  (transparent, for dark backgrounds), `siesta_wordmark_crimson.svg` (for light backgrounds),
  `siesta_wordmark_1200x630.png` (social/Devpost), `siesta_flame_white.svg` / `siesta_flame_crimson.svg` (mark only),
  `siesta_app_icon.svg` + `siesta_app_icon_1024.png` (app icon). Use the files as-is; never re-typeset the wordmark.
  Keep it in ONE Logo component per app.

## Build order (most valuable first)
1. `models/tests` + backend skeleton with `/api/crew`, `/api/me`, `/api/heat` (file fallback) + tests.
2. `/ws/live` with server-side alert logic + replay source; dashboard Live screen with strain map.
3. Phone app with ReplayBandSource, all screens, alert/break/collapse/calling overlays, WebSocket.
4. `SensorBioBandSource` (pairing UI, live HR, haptic + LED) behind the protocol.
5. Sensor Bio live API in `/api/crew`; NWS live; Twilio call.
6. Dashboard Crew + Today screens; polish; README with run instructions.
