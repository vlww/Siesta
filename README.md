# Siesta

**Heat-stroke prevention tailored to your body's acclimatization.**
The weather app says how hot it is. Siesta says how much heat *you* can take today.

Built on the Sensor Bio band for the SHP x Sensor Bio "Hack the Waveform" hackathon (Dec 4-6, 2026).

- **Heat readiness, every morning.** Last night's resting heart rate, HRV, breathing rate and sleep are compared
  with your own normal. A low score acts like a hotter day, so the same forecast can land in a worse
  National Weather Service heat-index zone. You get a work/rest plan for the afternoon. (The readiness shift and
  the work/rest splits are prototype rules, not an official standard.)
- **Next break.** While working, the hero is a countdown to the next break: the planned work block or the
  projected point where heat strain hits the limit, whichever comes first.
- **Live strain on the job.** Heart rate streams from the band. The US Army ECTemp model estimates core
  temperature from it, and the Physiological Strain Index places you on a strain map. When core temp (est.) is on
  track to hit 38.0 °C within 5 minutes, or heart rate stays above 180 − age, **the band buzzes and glows red**.
  When your heart rate recovers under 110 you're cleared to go back, and it glows green.
- **Crew view.** A supervisor sees every wearer's readiness before the shift (anonymized).
- **Collapse → call.** A hard impact then stillness on the phone starts a 30-s "Are you OK?" countdown, then an
  automated call to the emergency contact.

```
band ──BLE/SDK──> phone app ──WebSocket──> backend (FastAPI) <──WebSocket── laptop dashboard
                     ^  buzz/LED commands  │  Sensor Bio REST, NWS weather, Twilio
```

| Folder | What |
|---|---|
| `models/` | Validated science: readiness, ECTemp, PSI, alert rule (+ regression tests) |
| `backend/` | FastAPI: `/api/crew`, `/api/me`, `/api/heat`, `/api/sdk-token`, `/api/emergency`, `WS /ws/live` |
| `dashboard-v2/` | Crew console (React + TS): Today's plan, Live, `/presenter` |
| `app/ios/` | iPhone app (SwiftUI): Today, Shift, Break/escalation, History, Me, Live Activity + widget; on-device models; `BandSource` → `SensorBioBandSource` |
| `dashboard/`, `app/android/` | v1 dashboard (`/v1`) and Android app |
| `brand/` | Logo, app icon, Baloo 2 font |

## Run
```bash
python3.14 -m venv .venv && .venv/bin/pip install -r requirements.txt
cp .env.example .env            # add your Sensor Bio keys; never commit .env
.venv/bin/python -m pytest
.venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000     # dashboard at http://localhost:8000
.venv/bin/python -m backend.replay_client --ride S2               # phone stand-in: alert at minute 22
cd dashboard-v2 && npm install && npm run build && cd ..          # crew console at /
cd app/ios && xcodebuild -project Siesta.xcodeproj -scheme Siesta -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```
See [STATUS.md](STATUS.md) for what works, what's simulated, and setup steps.

## Data and privacy
Wearer data stays out of the repo (`data/` is gitignored). Wearers appear only as "Wearer N". API keys live
only in the backend's `.env`; the phone gets a single-use SDK token.

## AI disclosure
Built with help from Claude Code (Anthropic).
