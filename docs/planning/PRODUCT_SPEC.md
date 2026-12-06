# Siesta v2: product spec (overrides CLAUDE.md wherever they conflict)

Build Siesta like a product we're about to ship, not a hackathon dashboard. The quality bar is
Apple Health, Whoop, Oura, Strava: glanceable, calm, confident, every pixel earning its place.
The current dashboard and app UI are not good enough. **Rebuild the front ends from scratch**
(`dashboard-v2/`, and new screens in the phone app). Keep the backend, the models and the tests.

## 1. Product principles
- **Glance first.** Every screen answers one question in under 2 seconds. One hero element,
  at most three supporting numbers.
- **No explaining on screen.** Labels, not sentences. Sentences only in alerts (max 8 words).
  The UI never mentions algorithms, models, sources or methods. Depth lives behind an (i)
  that opens a short sheet, and only where truly needed.
- **Plain words.** "Heat strain", "Core temp (est.)", "Heart rate", "Heat readiness", "Next break".
- **Real-product states.** Every screen handles: no band connected, band off wrist, data stale
  (> 2 min), low battery, no network, empty first day. Designed, not an error string.
- **Readable at 4 metres.** The crew console is shown on a projector: hero numbers ≥ 96 px,
  labels ≥ 18 px, nothing below 14 px. Contrast WCAG AA or better.

## 2. Forbidden in any user-facing string, label, file shown in the UI, or screenshot
`bike`, `ride`, `hoodie`, `gym`, `replay`, `demo`, `test`, `simulat*`, `recorded`, `S1b/S2/S3`,
`ECTemp`, `PSI`, `Kalman`, `ACGIH`, `NIOSH`, `model`, `algorithm`, explanatory paragraphs.
Add an automated check (`scripts/check_copy.sh`) that greps the built UI for these and fails.

## 3. Data flow (unchanged backend, product framing)
- The backend streams **"the current shift"** for each worker. The source is server config only:
  `LIVE_SOURCE=band|replay` in `.env`. With `replay`, it plays `data/rides_minute.json["S2"]`
  (minute vitals) and `data/shift_beats.json` (real beat times) as if live. The UI can't tell
  the difference, and must not.
- Live mode: phone app relays SDK streams (`hr`, `bbi`, `hrv`, `rr`) over `/ws/live`.
- Keep all regression tests green (alert at minute 22 on S2; `work_plan(104,58,False)`).

## 4. Core new metric: **Next break**
The hero while working. "Next break in 18 min", counting down, with a thin ring/bar depleting.
- `planned` = minutes left in the current work block (work plan from readiness + heat index).
- `predicted` = minutes until projected heat strain hits the limit (core temp est. 38.0 °C from
  the 5-min trend, or heart rate above 180 − age sustained), minus a 5-min safety buffer.
- Next break = min(planned, predicted), never below 0, smoothed so it doesn't jitter
  (only ever moves down, except after a break).
- At 0 → full-screen **"Break now"** alert, band buzzes + red LED.
- During a break → **"Cleared in ~1 min"** (heart rate recovering toward 110), then **"Cleared"**,
  band green LED.

## 5. Visual components (custom-drawn; no chart-library default styling)
Use SVG/Canvas with d3-scale (web) and SwiftUI Canvas / Compose Canvas (phone). Every component
gets a loading, empty and stale state.

1. **Pulse ribbon.** A scrolling heartbeat line like a bedside monitor, 6–8 s visible, 60 fps.
   Draw a pulse-shaped template (sharp upstroke, slower fall, small dicrotic notch) at every real
   beat time (`bbi` stream live; `shift_beats.json` in replay). Live HR number at the right end,
   gently pulsing on each beat. Line in bone white; a faint glow is fine; no grid.
2. **Strain map with comet trail.** x = core temp (est.) 36.8–39.5 °C, y = heart rate 60–190.
   Background = four soft color fields for heat strain (low / moderate / high / very high).
   Current point = glowing dot; last 10 minutes = fading trail; older path hidden. Zone names only,
   no gridlines.
3. **Thermometer column.** Tall vertical bar, 36.5–40 °C, fills with the heat ramp color at the
   current core temp (est.), two marks: 38.0 "limit", 38.5 "stop". Animated fill (300 ms ease).
4. **Shift heat stripes.** The signature graphic, inspired by climate "warming stripes": one vertical
   stripe per minute of the current shift, colored by heat strain on the ramp; break minutes in
   shade blue. Grows to the right live. No axis; start/now time labels only. Also used as a tiny
   inline strip in every crew row.
5. **Readiness heat grid.** Workers (rows) × last 14 nights (columns), each cell colored by
   heat readiness, sorted most-at-risk first; sick-day flag as a small marker in the cell.
   Hover/tap a cell → that night's score and the one main reason ("short sleep").
