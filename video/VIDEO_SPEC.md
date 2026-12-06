# Siesta Devpost video: edit spec

Build the complete Devpost video for Siesta from the footage in `video/clips/` and the voiceover in `video/audio/`. The goal is the best hackathon demo video the judges see: clear, real, well paced and polished, with animated overlays that land exactly when the words are spoken.

Judging, for every decision: **Creativity 35 · SDK & biometric data 25 · Working demo 20 · Polish 20.** The video must make it obvious that the band, the SDK, the API data and the app are all real and working.

Work autonomously. Log decisions and problems in `video/EDIT_LOG.md`. Commit the project files, but never the media (add `video/clips/`, `video/audio/`, `video/build/` and `video/output/` to .gitignore).

---

## 0. Hard rules
1. **No zoom-ins, no Ken Burns, no punch-ins** on footage, photos or screenshots. Footage is shown at its natural framing. Motion comes from cuts, speed changes, slides, fades and animated overlays, never from scaling the footage.
2. **The voiceover drives the timeline.** Every section's length comes from its audio clip. Visual events (a color change, a tap, a stat) land on the word that describes them.
3. **Never slow footage down** and never fake an event. Speed-ups are fine and get a small "×N" badge in a corner. Cutting out dead time is fine.
4. **Privacy:** blur any phone number, email, access key, URL bar with keys, or other personal info in any frame. This matters most for the emergency contact screen and the friend's phone receiving the text. Wearers on the dashboard may appear by first name only (they consented).
5. **Fonts and colors:** use the brand: Baloo 2 ExtraBold for numbers and titles, Instrument Sans for labels, and the colors in CLAUDE.md (brand `#6d1530`, ground `#2a0806`, background `#110807`, bone `#f3e9df`, muted `#a8968c`, heat ramp `#f2b45a → #ef7a2a → #e0401c → #b0120c`, shade `#8db7b9`). Use the brand files in `brand/` as-is.
6. Overlay text is short: **no more than 6 words** per line, except source credits.

## 1. Tools
- **Remotion** (React video, in `video/remotion/`) for the timeline, overlays and the end animation. It lets us use the brand fonts and the same visual language as the app.
- **ffmpeg / ffprobe** for preprocessing.
- **Whisper** (`openai-whisper` or `faster-whisper`, run locally) for word-level timestamps of each voice clip, so overlays sync to words.
Install whatever is missing.

## 2. Step 1: inventory (do this before editing)
1. List every file in `video/clips/` and `video/audio/`. Run ffprobe on each (duration, resolution, rotation, fps, codec, HDR/color space).
2. For each video, extract a contact sheet (one frame every 2 s) and **look at it** to identify what the clip is. For each photo or screenshot, look at it.
3. Write `video/manifest.json`: every asset with its role (see the section map below), useful in/out points, and the timestamps of key events found by looking at the frames. Examples: "Start session tap at 0:04", "band turns green 0:06", "Send break click 3:41", "band red 3:42", "Taking a break tap 3:50", "band blue 3:51", "band purple 6:12". For band color changes, also sample the pixel color around the band LED over time to find the exact frames.
4. If a clip the spec expects is missing, note it in EDIT_LOG.md and use the fallback given in that section.

**Expected assets** (the file names will differ; identify them by content):
- **1a:** dashboard Crew grid, idle (Mac screen recording).
- **1b:** dashboard Readiness heat grid with hovers.
- **1c:** dashboard Crew → wearer detail.
- **1d:** `/presenter/compare` three-session comparison (may be shorter than needed).
- **2a:** phone Today screen walkthrough.
- **2b+2c:** one phone recording: History, then Me → emergency contact (needs trimming or speed-up).
- **2d:** phone recording of sending the emergency text, plus a camera video of a friend's phone receiving it.
- **2e:** fall "Are you OK?" countdown (may not exist).
- **2f:** two screenshots: the Lock Screen Live Activity and the Home Screen widget.
- **Session 3:** pairing, phone screen recording plus camera close-up of the band turning blue.
- **Session 4:** the live session. A camera video showing the presenter, the laptop dashboard with live metrics, and the band LED, plus a phone screen recording of the same session.
- **Session 5:** photos from each gym session, a photo of the exercise bike, and screenshots of the heart-rate graphs from the Sensor Bio app for each session.
- **Audio:** `1.m4a` … `11.m4a`, one per section below.

