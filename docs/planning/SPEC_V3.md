# Siesta v3: ship it

This spec builds on PRODUCT_SPEC.md and overrides it where they conflict. The v2 rules still hold: no bike, ride, hoodie or demo words in the product; demo controls hidden; labels, not paragraphs.

**The bar:** a Sensor Bio product manager opens this app and thinks "we could put this in the App Store next month." It should feel as rich as Whoop or Oura, but built for one job: keeping people who work in the heat alive.

**The feature floor:** `reference/siesta_prototype.html` (the MVP). Every feature in it must exist in v3, rebuilt natively and better designed. Open it first and list its features in STATUS.md as a checklist. v2 lost most of them. Get them back.

---

## 1. Phone app (iOS, SwiftUI): the hero

Use SwiftUI and Swift Charts for data charts. Draw the signature visuals with `Canvas` and `TimelineView` at 60 fps. Target iOS 17 or later. Use the dark heat theme from CLAUDE.md, Baloo 2 for numbers and titles, and spring animations everywhere.

### 1.1 Onboarding (first launch; must feel shippable)
1. Welcome screen with the wordmark over a slow heat-shimmer background (a SwiftUI `.colorEffect` / `.distortionEffect` Metal shader).
2. Pair your band: an animated search, then a band card with battery and signal, then "Paired". Use `ReplayBandSource` when the SDK isn't available.
3. About you: age (sets the heart-rate limit of 180 − age) and the first day of working in heat (sets the acclimatization day).
4. Emergency contact and crew lead.
5. Permissions: notifications (time-sensitive), Bluetooth, location (for local heat).

### 1.2 Today tab (morning)
- **Readiness dial:** a big score on a ring filled with the heat gradient, animated from 0 on appear. Below it, one word: Ready / Take it easy / Not today.
- **Why chips:** four small bars showing each signal against the wearer's own normal: Sleep, Resting HR, HRV, Breathing. Each bar is centered on "your normal" and filled toward better or worse. Tapping one opens a sheet with that signal's 14-night chart and a shaded normal range.
- **14-night readiness strip:** one heat-colored cell per night. Tap a night to see its score.
- **Today's heat:** an hourly heat-index curve from NWS for the phone's location. The NWS bands are shaded behind it. A second dashed curve shows **your heat**, the effective heat index adjusted for your readiness, so on a bad night the danger arrives earlier in the day. Label the time it crosses each band ("Danger from 1 PM").
- **Today's plan:** a horizontal timeline from shift start to end showing work blocks (warm) and break blocks (shade color), computed from `work_plan` for each hour's heat. This is the "work/rest plan" from the MVP.
- **Acclimatization:** "Day 3 of 14" with a small progress arc. Days 1–7 get a quiet badge: "First week: highest risk."
- **Risk map** (from the MVP): a 2D plot with heat index on the x-axis and readiness on the y-axis, background zones colored by work/rest level, and today's position as a glowing dot with yesterday's as a faded one. Tapping a zone shows its work/rest rule as one line.

### 1.3 Shift tab (live)
- **Hero:** "Next break" with minutes in big Baloo type, inside a thin ring that empties. Below it in small text: "Planned 10:40 · Strain could cut it short."
- **Pulse ribbon:** a scrolling heartbeat line with the current BPM, and a faint horizontal line at the personal limit (180 − age).
- **Core temperature estimate:** a thermometer column from 36.5 to 40 °C with marks at 38.0 and 38.5. Add a **prediction cone** above the fill: the projected core temperature for the next 10 minutes, widening with the Kalman variance. This is the technically interesting visual; make it beautiful.
- **Strain map with comet trail:** heart rate against core temperature, with the last 10 minutes fading behind the current position.
- **Heat stripes:** one stripe per minute of the shift so far, with breaks in shade color.
- **Start / End shift** button. Starting a shift begins recording and a Live Activity.

### 1.4 Alert and break flow (the escalation flow from the MVP; the core of the demo)
1. **Break now:** a full-screen takeover in deep red with one big button, "Taking a break". It triggers a heavy haptic, the band buzz plus red LED, and a time-sensitive notification. The Live Activity turns red.
2. **Not acknowledged within 60 s:** the crew lead is notified on the console, and the phone shows "Crew lead notified".
3. **Still no response after 2 min, or heart rate keeps rising:** "Calling Maria in 10…" with a big Cancel button and a countdown ring, then a Twilio call. In the hidden demo path, `E` jumps straight here.
4. **Break screen:** a recovery chart where heart rate falls toward the 110 line, with an **exponential recovery fit** drawn ahead of the real data. "Cleared in ~2 min" updates as the fit firms up, followed by "Cleared" with a green ring, green band LED and a soft success haptic. Add a hydration nudge: one line with a water icon.
5. Learn each person's recovery time constant across breaks and store it. Later breaks predict "Cleared in" more accurately. Show it on the Me tab as "Your recovery: 3.2 min."

