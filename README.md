---

![Siesta: heat-stroke prevention tailored to your body's acclimatization](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/00-siesta.gif)

A weather app tells you how hot it is. Siesta tells you how much heat *your* body can take today, helping prevent heat stroke.

> **Crew dashboard:** https://siesta-sensorbio.vercel.app

> **Code:** https://github.com/vlww/Siesta

> **Demo video:** https://www.youtube.com/watch?v=Lz-9EEUIBKw

---

![Project Overview](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/01-project-overview.gif)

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

### The demo in four scenes

1. **The situation.** A construction worker is in his first week on an Austin construction crew in July. He slept under 6 hours last night.
2. **The risk or uncertainty.** The heat index says "Danger," but the crew's work/rest table treats the construction worker the same as a 20-year veteran. He can't feel that his core temperature is climbing, and nobody requires a break.
3. **The working solution.** In the morning, Siesta gives the worker a **"Take it easy"** readiness score and explains why ("Sleep 40% below your normal"). It then treats the day as hotter *for him*. During work, the band is green, then yellow, then **red and buzzing** about 5 minutes before his estimated core temperature reaches 38.0 °C. His crew lead sees the same alert on the dashboard.
4. **The outcome.** The construction worker takes a cool-down break. The band turns blue, then **purple** once his heart rate has recovered and his core temperature has stopped rising. If he hadn't responded, the alert would have escalated to his crew lead and then to his emergency contact.


---

![Execution](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/02-execution.gif)

## Execution: the working core feature

**The core feature in one sentence:** a worker's band turns red and buzzes about 5 minutes *before* their estimated core temperature reaches the 38.0 °C safety limit.

**What the demo shows working, live, with a real Sensor Bio band:**

| Step | What you see | What's actually running |
|---|---|---|
| 1. Morning readiness | A score from 20–100 with a reason ("Sleep 3 h 31 min, 40% below your normal") | Real overnight data from the Sensor Bio API, compared with each person's own normal |
| 2. Live session | Heart rate updating every second on the phone and the strain map | `recordActivity` streaming from the band over Bluetooth to the server |
| 3. The prediction | Estimated core temperature with a 10-minute forecast cone | The US Army ECTemp Kalman filter, recalculated every minute |
| 4. **The alert** | **The band glows red and buzzes**; the dashboard shows **Break now** | Server break rules → WebSocket → phone → `userLED` + `hapticMotor` |
| 5. Recovery | Blue during the break, then purple + buzz when it's safe to go back | Heart rate under 110 bpm and core temperature no longer rising |
| 6. Crew lead | **Send break** on the laptop makes a worker's band flash red | Dashboard → server → phone → band |
| 7. Escalation | "Lead notified," then a countdown and an emergency text | Twilio, with an iMessage fallback (labeled "Not a real text" in demo mode) |

**How we know it works:** the minute-22 alert from our recorded heat ride is a **regression test in both Python and Swift**, so the phone and the server must agree on exactly when a break is due. The phone also runs the same models on its own when the network drops.

**Try it without a band:** replay mode plays our recorded heat ride through the live pipeline so you can watch the alert fire at minute 22. The commands are under **How to try it** below.

---

![Inspiration](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/03-inspiration.gif)

**We're in Austin, and heat is the deadliest weather in Texas.**

Before the hackathon, Sensor Bio gave about 15 participants a Kairos band to wear for two weeks. One of us wore it across Thanksgiving break and a week of college classes. We brainstormed widely (sleep schedulers, fatigue checks for shift workers, early illness detection) and kept coming back to what Sensor Bio asked for: **a new use of the SDK, built on everyone's data.** Being in Texas made heat the obvious problem.

**Heat deaths are badly undercounted.** An NPR / Boston University investigation estimates **about 9,000 US deaths a year are linked to heat** (2018–2025 average), roughly **five times** the official CDC count of about 1,700. Heat illness is invisible and often gets recorded as something else: a heart attack, a fall.

**Construction workers carry the most risk.**
- Construction is about **7% of the US workforce but more than a third of workplace heat deaths** (18 of 55 in 2023). **Texas had more construction heat deaths than any other state** from 2011 to 2023.
- Among construction workers, the risk was **1.21× higher for Hispanic workers and 1.91× higher for workers born in Mexico** (Dong et al., 2019). That's part of why Siesta has a Spanish name and works in English and Spanish.

**Athletes too.** Exertional heat stroke is one of the **three leading causes of death in US high school sports**, and at least **58 high school football players died of it between 1992 and 2024**. It's survivable when it's recognized and treated quickly, so early detection is what matters.

**The first days are the most dangerous.** According to OSHA, **almost half of heat-related worker deaths happen on a worker's first day** on the job, and **over 70% happen in the first week**, before the body has acclimatized. It takes 1–2 weeks to adapt: you sweat more efficiently, lose less salt, and your heart rate and body temperature rise more slowly.

**And the breaks are no longer required.** Austin (2010) and Dallas (2015) required a 10-minute water break every four hours for construction workers. Dallas passed its rule after 25-year-old Roendy Granillo died of heat on a job site. In 2023, Texas passed **HB 2127**, which stops cities from enforcing rules like these. On **Nov 20, 2026**, two weeks before we built Siesta, the Texas Supreme Court declined to hear the cities' challenge. Employers can still give breaks, but cities like Austin can't require them anymore, and no state or federal law guarantees one.

![By the numbers: 9,000 US deaths a year linked to heat; 36% of job heat deaths are in construction; 70% of worker heat deaths happen in the first week; 1.91× heat-death risk for Mexico-born construction workers; 58 high school football players lost to heat stroke since 1992](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/03b-by-the-numbers.gif)

So we asked: if nobody is going to require the break, **can the body ask for it itself?**

---

![What It Does](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/04-what-it-does.gif)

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

### What happens when Siesta is wrong, offline or unavailable

| If… | What Siesta does |
|---|---|
| **The network drops** | The phone keeps running the full session on its own, using a Swift port of the same models that is tested against the server's numbers. Alerts are queued, never dropped. On reconnect, it tries all its known server addresses at once and uses the first one that answers. |
| **Bluetooth drops** | `recordingHRSeries` fills in the missed heart-rate data from the band's memory, so no minute is lost from the estimate. |
| **The dashboard loses connection** | It's cached in localStorage, so the crew lead still sees the last known state. |
| **SMS isn't available** | Emergency texts fall back from Twilio to iMessage. |
| **Siesta warns when it didn't need to** | The cost is a short break. A reset ends as soon as heart rate drops under 110 bpm, usually in about 2 minutes in our test. |
| **Siesta misses a rising temperature** | Several independent rules act as backstops. A break is also triggered by sustained heart rate above 180 − age, by an estimate at or above 38.0 °C, or by 60 minutes without a break. A crew lead can also send a break by hand at any time. |
| **The tool is unavailable altogether** | Siesta is meant to add to existing heat safety practice (water, shade, rest, the employer's heat plan), not replace it. If someone has symptoms, call 911 no matter what the band shows. |

### 5. For the crew lead

The dashboard shows every wearer as a card: readiness, how hot the day "feels" for them, today's heart rate, and a **Send break** button. Click a card for the details: what's driving their readiness, today's heat, their strain map.

![Crew dashboard](https://siesta-sensorbio.vercel.app/devpost/screens/crew.jpg)

![A live Break now on the dashboard](https://siesta-sensorbio.vercel.app/devpost/screens/alert.jpg)

### Accessibility and ease of use

- **No reading, no language, no phone.** The main interface is the color of the band's light plus a buzz, so it works for workers who won't stop to read a screen and for those who may not read English.
- **Two senses.** Every important state change (Break now, Send break, Cleared) comes with both a light and a haptic pattern, so a worker who misses one still gets the other.
- **English and Spanish** throughout the iPhone app.
- **Short, plain words.** A build script fails if any on-screen label runs over six words. Each screen shows one main number, and labels replace paragraphs.
- **It explains itself.** Every readiness score lists the drivers behind it (for example, "Sleep 3 h 31 min, 40% below your normal"), instead of just raising an alarm.
- **Shown in more than one place.** The Home Screen widget, the Lock Screen Live Activity, the wrist light and the crew dashboard all show the same state.

---

![SDK and Biometric Data](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/05-sdk-and-biometric-data.gif)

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

We scored every night for all 15 band wearers (about 70 person-nights with complete data):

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

### Trust & Responsible Design: privacy, data and safeguards

- **Collects less than it could.** From each profile Siesta uses **age only** (for the 180 − age heart-rate limit), never emails, birthdays, height or weight. Location goes only into the emergency text to the wearer's **own** contact, after an unanswered alert. Raw exports in `data/` are gitignored.
- **Consent and safe demo data.** Wearers agreed to appear by first name; `DISPLAY_NAMES=off` shows "Wearer N" instead. `LIVE_SOURCE=replay` replays our own recorded ride, and without Twilio credentials emergency texts are simulated and labeled **"Not a real text."**
- **Secure by default.** The Sensor Bio API key stays on the server; the app signs in with a **single-use token**, and the public deployment can require an access key.
- **Honest about uncertainty.** Core temperature is always labeled **"core temp, est."** with a **95% uncertainty cone**, readiness scores show their reasons, and Siesta uses the more conservative **38.0 °C** limit for everyone.
- **Avoids new risks.** Siesta adds to normal heat safety practice; it is not a guarantee or a replacement for emergency services. A false alarm costs a short rest, and it only cuts total rest when the data supports it.

---

![How We Built It](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/06-how-we-built-it.gif)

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

**2. Core temperature from heart rate (the US Army ECTemp model).** You can't measure core temperature without swallowing a thermometer pill, but the US Army Research Institute of Environmental Medicine (Buller et al., 2013) showed it can be *estimated* from heart rate alone with a Kalman filter. Core temperature is the hidden state, drifting slowly each minute; heart rate is the measurement, linked to it by a fitted curve:

$$
H = -4.5714\,T^2 + 384.4286\,T - 7887.1
$$

Starting at 37.1 °C, the filter predicts and then corrects itself with each minute's heart rate. The published accuracy is about **0.3 °C RMSE**, so Siesta always labels it **"core temp, est."** The server also projects it 10 minutes ahead with a 95% uncertainty band: the forecast cone in the app.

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

![Originality](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/07-originality.gif)

## Originality: what makes Siesta distinctive

### Most heat rules only look at the thermometer. Siesta looks at you.

The standard approach today is a **heat index or WBGT reading plus a fixed work/rest table**: at "Danger," everyone works 25 minutes and rests 15. It's the same for the 20-year veteran who slept eight hours and the new hire on day one who slept four.

Wearables for industrial heat stress do exist. What's new about Siesta is **what it combines, and where it puts the answer:**

1. **Acclimatization and personal readiness come first.** Most deaths happen in a worker's first days, before the body adapts. Siesta records your first day in the heat, scores every night against *your own* normal, and treats a bad night as a hotter day. A heat index can't tell the difference between two people standing in the same sun; Siesta can.
2. **It predicts instead of reacting.** It forecasts estimated core temperature and warns about 5 minutes **before** the limit.
3. **Two kinds of breaks, from our own experiment** (below): short resets for heart rate, longer cool-downs for core temperature.
4. **The band is the display.** The answer is a light on your wrist that needs no phone, no reading and no language. And it's a consumer band, not specialist industrial equipment.

| | Fixed work/rest table | Siesta |
|---|---|---|
| **What it looks at** | The heat index | The heat index **plus** your sleep, resting heart rate, HRV, breathing rate and live heart rate |
| **Who it's for** | Everyone the same | Each person, compared with their own normal nights |
| **When it warns** | On a schedule | About 5 minutes **before** your estimated limit |
| **How long you rest** | Fixed | Until your body has actually recovered (two kinds of breaks) |
| **Where the answer appears** | A chart posted on site | A light and a buzz on your wrist: no phone, no reading, no language |
| **Equipment** | None | A consumer wristband, not specialist industrial gear |

---

![Demo and Iteration](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/08-demo-and-iteration.gif)

## Demo & Iteration: how testing shaped the build

Almost every major design choice in Siesta came from a test that surprised us.

| # | What we tested | What we saw | What we changed |
|---|---|---|---|
| 1 | **The gym heat experiment:** the same rider, three 30-minute rides | Heart rate recovered within about 2 minutes of a break, but **estimated core temperature didn't drop**. It only stopped rising. | Added a second, longer **cool-down** break that only ends once core temperature has stopped rising, alongside the short reset |
| 2 | **Our first alert rule:** "rest at 37.7 °C" | It fired again 2–3 minutes after every return to work | Replaced it with a **trend-based prediction** (on track to reach 38.0 °C within 5 minutes), which fires once, earlier |
| 3 | **Our first control ride** | One reading was ~85 bpm, which was actually the pedaling rhythm (~82 rpm), not the heartbeat | Rebuilt heart rate from the raw 50 Hz sensor data with motion filtering, then redid the ride in workout mode |
| 4 | **Bluetooth in real use** | Data stopped coming in during dropouts | Added `recordingHRSeries` back-filling so no minute is lost from the estimate |
| 5 | **Emergency texting** | Twilio trial accounts can't text unregistered numbers | Added an iMessage fallback |
| 6 | **Showing the dashboard to others** | It looked like a generic data dashboard | Rebuilt it around one main number per screen, short labels and custom heat-colored charts |

**What changed after our first test:** the gym experiment turned "a break is a break" into **two kinds of breaks**, and it gave us our most important regression test. The moment the alert fired (minute 22) is now locked in by tests in both Python and Swift, so later changes can't silently move it.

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

### Testing: a normal case, a confusing case and a failure case

| Case | What we tested | Result |
|---|---|---|
| **Normal case** | T-shirt ride, 30 minutes, light heat stress | The estimate peaked at 37.87 °C, below the limit, with 0 minutes over the heart-rate limit. No heat-based break was triggered, so Siesta didn't interrupt work it didn't need to. |
| **Confusing case** | Pedaling read as a heartbeat, and a simple 37.7 °C trigger that kept re-firing | Both fixed; see rows 2 and 3 of the Demo & Iteration table above. |
| **Failure case (the danger we're preventing)** | Two-hoodie ride with no breaks: the estimate crossed **38.0 °C at minute 27** | Siesta's alert fired at **minute 22**, about 5 minutes early. With breaks taken, the same rider in the same clothing **peaked at 37.99 °C** and spent **0 minutes** over the heart-rate limit. |

**Automated tests:** `pytest` covers the models and server, `xcodebuild test` runs the Swift XCTests, and `scripts/check_copy.sh` checks on-screen wording. The **minute-22 alert is a regression test in both Python and Swift**, so the phone and server must agree on when a break is due.


---

![Value to Users](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/09-value-to-users.gif)

## Value to Users

**Heat stroke is preventable, and survivable when caught early.** The problem is that nobody notices until someone collapses. Siesta moves the warning earlier in three places:

- **Before the shift:** "Not today" on a bad morning. In our data, more than half of the wearers had at least one, with no other sign in their day. A crew lead can see it and give that person lighter work.
- **During the shift:** a red light about 5 minutes **before** the estimated limit, not after a collapse. The break lasts until the body has actually recovered.
- **When something goes wrong:** an unanswered alert escalates to the crew lead and then to an emergency contact, automatically. Falls trigger a check-in.

**Who it helps most:**
- **New construction workers in their first week**, when over 70% of heat deaths happen, especially in Texas, where cities can no longer require water breaks.
- **High school athletes in August preseason**, where exertional heat stroke is one of the top three causes of sports deaths, and an athletic trainer could watch a whole team at once.
- **Anyone working outside on a bad day:** short sleep, a cold coming on or a long week all lower heat tolerance, and that's what Siesta measures.

Because it runs on a consumer band and a phone, with the light doing the talking, it can reach the workers who need it most: people who won't stop to read a screen, and who may not read English.

### What each user gets

| User | Their problem today | What Siesta gives them | Evidence |
|---|---|---|---|
| **New construction worker** (first week in the heat) | Can't feel their limit, and the break table treats them like a veteran | A wrist light that says when to rest, with no phone or reading needed, in English or Spanish | Alert fired about 5 min before the limit; taking the breaks kept the rider under 38.0 °C |
| **Crew lead** | Can't see who's struggling until someone collapses | Every worker's readiness and live strain on one screen, plus a **Send break** button | Readiness for about 15 real wearers; 8 of 15 had a "Not today" morning |
| **Athletic trainer** (August preseason) | One person watching a whole team | The same crew view for athletes | Exertional heat stroke is one of the top three causes of death in high school sports |
| **Employer** | Breaks cost time, and cities can no longer require them | Rest when it's needed, not on a fixed schedule | 10 min of rest vs. the table's 15 on our test ride, while staying under the limit |

---

![Challenges](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/10-challenges.gif)

- **No heat in December.** We made our own heat stress: two hoodies on a stationary bike raised skin temperature 3.6 °C and pushed the core estimate past the limit.
- **Pedaling looked like a heartbeat.** We rebuilt heart rate from the raw 50 Hz PPG and accelerometer data: band-pass filter (0.8–3.4 Hz), suppress motion frequencies, then a **Viterbi algorithm** tracks the most likely heart-rate path.
- **Continuous data only in workout mode.** Outside it, the band samples 42 seconds about every 5 minutes, so sessions use `recordActivity` plus `recordingHRSeries` back-fill.
- **Broken CSV exports.** The sleep files contained unquoted lists that broke standard parsers, so we wrote our own.
- **Demo-day networking.** The phone, laptop and cloud server find each other on any network by trying every address in parallel.

---

![Accomplishments](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/11-accomplishments.gif)

- **A complete product in three days:** a native iPhone app with a widget and Live Activity, a live crew dashboard and a deployed server, all working with a real band.
- **The band's light as the interface**, controlled live by the server and by a crew lead from a laptop.
- **Real science, ported twice.** ECTemp, PSI and the break rules run in Python on the server and in Swift on the phone, with tests holding both to the same numbers, including the minute-22 alert.
- **Our own experiment.** We designed it, ran it, rebuilt the raw signal and changed the product because of what it showed.
- **Everyone's data.** Readiness for every wearer, validated against Sensor Bio's recovery score (r = 0.58), and a crew view of about 20 live wearers. We were able to utilize data from the ~15 people with enough wearing time to be reliable.

### What we learned

- **Heart rate and core temperature recover at different speeds.** Heart rate dropped to the "cleared" line in about 2 minutes, but estimated core temperature only stopped rising. This is why Siesta has two kinds of breaks.
- **A prediction is more useful than a threshold.** A fixed "37.7 °C means rest" rule kept re-firing. Watching the slope gave one earlier, steadier warning.
- **Wearable data needs checking before you trust it.** Motion can pass for a heartbeat, so we learned to verify the raw signal before building on it.
- **The safest interface may have no screen at all.** For people doing physical work, a light and a buzz beat any notification.

---

## Limitations: what Siesta cannot do yet

We'd rather be clear about these than promise guaranteed safety:

1. **Core temperature is estimated, not measured.** The ECTemp model's published accuracy is about **±0.3 °C RMSE**. We haven't yet compared Siesta's estimates with ingestible core-temperature pills.
2. **Tested on one rider in a gym.** Our heat test used simulated heat (two hoodies on a stationary bike), not a real job site, a real Texas summer or a group of workers.
3. **A small, short dataset.** Readiness findings come from about 15 wearers and about 70 nights over two weeks. They show a pattern, not clinical proof.
4. **The optical heart-rate sensor can be fooled by motion.** Repetitive movement can look like a heartbeat (we saw this with pedaling). Continuous per-second data is only available in the band's workout mode.
5. **Heat index, not WBGT.** Siesta doesn't yet account for direct sun, wind or radiant heat, which WBGT measures.
6. **Alerts may not get through on silent or Do Not Disturb** until we add iOS Critical Alerts. The wrist light and buzz still work.
7. **Acclimatization isn't built into the limits yet.** Siesta uses one conservative 38.0 °C limit for everyone, instead of a stricter ramp-up during a worker's first two weeks.
8. **iPhone and Sensor Bio band only** for now. There's no Android app yet.
9. **Emergency texting depends on the phone having signal** (or the iMessage fallback being available).
10. **Not a medical device and not a replacement for emergency services.** Siesta is a prototype that supports a heat safety plan. It isn't a diagnosis or a guarantee.

---

![What's Next](https://raw.githubusercontent.com/vlww/Siesta/main/dashboard-v2/public/devpost/v2/12-whats-next.gif)

- **Validate on real crews.** Compare the core estimate against ingestible core-temperature pills, and test alert timing with workers instead of one rider in a gym.
- **Build acclimatization into the limits.** Be more conservative in the first two weeks, following OSHA's "Rule of 20%" (20% of a normal shift in the heat on day one, then build up), and learn each person's acclimatization curve.
- **WBGT alongside the heat index**, from on-site sensors or forecast models, since direct sun matters.
- **Critical Alerts** on iOS so Break now gets through on silent or Do Not Disturb.
- **Buddy alerts:** if a worker doesn't respond, a nearby crewmate's band buzzes.
- **Pilots** with a Texas construction crew and a high school athletic trainer during August preseason.
- **Employer reporting:** break compliance and heat exposure logs, and an Android app.

Cities can't require the break anymore. **Siesta lets the body ask for it.**

---

## How to try it (setup instructions)

**Quickest (no install):** open the crew dashboard at https://siesta-sensorbio.vercel.app.

**Run it locally without a band.** Replay mode plays back our recorded two-hoodie ride through the live pipeline, so you can watch the minute-22 alert happen:

```bash
git clone https://github.com/vlww/Siesta.git
cd Siesta

# Server
python3.14 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env          # set LIVE_SOURCE=replay, HEAT_SOURCE=july, DISPLAY_NAMES=off
.venv/bin/uvicorn backend.main:app --host 0.0.0.0 --port 8000

# Dashboard (new terminal)
cd dashboard-v2
npm install
npm run dev

# Replay the heat-stress ride through the live pipeline (new terminal, repo root)
.venv/bin/python -m backend.replay_client --ride S2
```

- Without a Sensor Bio API key, the server reads exported files from `data/`.
- Without Twilio credentials, emergency texts are simulated and labeled **"Not a real text."**

**iPhone app:** open `app/ios/Siesta.xcodeproj` in Xcode 26 and run the **Siesta** scheme. Pairing a band requires a real iPhone and a Sensor Bio band.

**Run the tests:**

```bash
.venv/bin/python -m pytest -q
scripts/check_copy.sh
# Swift: xcodebuild test (see README for the simulator destination)
```

---

## What we built

- All Siesta code: the readiness model, the core-temperature estimate, the strain index, the break rules, heart-rate extraction from raw PPG, and the CSV parser (`models/`); the FastAPI server, live WebSocket, Sensor Bio client, heat-index and emergency texting (`backend/`); the React crew dashboard (`dashboard-v2/`); the SwiftUI iPhone app, widget, Live Activity and XCTests (`app/ios/`); and the design-token generator and copy check (`scripts/`).
- The Swift port of the models and the tests that keep it matched to Python.
- The gym heat-stress experiment, its analysis and the readiness analysis across all wearers.

**Pre-existing / third-party components we used:**
- **Sensor Bio** Kairos band, SensorBioSDK 4.3.1 and REST API.
- **Published science:** the ECTemp core-temperature model (Buller et al., 2013), the Physiological Strain Index (Moran et al., 1998), and NIOSH / ACGIH heat limits.
- **Data services:** the National Weather Service hourly forecast and Twilio SMS.
- **Open-source libraries:** FastAPI, uvicorn, httpx, numpy, pandas, pytest, React 19, TypeScript, Vite, d3, SwiftUI / Metal / WidgetKit / ActivityKit (Apple).
- **Hosting:** Render (server, Docker) and Vercel (dashboard).

## Credits

- **Data:** about 15 Sensor Bio program wearers, who consented to share their data and appear by first name. National Weather Service forecasts. Our own recorded gym rides.
- **Libraries and tools:** listed above under *What we built vs. what we reused*.
- **Research sources:** see References below.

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