## 3. Step 2: preprocess
- Transcode every clip to a constant-30-fps H.264 proxy in `video/build/proxies/` (iPhone video is variable-frame-rate).
- **iPhone HDR footage:** tone-map to SDR Rec.709 (e.g. ffmpeg `zscale` + `tonemap=hable`), or the colors and LEDs will look washed out. Check a frame before and after.
- Fix rotation. Phone screen recordings are portrait; keep them portrait.
- **Audio:** light noise reduction (`afftdn`), a high-pass at about 80 Hz, normalized to −16 LUFS integrated with peaks under −1 dBTP, and the same loudness across all 11 clips. Trim leading and trailing silence to 150 ms. Shorten internal pauses longer than 0.7 s down to about 0.4 s. Never cut inside a word.
- Run Whisper on each processed clip and save word timestamps to `video/build/words/N.json`. Also produce `video/output/siesta_devpost.srt` captions for the whole video.

## 4. Visual language
- **Canvas:** 1920×1080, 30 fps, with the brand background `#110807` wherever footage doesn't fill the frame.
- **Phone screen recordings** appear as a **phone panel**: the recording at natural size (fit to about 90% of frame height), with rounded corners (radius matched to the iPhone screen) and a thin `#33201b` border and soft shadow. Never cropped, never zoomed.
  - **Phone-only scenes:** panel centered or left of center, with overlays in the free space beside it.
  - **Camera + phone scenes:** camera footage full-frame, with the phone panel (about 80% of frame height) sliding in from the right edge **only while something is happening on the phone**, then sliding out. It must never cover the band, the presenter's hands or the laptop metrics; check each placement against the frames.
- **Overlays:**
  - **Lower-third chips** (bottom-left, 64 px margins): Instrument Sans 34 px, bone text on a `#1b0e0b` rounded pill at 90% opacity, with a small colored dot. Used for tech callouts like "Sensor Bio SDK · Bluetooth".
  - **Stat cards:** a big Baloo number (120–160 px) with a short label under it (32 px, muted). Numbers count up over about 0.8 s.
  - **Source credit** under stats: 20 px, muted, e.g. "Source: NPR / Boston University, 2026".
  - **Motion:** enter with a short spring (slide up 24 px plus fade, about 300 ms), exit with a fade (about 200 ms). Each overlay appears on its **trigger word** from the Whisper timestamps and stays until the next idea starts.
  - No more than two overlays on screen at once, and they never cover the main action.
- **Band color tags:** when the band changes color, a pill appears next to the band (not on it) with a dot in the LED color and the label. Colors: green `#3fbf6a`, yellow `#f2c84b`, red `#e0401c`, blue `#4a8fe0`, purple `#9b6bd6`.
- **Speed badge:** during any sped-up footage, a small "×8"-style badge in the top-right corner (muted, 24 px).
- **Transitions:** mostly straight cuts. Use a 6-frame dip-to-background only between major sections. No flashy wipes.
- **Music:** none unless a file exists in `video/music/`. If one exists, keep it at −28 LUFS under the voice and duck further while words are spoken.

## 5. Section-by-section

Each section's length = its audio length, plus about 0.3 s lead-in and 0.5 s tail. Sections 7 and 10 may run longer than their audio when footage needs it; fill those gaps with the footage itself, never silence over a static frame for more than 1.5 s.

### Section 1 · Hook (`1.m4a`)
**Footage:** 1a (Crew grid), dimmed to about 35% brightness under the overlays.
**Overlays, on their words:**
- "9,000": stat card **"~9,000"** counting up, label "Americans die from heat every year (est.)", source "NPR / Boston University".
- "athletes" / "high school sports": stat card **"Top 3"** with the label "causes of death in high school sports".
- "Texas" / "House Bill 2127": a card with **"HB 2127"** and the line "Cities can't require water breaks", with a strike-through animating across "Required water breaks".

### Section 2 · The finding (`2.m4a`)
**Footage:** 1b (Readiness heat grid) at full brightness.
- "15 people": chip "15 wearers · 14 nights · Sensor Bio data".
- "more than half": a big stat card **"8 of 15"** with the label "had a dangerous morning".
- "nothing would have told them": dim everything except the stat for the last beat.

### Section 3 · What Siesta is (`3.m4a`)
**Footage:** the first seconds of 2a (phone Today) as a phone panel, then a cut to 1a at "dashboard".
- "weather app": a two-line card: "Weather app → how hot it is", then on "Siesta" a second line, "Siesta → how much heat **you** can take", in heat orange.
- "mobile app": the phone panel, with the two 2f screenshots (Live Activity and widget) sliding in beside it as smaller panels. No zoom.
- "dashboard": cut to 1a with the chip "Crew dashboard".