### 1.5 History tab
- A list of past shifts, each a card with its heat-stripe barcode, duration, peak strain and number of breaks. Tap for the full shift replay: a scrubbable timeline driving all the Shift visuals.
- **Alerts log:** time, reason in a few words, and how it ended (break taken / cleared).

### 1.6 Me tab
Band status (battery, worn, last sync), age and limit, emergency contact, crew lead, units (°F/°C), "Your recovery", privacy ("Your crew lead sees: readiness level, live strain, alerts. Never: sleep details."), and sign out.

### 1.7 Lock Screen and Home Screen (this makes it feel shipped)
- **Live Activity and Dynamic Island** using ActivityKit, shown during a shift:
  - Compact view: flame plus "12m".
  - Expanded view: "Next break 12 min", the current BPM and a mini heat-stripe.
  - At zero it turns red with "Break now"; during a break it shows "Cleared in 2 min".
- **Widget** (WidgetKit): small shows the readiness dial; medium shows readiness plus today's heat curve with the danger window.

### 1.8 States
Design every one of these states: band not paired, band off wrist, reconnecting, stale data (more than 2 min), low battery, no location (manual heat index entry), no network (keep working offline and queue alerts), and the first day with no baseline ("Building your baseline · 3 nights left"). Never show an empty chart.

---

## 2. On-device models (technically interesting; this is what judges will ask about)
- Port `models/ectemp.py` (Kalman core temperature) and `models/strain.py` (alert rules, next break) to Swift in `app/ios/Siesta/Models/`. They run **on the phone**, so alerts work without a network.
- Add a **parity test** (XCTest): feed the S2 minute-by-minute heart rate from `data/rides_minute.json` (copied into the test bundle as a fixture) and assert that the Swift core temperature matches Python within 0.02 °C at every minute, and that the alert fires at minute 22.
- Prediction cone: propagate the Kalman state forward 10 minutes, assuming heart rate continues at its 3-minute slope. The band shows ±1.96·√v.
- Recovery fit: HR(t) = HRrest + A·e^(−t/τ), fitted by least squares on each break. τ is stored per user.

## 3. Crew console (desktop): finish it
- Tabs **"Today's plan"** and **"Live"**:
  - Today's plan: the readiness heat grid of all wearers × 14 nights, today's heat curve, and each person's plan bar.
  - Live: crew sorted by urgency.
- Only wearers with a connected band show live numbers. Everyone else shows real readiness and their plan with "Not connected". No fake live data.
- When the phone alert fires, the worker's row slides to the top with a red pulse within 1 s. Escalation steps appear in their row ("Crew lead notified" → "Calling contact").
- Selected-worker view mirrors the phone's Shift visuals at projector scale.

## 4. Presenter mode (hidden; unchanged from v2, plus)
- Presenter keys drive the phone too (through the backend), so a teammate's laptop can fire the whole flow on stage while the phone and band react.
- Add `P` to send a **pairing** demo to the phone: it runs the onboarding pair animation.

## 5. Craft checklist (review every screenshot against this)
- One hero per screen. Nothing competes with it.
- Numbers in Baloo, labels in Instrument Sans (bundle both fonts in the app).
- No text smaller than 13 pt on the phone. No paragraph longer than one line.
- Charts: no default gridlines or legends. Label lines directly. Units in small muted text.
- Motion: everything enters with a spring; live values tween, never jump. Respect Reduce Motion.
- Accessibility: Dynamic Type up to XL without clipping, plus VoiceOver labels on every visual (e.g. "Next break in 12 minutes").
- Haptics carry meaning: light = tick, heavy = alert, success = cleared.
- Every screen is screenshot-reviewed and polished at least twice before done.

## 6. Definition of done
1. `pytest` green, plus the Swift parity tests and unit tests green (`xcodebuild test`).
2. The app builds with `xcodebuild` for the simulator. Simulator screenshots go in `screenshots/v3/`, one for each of:
   - onboarding (welcome, pair), Today, Today → Why sheet, Shift (normal), Shift (near limit, with prediction cone visible), Break now takeover, Calling contact countdown, Break with recovery fit, Cleared, History, Shift replay, Me
   - Lock Screen Live Activity (normal and Break now), Home Screen widget
   - states: off wrist, stale data, building baseline
3. Console screenshots of Today's plan and Live (normal, and with an alert row on top) at 1920×1080.
4. Every MVP feature from the STATUS.md checklist is ticked, with the screenshot that shows it.
5. `scripts/check_copy.sh` (extended to Swift sources) passes.
6. The presenter flow runs end to end: start shift → next break counts down → alert at minute 22 → break → Cleared, with phone, console and Live Activity all updating.
7. STATUS.md is updated with what's real, what's estimated, and what's simulated, plus a 5-line pitch cheat sheet of the technical highlights. Small commits, with no `.env` or `data/` tracked.
