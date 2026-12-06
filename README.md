![Siesta: heat-stroke prevention tailored to your body's acclimatization](https://siesta-sensorbio.vercel.app/devpost/00-siesta.gif)

A weather app tells you how hot it is. Siesta tells you how much heat *your* body can take today, helping prevent heat stroke.

> **Crew dashboard:** https://siesta-sensorbio.vercel.app

> **Code:** https://github.com/vlww/Siesta

---

![Project Overview](https://siesta-sensorbio.vercel.app/devpost/01-project-overview.gif)

A *siesta* is a short rest. Siesta is built on one idea: a short break, at the right time, can be the difference between a normal workday and heat stroke. These proactive breaks have the potential to **save lives**.

Today, heat safety mostly means checking the weather forecast and following a fixed work/rest table that's the same for everyone. That table doesn't know who slept four hours, who's coming down with an illness, or who's on their first day in the heat. Those are the people most likely to die.

Siesta combines three things into one live signal:

| | What Siesta reads | Why it matters |
|---|---|---|
| 🌙 **Overnight readiness** | Sleep, resting heart rate, HRV and breathing rate, compared with *your own* normal | A bad night or an oncoming illness lowers heat tolerance |
| ☀️ **Today's heat** | Live National Weather Service hourly forecast, turned into a heat index | How hard the environment is pushing |
| ❤️ **Live biometric data** | Per-second heart rate from the Sensor Bio band, turned into an estimated core temperature and a strain score | What's actually happening to you right now |

When the estimated core temperature is on track to cross the safety limit, **the band on your wrist turns red and buzzes**, about 5 minutes before you get there. No phone or reading needed, which allows workers or athletes to easily understand their status without getting unnecessarily distracted from their task.

Siesta has three parts:
- **An iPhone app** (native SwiftUI) that pairs with the band, runs the live session and drives the band's light.
- **A crew dashboard** (React) where a crew lead or athletic trainer sees everyone's readiness and live strain, and can send a break to any band.
- **A server** (FastAPI) that runs the science and connects everything to the Sensor Bio REST API, the weather service and emergency texting.

![Siesta on iPhone](https://siesta-sensorbio.vercel.app/devpost/screens/app-tour.jpg)

---

![Inspiration](https://siesta-sensorbio.vercel.app/devpost/02-inspiration.gif)

**We're in Austin, and heat is the deadliest weather in Texas.**

Before the hackathon, Sensor Bio gave about 15 participants a Kairos band to wear for two weeks. One of us wore it across Thanksgiving break and a week of college classes. We brainstormed widely (sleep schedulers, fatigue checks for shift workers, early illness detection) and kept coming back to what Sensor Bio asked for: **a new use of the SDK, built on everyone's data.** Being in Texas made heat the obvious problem.

**Heat deaths are badly undercounted.** An NPR / Boston University investigation estimates **about 9,000 US deaths a year are linked to heat** (2018–2025 average), roughly **five times** the official CDC count of about 1,700. Heat illness is invisible and often gets recorded as something else: a heart attack, a fall.

**Construction workers carry the most risk.**
- Construction is about **7% of the US workforce but more than a third of workplace heat deaths** (18 of 55 in 2023). **Texas had more construction heat deaths than any other state** from 2011 to 2023.
- Among construction workers, the risk was **1.21× higher for Hispanic workers and 1.91× higher for workers born in Mexico** (Dong et al., 2019). That's part of why Siesta has a Spanish name and works in English and Spanish.

**Athletes too.** Exertional heat stroke is one of the **three leading causes of death in US high school sports**, and at least **58 high school football players died of it between 1992 and 2024**. It's survivable when it's recognized and treated quickly, so early detection is what matters.

**The first days are the most dangerous.** According to OSHA, **almost half of heat-related worker deaths happen on a worker's first day** on the job, and **over 70% happen in the first week**, before the body has acclimatized. It takes 1–2 weeks to adapt: you sweat more efficiently, lose less salt, and your heart rate and body temperature rise more slowly.

**And the breaks are no longer required.** Austin (2010) and Dallas (2015) required a 10-minute water break every four hours for construction workers. Dallas passed its rule after 25-year-old Roendy Granillo died of heat on a job site. In 2023, Texas passed **HB 2127**, which stops cities from enforcing rules like these. On **Nov 20, 2026**, two weeks before this hackathon, the Texas Supreme Court declined to hear the cities' challenge. Employers can still give breaks, but cities like Austin can't require them anymore, and no state or federal law guarantees one.

![By the numbers: 9,000 US deaths a year linked to heat; 36% of job heat deaths are in construction; 70% of worker heat deaths happen in the first week; 1.91× heat-death risk for Mexico-born construction workers; 58 high school football players lost to heat stroke since 1992](https://siesta-sensorbio.vercel.app/devpost/02b-by-the-numbers.gif)

So we asked: if nobody is going to require the break, **can the body ask for it itself?**

---

![What It Does](https://siesta-sensorbio.vercel.app/devpost/03-what-it-does.gif)

### 1. Every morning: a heat readiness score

Siesta scores your night with four signals from Sensor Bio's computed metrics (time asleep, resting heart rate, resting HRV and overnight breathing rate), each compared with **your own normal nights**. You get a number from 20 to 100 and one word: **Ready**, **Take it easy** or **Not today**. The app shows *why* ("Sleep 3 h 31 min, 40% below your normal"), and a **Take it easy** flag appears when resting heart rate and breathing rate are both well above normal, an early sign of illness.

That score is combined with today's heat forecast. **A low-readiness day is treated like a hotter day**, so your plan for the day (how often to rest, when danger starts *for you*) is personal.

### 2. During work: a traffic light on your wrist

Workers won't check a phone mid-task, and a voice alert won't be heard over a jackhammer. So **the band's own LED becomes the interface:**

| Light | Meaning |
|---|---|
| 🟢 Green | Working, on track |
| 🟡 Yellow | Heart rate elevated, strain rising |
| 🔴 Red, blinking + buzz | **Take a break now** |
| 🔵 Blue | On break |
| 🟣 Purple + buzz | Cleared to go back |

A crew lead can press **Send break** on the dashboard and the worker's band flashes red three times and buzzes.

### 3. Two kinds of breaks

- **Reset (2+ min):** when strain is rising. Over when your heart rate drops under 110 bpm.
- **Cool-down (10+ min):** when your estimated core temperature is close to the limit, or it's Extreme Danger outside. Over only when heart rate is under 110 **and** core temperature has stopped rising.

The home screen always shows **"Next break in X min"**, a countdown to when you're predicted to need one.

### 4. If something goes wrong

- If a **Break now** goes unanswered for 60 seconds, the dashboard shows **Lead notified**. After another 60 seconds (or sooner if heart rate keeps climbing), a 30-second countdown starts and Siesta **texts your emergency contact** with your heart rate, estimated core temperature and location.
- **Fall detection** on the phone: a hard impact followed by stillness triggers an "Are you OK?" countdown.

![Safety features](https://siesta-sensorbio.vercel.app/devpost/screens/app-safety.jpg)

### 5. For the crew lead

The dashboard shows every wearer as a card: readiness, how hot the day "feels" for them, today's heart rate, and a **Send break** button. Click a card for the details: what's driving their readiness, today's heat, their strain map.

![Crew dashboard](https://siesta-sensorbio.vercel.app/devpost/screens/crew.jpg)

![A live Break now on the dashboard](https://siesta-sensorbio.vercel.app/devpost/screens/alert.jpg)

---

![SDK and Biometric Data](https://siesta-sensorbio.vercel.app/devpost/04-sdk-and-biometric-data.gif)

Siesta uses both halves of the Sensor Bio platform: the **mobile SDK** for live data and control of the band, and the **REST API** for everyone's overnight data.

### On the phone: SensorBioSDK 4.3.1

| SDK feature | How Siesta uses it |
|---|---|
| **Sign-in** | A single-use SDK token generated by our server, so the API key never ships inside the app |
| **Pairing** | Scan, select, connect, restore a paired band and unpair, with timeouts and connection-lost handling |
| **`recordActivity`** | Streams **per-second heart rate** with the band's own timestamps |
| **`recordingHRSeries`** | Fills in the gap after a Bluetooth dropout, so no minute is lost |
| **`userLED`** | **The wrist traffic light.** Mixes red, green and blue into the five states, re-sent every 25 s so it never times out |
| **`hapticMotor`** | Steady and pulsed buzz patterns for Break now and Send break |

**The new idea is to use the LED and haptic motor as a status display, not just notifications.** The band shows your heat state at a glance, and a crew lead can reach your wrist from a laptop.

### On the server: the REST API, for everyone's data

| Endpoint | Used for |
|---|---|
| `/v1/sleep` | Nightly computed metrics → readiness for every wearer |
| `/v1/biometrics` | Everyone's heart rate today, on the crew cards |
| `/v1/organizations/users` | User ID and **age only**, which sets each person's heart-rate limit (180 − age) |
| `/v1/device-info` | Band battery and last sync |
| `/v1/token` | Single-use SDK tokens for the app |

`/v1/biometrics` returns at most 50 rows per page, so we walk the day in 5-minute buckets, refresh every 5 minutes, fetch only what's new and cache to disk. The crew dashboard runs on **about 20 real hackathon wearers**.

### What everyone's data showed

We scored every night for all 15 pre-event wearers (about 70 person-nights with complete data):

| Finding | Result |
|---|---|
| Wearers with at least one **"Not today"** morning (readiness under 60) | **8 of 15**, and nothing else in their day would have told them |
| Resting HR after nights under 6 h of sleep (22 nights) vs. normal sleep (48 nights) | **+1.1 SD** above each person's own normal (≈ +3 bpm) |
| HRV after nights under 6 h | **−0.6 SD** (≈ −10 ms) |
| Nights flagged "Take it easy" (possible illness) | 2 |
| Agreement with Sensor Bio's own recovery score | **r = 0.58** over 68 nights: related, but not a copy, because ours is aimed at heat tolerance |

This is a small sample over two weeks, so it shows a pattern, not clinical proof.

**Privacy:** other wearers appear only by first name, with their consent. The API also returns emails, birthdays, height and weight; Siesta never shows or stores any of them.

![Why: the drivers behind a readiness score](https://siesta-sensorbio.vercel.app/devpost/screens/app-data.jpg)

---

![How We Built It](https://siesta-sensorbio.vercel.app/devpost/05-how-we-built-it.gif)

```
Sensor Bio band ──BLE (SDK 4.3.1)──▶ iPhone app ──WebSocket──▶ Siesta server (FastAPI) ◀──WebSocket── crew dashboard (React)
       ▲   LED + haptic commands come back down the same path        │
                                                                     ├─ Sensor Bio REST API: sleep, biometrics, users, device info, SDK tokens
                                                                     ├─ National Weather Service: hourly forecast → heat index
                                                                     └─ Twilio SMS → iMessage fallback → emergency text
```

**The server makes the decisions.** It receives per-second heart rate from the phone, keyed by the band's own timestamp so late or batched readings land in order, and closes each minute as data arrives. Every minute it runs the core-temperature estimate, the strain index, the break rules, a 10-minute forecast and the next-break countdown, then pushes a snapshot to every dashboard (at most once a second) and commands to the phone.

**The phone can also run on its own.** It has a Swift port of the same models, tested against the Python numbers, so a session keeps running with no network. Alerts are queued, never dropped. On reconnect it checks all its known server addresses in parallel (laptop, hotspot, venue Wi-Fi, cloud) and uses the first one that answers.

### The science

In the formulas below, **T** is core body temperature (°C) and **H** is heart rate (bpm).

**1. Heat readiness.** Each of the four overnight signals is compared with your own median night (leave-one-out, at least 3 nights) and turned into a z-score: how many typical night-to-night swings it is from your normal, with the swing size pooled across all wearers. Only changes in the bad direction count:

- **r** = how far resting heart rate rose
- **h** = how far HRV dropped
- **b** = how far breathing rate rose
- **s** = how far sleep time dropped
- **q** = 1 if you slept under 6 hours, otherwise 0

$$
R = \min\big(100,\ \max(20,\ 95 - 8\,(r + h + b + s) - 10\,q)\big)
$$

Readiness then shifts the heat index:

$$
\mathrm{HI}_{\mathrm{feels}} = \mathrm{HI} + 0.3\,^{\circ}\mathrm{F} \times \max(0,\; 75 - R)
$$

**2. Core temperature from heart rate (the US Army ECTemp model).** You can't measure core temperature without swallowing a thermometer pill. The US Army Research Institute of Environmental Medicine (Buller et al., 2013) showed it can be *estimated* from heart rate alone with a Kalman filter. Core temperature is the hidden state, drifting slowly from minute to minute; heart rate is the measurement, linked to core temperature by a fitted curve:

$$
T_t = T_{t-1} + w_t, \qquad w_t \sim \mathcal{N}(0,\ \gamma^2), \qquad \gamma = 0.022
$$

$$
H_t = -4.5714\,T_t^2 + 384.4286\,T_t - 7887.1 + v_t, \qquad v_t \sim \mathcal{N}(0,\ \sigma^2), \qquad \sigma = 18.88
$$

Each minute, starting from 37.1 °C, the filter predicts and then corrects itself with the new heart rate. P is how uncertain the estimate is, c is the slope of the curve and k is how much to trust the new reading:

$$
P^- = P_{t-1} + \gamma^2, \qquad c = -9.1428\,\hat T_{t-1} + 384.4286
$$

$$
k = \frac{c\,P^-}{c^2 P^- + \sigma^2}, \qquad \hat T_t = \hat T_{t-1} + k\,\big(H_t - (-4.5714\,\hat T_{t-1}^2 + 384.4286\,\hat T_{t-1} - 7887.1)\big), \qquad P_t = (1 - k\,c)\,P^-
$$

The published accuracy is about **0.3 °C RMSE**, so Siesta always labels it **"core temp, est."** The server also projects it 10 minutes ahead along the 3-minute heart-rate trend, with a 95% band of the estimate ± 1.96 × √P: the forecast cone in the app.

**3. Physiological Strain Index** (Moran et al., 1998), on a 0–10 scale, where T₀ is the starting core temperature and H₀ = 68 bpm is resting heart rate:

$$
\mathrm{PSI} = 5\,\frac{T_t - T_0}{39.5 - T_0} + 5\,\frac{H_t - H_0}{180 - H_0}
$$

**4. Break rules.** A break is due when **any** of these is true:

| Rule | Source |
|---|---|
| Estimated core temp is **on track to reach 38.0 °C within 5 minutes** (from its slope over the last 5 min) | NIOSH / ACGIH limit for unacclimatized workers |
| Heart rate above **180 − age** for 2 minutes in a row | ACGIH sustained heart-rate limit |
| Estimated core temp at or above 38.0 °C (backstop) | NIOSH / ACGIH |
| 60 minutes since the last break | Employer floor |

The first rule is the important one: **it's a prediction, not a reaction.** Siesta uses 38.0 °C for everyone, the more conservative limit, rather than 38.5 °C for acclimatized workers.

**5. Personal recovery speed.** Siesta fits each real break to this curve, where H₀ is resting heart rate:

$$
H(t) = H_0 + A\,e^{-t/\tau}
$$

and shows the time constant τ on the Me screen ("Your recovery: 2.7 min").

### The stack

- **iPhone:** SwiftUI, SensorBioSDK, a Metal heat-shimmer shader on the onboarding sunset, a Home Screen widget, a Lock Screen Live Activity, offline caching. English and Spanish.
- **Dashboard:** React 19 + TypeScript + Vite. Every chart is hand-built SVG (d3 for the math only, no chart library). Cached in localStorage so it still renders if the network drops.
- **Server:** Python, FastAPI, uvicorn, httpx (HTTP/2), numpy and pandas. Docker on Render; the dashboard is a static site on Vercel.
- **Messaging:** Twilio SMS, with an iMessage fallback when the server runs on a Mac.
- **One design system:** a script generates the dashboard's colors and wording from the iPhone app's theme file, so they always match. Another script fails the build if any on-screen text says "test" or "simulated", or runs over six words.

---

![Invention and Innovation](https://siesta-sensorbio.vercel.app/devpost/06-invention-and-innovation.gif)

### Most heat rules only look at the thermometer. Siesta looks at you.

The standard approach today is a **heat index or WBGT reading plus a fixed work/rest table**: at "Danger," everyone works 25 minutes and rests 15. It's the same for the 20-year veteran who slept eight hours and the new hire on day one who slept four.

Wearables for industrial heat stress do exist. What's new about Siesta is **what it combines, and where it puts the answer:**

1. **Acclimatization and personal readiness come first.** Most deaths happen in a worker's first days, before the body adapts. Siesta records your first day in the heat, scores every night against *your own* normal, and treats a bad night as a hotter day. A heat index can't tell the difference between two people standing in the same sun; Siesta can.
2. **It predicts instead of reacting.** It forecasts estimated core temperature and warns about 5 minutes **before** the limit.
3. **Two kinds of breaks, from our own experiment** (below): short resets for heart rate, longer cool-downs for core temperature.
4. **The band is the display.** The answer is a light on your wrist that needs no phone, no reading and no language. And it's a consumer band, not specialist industrial equipment.

### Our primary research: a heat wave in a college gym

It was November, so there was no Texas summer to test in. We made our own heat stress: **the same rider on the same stationary bike for 30 minutes, three times, once in a T-shirt and twice in two hoodies and long pants**, with the band in workout mode.

![The gym experiment](https://siesta-sensorbio.vercel.app/devpost/screens/gym.jpg)

| | T-shirt | Two hoodies | Two hoodies + breaks |
|---|---|---|---|
| Breaks | None | None | 2 (minutes 10–12 and 23–25) |
| Peak heart rate | 146 bpm | **168 bpm** | 157 bpm |
| Peak core temp (est.) | 37.87 °C | **38.14 °C** | 37.99 °C |
| Peak strain (PSI) | 5.1 | **6.4** | 5.4 |
| Skin temp rise (measured) | +1.4 °C | **+3.6 °C** | +2.5 °C |
| Minutes over heart-rate limit (162 bpm) | 0 | **8** | 0 |
| Crossed the 38.0 °C limit? | No | **Yes, at minute 27** | No |

**Siesta's alert fired at minute 22 of the two-hoodie ride** ("on track to reach 38.0 °C in about 4 minutes"), **about 5 minutes before** the estimate crossed the limit. That moment is a regression test in both the Python and Swift code.

![The experiment, side by side](https://siesta-sensorbio.vercel.app/devpost/screens/compare.jpg)

**The finding that shaped the product:** heart rate recovered fast during breaks (**155 → 132 → 110 → 99 bpm** over the first few minutes, under the 110 bpm "cleared" line in about 2 minutes). **But estimated core temperature didn't fall during the short breaks; it only stopped rising.** Each round started where the last one ended. A heart-rate-only break would send you back too early, so Siesta adds a longer **cool-down** when the core estimate gets near the limit.

We also compared rest time on the breaks ride's 31 working minutes: the fixed **Danger** table calls for **15 minutes** of rest; Siesta's rules gave **10 minutes**, as one cool-down at the moment it was needed. **Personal doesn't just mean safer; it can also mean fewer unnecessary stops**, which matters when you're asking employers to adopt it.

---

![Health Outcomes](https://siesta-sensorbio.vercel.app/devpost/07-health-outcomes.gif)

**Heat stroke is preventable, and survivable when caught early.** The problem is that nobody notices until someone collapses. Siesta moves the warning earlier in three places:

- **Before the shift:** "Not today" on a bad morning. In our data, more than half of the wearers had at least one, with no other sign in their day. A crew lead can see it and give that person lighter work.
- **During the shift:** a red light about 5 minutes **before** the estimated limit, not after a collapse. The break lasts until the body has actually recovered.
- **When something goes wrong:** an unanswered alert escalates to the crew lead and then to an emergency contact, automatically. Falls trigger a check-in.

**Who it helps most:**
- **New construction workers in their first week**, when over 70% of heat deaths happen, especially in Texas, where cities can no longer require water breaks.
- **High school athletes in August preseason**, where exertional heat stroke is one of the top three causes of sports deaths, and an athletic trainer could watch a whole team at once.
- **Anyone working outside on a bad day:** short sleep, a cold coming on or a long week all lower heat tolerance, and that's what Siesta measures.

Because it runs on a consumer band and a phone, with the light doing the talking, it can reach the workers who need it most: people who won't stop to read a screen, and who may not read English.

---

![Challenges](https://siesta-sensorbio.vercel.app/devpost/08-challenges.gif)

- **No heat in December.** We had to make our own. Two hoodies on a stationary bike raised skin temperature 3.6 °C and pushed the core estimate over the limit, enough to test the full alert loop.
- **Pedaling looked like a heartbeat.** Our first control ride wasn't in workout mode, so it only captured short bursts, and one read **~85 bpm, which was the pedaling cadence (~82 rpm), not the heart**. Motion leaks into the optical sensor. We rebuilt heart rate from the **raw 50 Hz PPG and accelerometer data**: band-pass filter (0.8–3.4 Hz), 10-second spectra every 2 seconds, suppress every frequency where the accelerometer is strong (plus the cadence's half and double), then a **Viterbi algorithm** tracks the most likely heart-rate path with a limit on how fast heart rate can change. Then we redid the control ride in workout mode.
- **Continuous data only in workout mode.** Outside it, the band samples 42 seconds about every 5 minutes. We used `recordActivity` for per-second data in sessions, and `recordingHRSeries` to back-fill after Bluetooth dropouts.
- **Broken CSV exports.** The computed sleep files contained unquoted lists that broke standard CSV parsers, so we wrote our own.
- **Short breaks that kept re-firing.** A simple "37.7 °C means rest" trigger re-fired 2–3 minutes after every return and moved our tested minute-22 alert. We replaced it with the slope-based prediction plus the cool-down break.
- **Demo-day networking.** The phone, laptop and cloud server had to find each other on venue Wi-Fi, a hotspot or the internet with no setup, so the app tries every address in parallel. Twilio trial accounts can't text unregistered numbers, so we added an iMessage fallback.
- **Making it look like a product, not a hackathon.** Our first dashboard looked like a generic data dashboard. We rebuilt it to an Apple Health / Oura quality bar: one hero number per screen, labels instead of paragraphs, custom charts in a heat palette, and no demo controls in the product.

---

![Accomplishments](https://siesta-sensorbio.vercel.app/devpost/09-accomplishments.gif)

- **A complete product in three days:** a native iPhone app with a widget and Live Activity, a live crew dashboard and a deployed server, all working with a real band.
- **About 9,400 lines of code** (≈ 5,000 Swift, ≈ 2,300 Python, ≈ 2,100 TypeScript) over **68 commits**, with **55 tests** (44 pytest, 11 XCTest).
- **The band's light as the interface**, controlled live by the server and by a crew lead from a laptop.
- **Real science, ported twice.** ECTemp, PSI and the break rules run in Python on the server and in Swift on the phone, with tests holding both to the same numbers, including the minute-22 alert.
- **Our own experiment.** We designed it, ran it, rebuilt the raw signal and changed the product because of what it showed.
- **Everyone's data.** Readiness for every pre-event wearer, validated against Sensor Bio's recovery score (r = 0.58), and a crew view of about 20 live wearers.

---

![What's Next](https://siesta-sensorbio.vercel.app/devpost/10-whats-next.gif)

- **Validate on real crews.** Compare the core estimate against ingestible core-temperature pills, and test alert timing with workers instead of one rider in a gym.
- **Build acclimatization into the limits.** Be more conservative in the first two weeks, following OSHA's "Rule of 20%" (20% of a normal shift in the heat on day one, then build up), and learn each person's acclimatization curve.
- **WBGT alongside the heat index**, from on-site sensors or forecast models, since direct sun matters.
- **Critical Alerts** on iOS so Break now gets through on silent or Do Not Disturb.
- **Buddy alerts:** if a worker doesn't respond, a nearby crewmate's band buzzes.
- **Pilots** with a Texas construction crew and a high school athletic trainer during August preseason.
- **Employer reporting:** break compliance and heat exposure logs, and an Android app.

Cities can't require the break anymore. **Siesta lets the body ask for it.**

---

### References

- NPR / Boston University, heat death tracker (Aug 31, 2026): https://www.npr.org/2026/08/31/nx-s1-5724225/heat-wave-death-toll-tracker
- CPWR construction heat deaths report, via Carrier Management: https://www.carriermanagement.com/news/2025/08/18/278494.htm
- Dong XS et al., *Am J Ind Med*, 2019: https://pubmed.ncbi.nlm.nih.gov/31328819/
- Exertional heat stroke in high school sports (CBS News): https://www.cbsnews.com/news/student-athletes-heat-stroke-treatment-methods
- High school football heat stroke deaths, Korey Stringer Institute (Insurance Journal): https://www.insurancejournal.com/news/southeast/2024/09/23/793947.htm
- Korey Stringer Institute / NATA roundtable: https://pmc.ncbi.nlm.nih.gov/articles/PMC8063668
- OSHA, Protecting New Workers: https://www.osha.gov/heat-exposure/protecting-new-workers
- CDC MMWR, 2014: https://pmc.ncbi.nlm.nih.gov/articles/PMC4584656
- Texas Tribune on HB 2127 (2023): https://www.texastribune.org/2023/06/16/texas-heat-wave-water-break-construction-workers
- Texas Tribune, Texas Supreme Court (Nov 20, 2026): https://www.texastribune.org/2026/11/20/death-star-bill-texas-supreme-court/
- Buller MJ et al., "Estimation of human core temperature from sequential heart rate observations," *Physiological Measurement* 34:781, 2013
- Moran DS, Shitzer A, Pandolf KB, "A physiological strain index to evaluate heat stress," *Am J Physiol*, 1998
- ACGIH Heat Stress and Strain TLV; NIOSH criteria for occupational heat exposure

---

## Project layout

| Folder | What's in it |
|---|---|
| `models/` | The science: readiness, ECTemp core-temperature estimate, PSI, break rules, raw-PPG heart rate (Viterbi), Sensor Bio CSV parser, with regression tests |
| `backend/` | FastAPI server: REST endpoints, `WS /ws/live`, Sensor Bio API client, NWS heat index, emergency texting |
| `dashboard-v2/` | Crew dashboard (React 19 + TypeScript + Vite), plus `/presenter` and `/presenter/compare` |
| `app/ios/` | iPhone app (SwiftUI): app, Home Screen widget, Live Activity, XCTests |
| `scripts/` | Design-token generator, copy check, deploy and screenshot helpers |
| `brand/` | Logo, app icon and fonts |
| `devpost/` | This write-up, the animated banners (`banners/`) and the gallery images (`gallery/`) |
| `data/` | Wearer exports and derived data. **Gitignored**, never committed |

## How to run

### What you need
- macOS with **Python 3.14**, **Node 20+** and **Xcode 26** (the Sensor Bio SDK 4.3.1 binary needs Swift 6.3 or newer)
- A Sensor Bio organization **API key** and **SDK key**, and a Sensor Bio band for live sessions
- Optional: a Twilio account for real emergency texts

Without a Sensor Bio key, the server reads exported files from `data/` instead of the live API. Without a band, it can replay the recorded two-hoodie ride as if it were live.

### 1. Server

```bash
python3.14 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env
```

Fill in `.env` (it's gitignored; never commit it):

| Variable | Used for |
|---|---|
| `SENSORBIO_API_KEY` | Organization key for the REST API (crew readiness, today's heart rate, battery) |
| `SENSORBIO_SDK_KEY` | Mints single-use SDK tokens for the phone, so no key ships in the app |
| `MY_USER_ID` | The Sensor Bio user ID of the person wearing the band in live sessions |
| `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER`, `EMERGENCY_CONTACT_NUMBER` | Optional: real emergency texts. Without them, texts are simulated and labelled "Not a real text" |
| `NWS_USER_AGENT` | Contact string the National Weather Service requires on every request |

Then start it:

```bash
.venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000
```

Useful settings (put them in `.env` or in front of the command):

| Setting | Effect |
|---|---|
| `LIVE_SOURCE=replay` | Plays the recorded two-hoodie ride as if live (no band needed). Default `band` |
| `HEAT_SOURCE=july` | Uses a typical Austin July day instead of today's NWS forecast, for demos in winter |
| `DISPLAY_NAMES=off` | Shows other wearers as "Wearer N" instead of first names |
| `IMESSAGE_FALLBACK=off` | Turns off the Messages fallback for emergency texts on a Mac |
| `SIESTA_ACCESS_KEY` | Requires a key for the public deployment. Off when unset |

### 2. Crew dashboard

```bash
cd dashboard-v2
npm install
npm run build
cd ..
```

The server then serves the dashboard at **http://localhost:8000** (presenter view at `/presenter`, experiment slide at `/presenter/compare`). For live reloading while you work on it, run `npm run dev` in `dashboard-v2/`: it proxies `/api` and `/ws` to the server on port 8000.

### 3. iPhone app

Open `app/ios/Siesta.xcodeproj` in Xcode 26, pick the **Siesta** scheme and run it on an iPhone (pairing a band needs a real phone; the simulator works for everything else). Or from the command line:

```bash
cd app/ios
xcodebuild -project Siesta.xcodeproj -scheme Siesta -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The app finds the server by itself: on every reconnect it tries its saved addresses in parallel and uses the first that answers. To point it at your laptop, launch it with `-server http://<your-mac-ip>:8000` (saved for next time), and optionally `-servers a,b,c` for backup addresses. Then open **Me → Pair band** to connect the Sensor Bio band.

### 4. Try it without a band

With the server running, this plays the two-hoodie ride through the live pipeline like a phone would. Watch the dashboard: the alert fires at **minute 22**.

```bash
.venv/bin/python -m backend.replay_client --ride S2
```

### 5. Tests

```bash
.venv/bin/python -m pytest -q        # models + server, including the minute-22 alert and the Danger work plan
scripts/check_copy.sh                # fails if on-screen text says "test"/"simulated" or runs over six words
cd app/ios && xcodebuild test -project Siesta.xcodeproj -scheme Siesta -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

### 6. Deploy (optional)

- **Server:** `render.yaml` is a Render Blueprint (Docker, free plan). Create a Blueprint from this repo, fill in the secret values when asked, and add your data bundle as the Secret File `siesta_data.json` (made with `scripts/make_deploy_bundle.py`).
- **Dashboard:** `dashboard-v2/vercel.json` builds a static site with `vite build --mode vercel`, pointed at the Render server.

## Privacy

Wearer data never goes in the repo (`data/` is gitignored). Other wearers are shown by first name only with their consent, or as "Wearer N". Emails, birthdays, height and weight from the API are never shown or stored. API keys live only in the server's `.env` or the host's secret store.

## AI disclosure

Built with help from Claude Code (Anthropic).