### Section 4 · Pairing and readiness (`4.m4a`)
**Footage, part A (pairing):** Session 3 as a split screen, with the phone recording as a panel on the left and the camera close-up of the band on the right, synced with the clap or the blue LED moment. The band turning blue lands on "light up blue". Chip on "Sensor Bio SDK": "Sensor Bio SDK · Bluetooth".
**Part B (readiness):** 2a as a phone panel, scrolled through at the speed of the narration (speed it up or cut so each part of the screen is visible when it's mentioned).
- Chips as each signal is named: "Sleep", "Resting HR", "HRV", "Breathing rate". Stack them beside the phone, with a heading chip "Sensor Bio API" on "Sensor Bio API".
- "National Weather Service": chip "NWS hourly heat index".
- "first day": stat card **"~½"** with the label "of workplace heat deaths happen on day 1", source "OSHA".
- "how long you've been working in the heat": point a thin animated line or arrow at the days-in-heat element on the phone screen, if it's visible.

### Section 5 · Live session (`5.m4a`)
**Footage:** Session 4. Start on the phone recording of the Start-session tap and the live screen filling in, as a phone panel. Then the camera shot of the laptop metrics updating.
- "every second": chip "Live · 1 reading per second".
- "core body temperature": chip "Core temp (est.) · US Army heat-strain model".
- "no thermometer needed": a small tag "No thermometer".
- "five minutes before": a mini timeline graphic: a rising line, a dashed "Limit" line, and a "Break" marker 5 minutes before the crossing.

### Section 6 · Traffic light intro (`6.m4a`)
**Footage:** camera close on the band in green from Session 4, at its natural framing.
- "traffic light": a small vertical stack of five dots (green, yellow, red, blue, purple) animating in beside the band. It sets up section 7.

### Section 7 · The band (`7.m4a`): the most important part
**Footage:** Session 4, cut to follow the voice exactly. The camera footage is full-frame throughout (presenter, laptop metrics and band LED in view). The phone panel slides in only for the phone moments.

Beat by beat, with the anchor word for each event:
1. **"Siesta uses the Sensor Bio SDK"**: the start of the session. The phone panel shows the Start-session tap. Chip: "Sensor Bio SDK · LED + haptics".
2. **"Green"**: the band turns green on camera; tag "GREEN · On track". The phone panel slides out.
3. **Waiting for data:** the first minute of waiting is sped up heavily (×10 or more, with a badge) so it takes 2–3 s.
4. **"Yellow"**: the jumping jacks, sped up (×6–8, with a badge) but long enough to cover the line "as you can see, after doing a bunch of jumping jacks". The heart-rate line rising on the laptop should be visible. Return to real time just before the band turns yellow, so the change to yellow lands on "my band is now yellow". Tag "YELLOW · Strain rising".
5. **"Red"**: the Send-break click on the laptop in real time, then the band yellow → red with the buzz. The phone panel slides in showing the normal screen switching to the Break-now alert. Tag "RED · Break now". On "crew lead can also send it from the dashboard", chip "Sent from the crew dashboard".
6. **"on break"**: the tap on "Taking a break" (phone panel) and the band turning blue. Tag "BLUE · On break". The phone panel stays while it shows the break screen, then slides out.
7. **"purple"**: a hard cut to the end of the break (with a 2-frame dip so it reads as a time jump, and a small "Later" tag in the corner for 1 s). The band goes blue → purple, and the phone panel shows "Cleared". Tag "PURPLE · Cleared".

If the narration between two events is shorter than the footage, trim or speed up the in-between footage. If it's longer, let real-time footage of the band or metrics run; never freeze for more than 1.5 s.

**Also export section 7 on its own** (it plays during the live pitch):
- `video/output/siesta_band_clip.mp4` with the voice.
- `video/output/siesta_band_clip_novoice.mp4`: same picture and overlays, no audio, with a 1-second hold on the final purple frame.

### Section 8 · History and safety net (`8.m4a`)
**Footage:**
- "review every past session": 2b+2c phone recording, History part (sped up or trimmed to fit).
- "emergency contact": the same recording, Me → emergency contact. **Blur the phone number.**
- "instantly message": 2d phone recording of sending, then a side-by-side: the sender's phone panel on the left and the camera video of the friend's phone receiving the text on the right. The message arrives on screen at or just after "text them". Blur the numbers. Chip on "Twilio": "Twilio · SMS".
- "hard fall": if 2e exists, show the countdown. If not, a three-step animated card: "Hard fall detected → Are you OK? (30 s) → Contact texted".
- The audio says "or fainting", but the app only detects hard falls. Using the Whisper timestamps, **try to cut "or fainting"** cleanly (cut at the gaps between words, with a 10 ms crossfade). Listen to the result. If it sounds natural, keep the cut. If not, leave the original audio and note it in EDIT_LOG.md.

### Section 9 · Crew dashboard (`9.m4a`)
**Footage:** 1c (Crew grid → wearer detail), with a short cut back to the Session 4 camera shot of the Send-break click if it fits on "send".
- "heart rate today from the Sensor Bio API": chip "Sensor Bio API · every wearer".
- "live wearer streams from the SDK": chip "Sensor Bio SDK · live, every second", with a soft pulse ring around the live card's position (only if it can be placed accurately from the frames).
- "readiness history": chip "Readiness history".

### Section 10 · The experiment (`10.m4a`)
**Footage, in order:**
1. "went to the gym": the bike photo, full-height and centered on the brand background (no zoom; fade in).
2. "T-shirt", "two hoodies": the session photos, each sliding in on its word, side by side. Labels under each: "T-shirt", "2 hoodies", "2 hoodies + breaks".
3. Briefly (about 2 s), the three Sensor Bio heart-rate graph screenshots side by side under the label "Sensor Bio app · heart rate". It shows the raw data is real.
4. "With no breaks": cut to 1d, the compare page. Play the whole clip, then **hold its last frame** until the section's audio ends.
- Overlays on 1d (placed only over empty areas of the page, after checking the frames):
  - "crossed two heat-safety thresholds": tag "Over limit".
  - "minute 22": a pulse on the "Siesta alert" pin, if it's on screen, plus chip "Alert: 5 min early".
  - "stayed under": tag "Under limit" on the third column.

### Section 11 · Close and wordmark (`11.m4a`)
- During the first part of the audio, show a slow, calm view: 1a or 1b at 40% brightness.
- On "Siesta: a short break, at the right time", cut to the **animated wordmark** (built in Remotion from `brand/siesta_wordmark_white.svg` and `brand/siesta_flame_white.svg`, on `#6d1530` with a soft vignette to `#2a0806`):
  - **Heat shimmer:** a gentle wavy distortion (SVG `feTurbulence` + `feDisplacementMap`, low amplitude, slowly animated) on the letters, like air shimmering over hot pavement. It should read as heat, not as a glitch.
  - **A low sun glow:** a soft warm radial glow behind the wordmark that rises slightly and pulses slowly.
  - **The flame on the i:** a subtle flicker (scale up to ±4% and a slight skew, randomized), plus 6–10 tiny sparks rising from it, fading out.
  - **The tagline** "A short break, at the right time." fades in under the wordmark in Instrument Sans.
  - Hold 4–5 s after the voice ends, then fade to black.
- The wordmark shapes must stay exactly as designed; only animate on top.

## 6. Step 3: build and review
1. Build the timeline in Remotion from `manifest.json` and the word timestamps. All timings are computed from data, not hand-typed.
2. Render a **draft** at 960×540 to `video/build/draft.mp4`.
3. **Review it like an editor:**
   - Extract a frame every 0.5 s around every overlay and event, plus a contact sheet of the whole video, and look at them all.
   - Check: overlays land on their words; nothing covers the band, the hands, the phone action or the laptop metrics; no phone numbers or keys are visible; no zooms; text is readable at 1080p; colors match the brand; the band's LED colors look right after tone-mapping; no black gaps; audio is level and in sync.
   - Section 7 especially: each color change lands on its word, and the badges show only during speed-ups.
4. Fix everything, re-render the draft, and review again. Do **at least two** full review passes. Log each pass's findings and fixes in EDIT_LOG.md.
5. Render the **final**: `video/output/siesta_devpost.mp4`, 1920×1080, 30 fps, H.264 High, CRF 18, AAC 192 kbps, with `+faststart`. Also produce `siesta_devpost_captioned.mp4` with the captions burned in at the bottom center (Instrument Sans 36 px, bone text, soft background box, never covering overlays: if an overlay is at the bottom, move the captions up).
6. Report the final duration, the output files, every section's start time, and anything you couldn't do or had to fall back on.
