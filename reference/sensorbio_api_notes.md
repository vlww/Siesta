# Sensor Bio API + SDK: what we verified (Dec 4, 2026)

Docs: https://developers.sensorbio.com/ (JS-rendered; download the OpenAPI JSON with the
"Download OpenAPI Document" button and save as `reference/openapi.json`).
SDK refs: https://developers.sensorbio.com/sdk/ios/ and https://developers.sensorbio.com/sdk/android/

## REST API (backend only, Organization API key)
- Base: `https://api.sensorbio.com` (old host `api.getsensr.io` is retired; `links.next` still
  returns the old host: swap it).
- **HTTP/2 required.** HTTP 464 = request went over HTTP/1.1. Python: `httpx.Client(http2=True)`
  with `pip install 'httpx[http2]'`.
- Header: `Authorization: APIKey <SENSORBIO_API_KEY>`. Never ship the key to a client.
- Timestamps: UTC epoch **ms**; `tz_offset_mins` alongside. Date params are the user's local date.
- No data: some endpoints return 204, others 200 with empty body. Handle both.
- In biometrics, **0 means "not measured"** (spo2/hrv/brpm often 0). Treat 0 as missing.

Verified working (Dec 4):
| Call | Notes |
|---|---|
| `GET /v1/organizations/users?page=1` | **`page` is required.** Returns `pagination` + `users[]` with `id, name, email, birthday, gender, height, weight, goals`. 46 accounts (all participants). IDs match the export folder names. **Personal data: use id + age only; never display names/emails.** |
| `GET /v1/biometrics?user_id=&last-timestamp=&limit=` | ~5-min snapshots: `bpm, brpm, hrv, spo2, resting_bpm, resting_hrv, state, timestamp`. `last-timestamp=0` starts at the oldest record; pass "now - N hours" in ms for recent data. Daytime HRV/SpO2 are sparse: readiness must use overnight data. |
| `GET /v1/device-info?user_id=` | `devices[]: type, battery_percentage, last_battery_info_updated_at_ts, last_data_uploaded_at_ts`. Use for "band not syncing / low battery" warnings. |

Not yet tested (check params in openapi.json):
- `GET /v1/sleep?user_id=&date=YYYY-MM-DD`: per-night `avg_heart_rate, deep/light/rem/awake mins,
  fall_asleep_mins, sleep_onset, biometrics{bpm,brpm,hrv,resting_bpm,resting_hrv,spo2}, score,
  sleep_accounting{circadian_score, sleep_debt_in_mins}, stages[]`. Primary readiness source.
- `GET /v1/scores?user_id=&date=`: `activity, recovery, sleep` scores (Sensor Bio's own).
- `GET /v1/activities` (workouts), `/v1/steps`, `/v1/calorie/details`.
- `POST /sdk/v1/token`: backend exchanges the **SDK key** for a single-use `sdk_token` the app
  uses to sign in. One token per sign-in; never cache.

Avoid:
- `GET /v1/timeseries/biometrics/cm` (high-frequency HR): documented as discontinued after
  30 Sep 2026. Probably dead; test once, don't depend on it.
- `POST /v1/organizations/data-download/raw/send-request`: EVO legacy devices only.

## Mobile SDK (native: iOS Swift Package `SensorBioSDK`, Android Maven `com.sensorbio:sensorbio-sdk`)
Singleton `sensorBio` (`SB_SDK.shared`). Combine `@Published` state + subjects.

Live streams (Combine `PassthroughSubject`, emit while band connected & streaming):
`hr (ts, bpm)`, `hrv (ts, ms)`, `rr (ts, breaths/min)`, `spo2 (ts, %)`, `bbi (ts, ms)`,
`ppg`, `ecg`, `snr`.

Device control (**the demo moment**):
```swift
try await sensorBio.hapticMotor(pulse: true, intensity: <check range>, for: 2)   // buzz the wrist
try await sensorBio.userLED(red: true, green: false, blue: false, blink: true, for: 5)  // red = take a break
try await sensorBio.userLED(green: true, for: 3)  // green = cleared to go back
```

State worth showing: `connected`, `worn: Bool?` (band on wrist), `batteryLevel`, `lastSyncd`,
`userProfile.age`, `exerciseZoneAttributes` (personal maxHr, rhr), `lastSyncedTemp`.

Pairing: `beginPairing()` → observe `$pairingState` (.scanning(devices) → `selectDevice(id)` →
.awaitingConfirmation: user presses band button → .paired) → `endPairing()`.

Recording: `recordActivity(activityName:minDuration:)` open-ended; `pauseRecording()` /
`resumeRecording()` (= shade breaks); `recordingHRSeries` = per-second HR, back-filled after BT
drops; `finishCurrentRecording()`. Not required for the MVP.

Gaps: **no accelerometer stream** (collapse detection must use the phone's accelerometer);
skin temperature only as `lastSyncedTemp`.

Auth flow: backend `POST /sdk/v1/token` with SDK key → app passes token to SDK sign-in
(method names on the SDK "Authentication" page). For testing, Sensor Bio ships
`sb-sdk-devbackend` (`selftest -sdk-key sbsk_...`, `serve -sdk-key ...`, binds 127.0.0.1:8787;
test only).

Likely snag: one Bluetooth app at a time. Quit the official Sensor Bio app while testing.

## Weather (heat index)
National Weather Service API, free, no key, **User-Agent header required**:
`GET https://api.weather.gov/points/{lat},{lon}` → `properties.forecastGridData` → grid data
(look for an hourly heat-index layer; else compute heat index from temperature + humidity with
the NWS Rothfusz formula). Heat alerts: `GET https://api.weather.gov/alerts/active?point={lat},{lon}`.
Cache ~1 h. December in Austin = "Caution" only, so keep a "preview July" override for the demo.