6. **Next-break ring.** Thin ring around or under the hero number; depletes; turns ember in the
   last 5 min.
7. **Heat readiness dial (phone Today).** Big number + one word ("Good / Fair / Low") + a small
   position marker on a horizontal heat-readiness scale. No ring cliché.

## 6. Phone app (worker)
- **Today:** heat readiness (number + word + "Why" disclosure with up to 3 drivers vs. normal),
  heat index now and peak today, the day's plan as a horizontal timeline of work/rest blocks,
  primary button **Start shift**.
- **Shift (live):** hero **Next break in N min** + ring; pulse ribbon with HR; heat strain;
  core temp (est.) with mini thermometer; shift heat stripes along the bottom; secondary
  **Take a break**. Band status pill (connected / off wrist / battery).
- **Break:** recovery view: HR line falling toward the cleared line, "Cleared in ~N min", then
  **Back to work**.
- **Alerts:** Break now (full-screen ember, haptic), Are you OK? (30-s countdown after a phone-drop
  impact), Calling (emergency contact + last vitals + location).
- **Me:** age, emergency contact, buddy, band (battery, last sync), units.

## 7. Crew console (desktop, supervisor; the projector screen)
- **Top bar:** Siesta wordmark (brand file, as-is), site name, heat index now + next 8 hours
  sparkline, clock.
- **Left rail, Crew now:** one row per worker: label, status (Working / Break / Alert / Off),
  next break, tiny heat-stripes strip, band icons (off wrist, low battery). Sorted by urgency.
  Alerts pin to top with an ember edge.
- **Main, selected worker:** hero row (Next break · Heat strain · Heart rate · Core temp est.),
  pulse ribbon full width, strain map + thermometer side by side, shift heat stripes full width.
- **Readiness tab:** the readiness heat grid for everyone + today's at-risk list.
- **Toasts:** "Wearer 5 needs a break" (top-right, 6 s, also in an alert log drawer).
- Wearers are "Wearer N" or "Team N" (opt-in file only). Never names.

## 8. Presenter mode (invisible to the audience)
- Hidden keys on the console: `R` start/restart shift feed, `1–4` speed (×1, ×15, ×30, ×60),
  `B` start break, `C` end break, `E` emergency flow, `0` reset. No on-screen hint.
- `/presenter` page (for a teammate's phone): same controls, plus `/presenter/compare`: a
  full-screen slide of three heat-stripe bands for the experiment (labelled there, and only there:
  "T-shirt", "Two hoodies", "Two hoodies + breaks"). This page is not linked from the product.
- The `check_copy.sh` forbidden-word check excludes `/presenter` only.

## 9. Craft
- Brand: wordmark/app icon from `brand/` as-is. Baloo 2 ExtraBold for hero numbers and titles,
  Instrument Sans (or system) for everything else. Type scale: 120 / 48 / 24 / 18 / 14.
- Color: background near-black `#110807`, surface `#1b0e0b`, text bone `#f3e9df`, muted `#a8968c`,
  brand `#6d1530`, heat ramp amber `#f2b45a` → orange `#ef7a2a` → ember `#e0401c` → crimson `#b0120c`,
  shade `#8db7b9` (rest/cleared/good). Color only carries meaning.
- 8-px spacing grid, generous margins, no bordered card grids, no gradients except the
  pulse-ribbon glow, no drop shadows, no emoji, no pill-badge clutter.
- Motion: purposeful only: ribbon scroll, ring depletion, number transitions (≤ 300 ms),
  alert entrance. Respect reduced-motion.
- Web: Vite + TypeScript + React (or Svelte), d3-scale/d3-shape only for math. Phone: SwiftUI
  (iOS) or Compose (Android) with custom Canvas drawing.

## 10. Definition of done
1. `pytest` green (models + backend, incl. regressions).
2. `dashboard-v2` builds; headless screenshots at 1920×1080 and 1440×900 of: Crew now with one
   worker in Alert, selected worker during work, during a break, Readiness tab. Saved to
   `screenshots/` and reviewed by you against this spec; fix anything cluttered, overlapping,
   truncated or below the type minimums before calling it done.
3. Phone app builds from CLI; simulator screenshots of Today, Shift, Break, Break-now alert,
   Are-you-OK, Calling saved to `screenshots/`.
4. `scripts/check_copy.sh` passes (no forbidden words outside /presenter).
5. Presenter keys and `/presenter` work against `LIVE_SOURCE=replay`: next break counts down,
   alert at minute 22, break → cleared.
6. `STATUS.md` updated (run commands, presenter keys, what needs a human). Small commits;
   no `.env` or `data/` tracked.
