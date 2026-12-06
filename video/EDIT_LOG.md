# Siesta Devpost video: edit log

Pipeline (scripts in `scripts/`, run from `video/`; working copies also live in `build/`, which is gitignored):
`proxies.sh` (proxies) → `audio.py` (voice) → `words.py` (Whisper) → `make_manifest.py`
(`manifest.json`) → `timeline.py` (`remotion/src/timeline.json` + `output/siesta_devpost.srt`) → Remotion (`remotion/`).
All timings come from the word timestamps and the manifest events; nothing in the Remotion code is hand-timed.

## Inventory and preprocessing
- All expected assets exist, including 2e (fall countdown). No `video/music/`, so no music.
- **HDR → SDR:** this ffmpeg build has no `zscale`/`tonemap`, so camera footage (iPhone HLG, BT.2020) is tone-mapped with a
  custom 65³ 3D LUT (`build/make_lut.py`: HLG inverse OETF, OOTF γ1.2, BT.2020→709, gain ×6, soft knee 0.8, gamma 2.4).
  Checked frames before/after; LED colors read correctly (green, yellow, red, blue, purple all distinct).
- Proxies are CFR 30 fps H.264. Phone recordings stay portrait (666×1440). Dashboard recordings are 1920×1088 and are
  placed top-aligned (the bottom 8 px fall off the canvas; nothing is scaled).
- **Bike photo** came out of HEIC→JPG rotated 90°; rotated to upright (no crop, no zoom).
- **Audio:** high-pass 80 Hz, `afftdn`, silences trimmed to 150 ms at the ends, internal pauses >0.7 s shortened to 0.4 s,
  two-pass loudnorm to −16 LUFS / −1.5 dBTP. All 11 clips measure −15.9 to −16.4 LUFS.
- **Whisper** (faster-whisper medium.en, word timestamps). Transcript spellings fixed in captions only:
  "Sociesta" → "So Siesta", "CenterBio"/"SensorBio"/"sensor bio" → "Sensor Bio".
- **"or fainting" (S8):** cut at the RMS minimum before "or" (19.155 s, −28.5 dB) to the gap after "fainting" (20.0 s,
  −38.7 dB), 10 ms crossfade, 0.845 s removed. Re-transcribed cleanly as "...a hard fall and you don't respond"
  (word confidence 0.89–0.99). **Not listened to by a human**: verified by waveform and re-transcription only.
  The uncut file is kept at `build/audio/8_uncut.wav` if it sounds wrong.
- **Privacy blur:** Apple Vision OCR (`build/tools/ocr.swift`) scanned every phone recording for 7+ digit strings.
  Phone numbers found only in 2b_2c (Me → emergency contact, 12.2–25.8 s) and 3_screenrec ("Who to text", 28–31 s);
  both are blurred (`build/blur.py`, Gaussian r=14 on padded OCR boxes). 2d_camera shows only the contact name
  "Victor CSB", no number. The video never uses the blurred stretch of 3_screenrec anyway.
- **1d last frame** has a macOS screenshot toolbar (appears at 9.6 s). The video holds the last clean frame (9.5 s) instead.

## Sync decisions
- Session 3: camera and phone started together (offset 0). Blue LED first visible at 17.0 s → lands on "blue".
  Jump-cut to 23.3 s (the "Paired" screen) on "connected".
- Session 4: camera time = phone time + 1.0 s (matched the Start tap / laptop "Steady" / Break-now / Cleared moments).
- S7 beats (section seconds; camera seconds in brackets):
  - Green [11.0] on "Green" 6.0. Waiting [13.3→73.7] at ×24 (2.5 s). Jumping jacks [113→146] at ×8.
  - Real time from [146.0]; the band's yellow is only seen when the arm comes back into frame at [147.0], so the first
    visible yellow frame lands on "my band is now yellow" (15.94). The exact switch to yellow happened off-camera.
  - Cut to [170.2]: the Send-break click [170.5] plays in real time, red [171.3] lands on "red" (18.1).
  - Continuous real time to blue [181.2] at 28.0 ("on break").
  - 2-frame dip + "Later" on "finally", purple [250.6] lands on "purple" (32.3).
- S6 uses Session 3's green close-up (34.0–38.9) and then Session 4's green [255.6]; the only Session 4 green close-up
  not already used in S7 is too short to fill the section on its own.
- S1 "Top 3" appears on "top" (the spoken number) rather than "athletes", so the number is on screen when it is said.
- S4 "~½" appears on "half" for the same reason.

## Review passes

### Pass 1 (draft 1, 07:01; sheets in `build/review1/`, every 1 s, every 0.5 s in S7 and around each overlay)
Checked against spec §6. Found and fixed:
1. **Camera colors blown out.** Skin rendered orange-red and the laptop screen saturated (the per-channel highlight knee
   at gain ×6 clipped red first). Rewrote the LUT so the knee acts on the max channel with one scale factor for all
   channels (hue-preserving), plus slight highlight desaturation, at gain ×3. Re-encoded the 3_camera/4_camera proxies.
   LEDs are still clearly green/yellow/red/blue/purple.
2. **Repeated anchor words picked the wrong occurrence:**
   - S3 "Siesta → ..." line appeared with line 1 ("built Siesta" matched first), so it now uses the 2nd "Siesta".
   - S5 core-temp chip and "No thermometer" ended on the first "it", so they showed for one frame. They now end on "predicts".
   - S11 wordmark cut on "with siesta" (12.5 s) instead of the final "Siesta." It now uses the 4th occurrence.
   - S11 tagline anchored on "a" in "is a short rest". It is now anchored on the 2nd "short".
3. **S7 phone panel covered the band** as the arm came into frame (camera 8.5–11). The panel now leaves at 3.3 s
   (after the Start tap and the ring filling) instead of on "Green".
4. **S4 "BLUE · Connected" tag touched the band.** Moved it above the camera frame, next to the band.
5. **S4 arrow pointed at the risk map**, not the days-in-heat gauge. Re-measured the gauge from the render (y = 35% of
   the panel at 2a 34 s), and the arrow now ends at the gauge.
6. **S9 1c showed the macOS screenshot toolbar** from clip 11.2 s. 1c is now aligned so its readiness view (7.8 s) lands
   on "readiness", and it holds the clean frame at 11.0 s (hold 1.46 s, under the 1.5 s limit).
7. **S11** now fades to black (it was fading to the background color).
Verified OK:
- Every S7 color lands on its word (green 6.0, yellow 15.94, red 18.1, blue 28.0, purple 32.3).
- The ×24/×8/×4 badges show only during speed-ups.
- No phone numbers are visible (the Me screen number is blurred; the friend's thread shows a name only).
- No zooms.
- The 1d hold uses the clean frame.
- Chips sit over the keyboard or empty areas, not over laptop metrics.

### Pass 2 (draft 2, 07:16; sheets in `build/review2/`)
- Confirmed every pass-1 timing fix on the frames:
  - S3: the second weather line lands on "Siesta uses".
  - S5: the chips stay up until "predicts".
  - S4: the arrow ends on the "7 days in the heat" gauge.
  - S9: the clean hold shows no toolbar.
  - S11: the wordmark lands on "Siesta.", and the tagline on "short break".
- **Found: S5/S6/S7 camera footage was still blown out.**
  - First cause: the proxy re-encode had never run (zsh does not word-split `$X`). It was re-run under bash.
  - Second cause, found by comparing an ffmpeg-decoded proxy frame with a Remotion still: the re-encoded
    proxies kept the source's **HLG/BT.2020 color tags** even though their pixels were already SDR BT.709. Chrome
    (used by Remotion) therefore tone-mapped them a second time, which over-saturated skin to orange-red.
  - Fix: retagged both camera proxies as BT.709 (container `colr` + H.264 VUI via `h264_metadata`, stream copy).
    A Remotion still now matches the ffmpeg decode: natural skin, light-blue wall, and the green LED clearly visible.
- Captions checked on stills from FullCaptioned:
  - The box sits bottom-centre and moves up above bottom chips.
  - Spelling fixes apply ("Sensor Bio", "So Siesta").

### Pass 3 (draft 3, after the retag; sheets in `build/review3/`)
- S4/S5/S6/S7 camera footage now shows natural skin, a light-blue wall and a readable laptop screen.
- LED colors are distinct and correct: green, yellow, red (with the laptop "Break now"), blue ("Resting"), purple ("Cleared").
- S7 checked every 0.5 s:
  - green lands on "Green", yellow on "my band is now yellow", red on "red" (after the real-time Send-break click),
    blue at "on break", purple on "purple".
  - ×24 and ×8 show only during the speed-ups.
  - The phone panels clear the band, the hands and the laptop metrics, except one accepted case: in the last beat
    the 58%-height panel covers the dashboard's left sidebar, but not the "Cleared" metric row.
- No further fixes needed. Finals rendered from this timeline.

## Final render (08:00)
- `output/siesta_devpost.mp4`: 1920×1080, 30 fps, H.264 High CRF 18, AAC 192 kbps, `+faststart` (moov at the front),
  237.4 s (3:57.4). Loudness −16.0 LUFS integrated, −4.4 dBTP true peak.
- `output/siesta_devpost_captioned.mp4`: the same, with captions burned in (Instrument Sans 36 px, bone text on a
  soft dark box, bottom centre, moved up whenever a bottom chip or tag is on screen).
- `output/siesta_band_clip.mp4`: section 7 alone with the voice (35.8 s).
- `output/siesta_band_clip_novoice.mp4`: the same picture, no audio track. It holds the final purple frame for about
  1.3 s. The freeze starts 10 frames before the end, so the hold shows the frame from just before the overlays'
  exit fades, with the "PURPLE · Cleared" tag and the phone's "Cleared" screen still on screen.
- `output/siesta_devpost.srt`: 133 cues from the Whisper words, with spelling fixed.

Section start times: 1 Hook 0:00.00 · 2 Finding 0:20.99 · 3 What Siesta is 0:32.86 · 4 Pairing + readiness 0:49.31 ·
5 Live session 1:25.12 · 6 Traffic light 1:42.60 · 7 The band 1:50.27 · 8 History + safety net 2:26.12 ·
9 Crew dashboard 2:47.43 · 10 Experiment 3:04.89 · 11 Close 3:34.69.

## Left for a human
- **Listen to the "or fainting" cut in S8** (about 2:44). It was checked only by waveform and re-transcription.
  If it sounds wrong, set `8.wav` back from `build/audio/8_uncut.wav` and re-run `timeline.py` plus the render.
- Watch S7 at full speed once. The yellow LED is first visible when the arm returns to frame; the moment it
  actually changed happened off-camera.
- The S6 opening uses the Session 3 green close-up, not Session 4 (see Sync decisions).
- No music (no `video/music/` folder).

## Pass 4 (Dec 6, midday; second machine, NOT yet rendered on real footage)
Written against placeholder footage because `clips/`, `audio/`, `build/` and `output/` were not on this machine.
Everything below is in `scripts/timeline.py` (edited directly; copy over `build/timeline.py`), `remotion/src/Video.tsx`
and the new `remotion/src/Icons.tsx`. `timeline.json` has not been regenerated.
- **Hook (S1):** the number stays on top; a row of animated icon boxes comes in on the words (people grid, worker, runner;
  football, basketball, baseball; Texas sun + thermometer; capitol + gavel, struck-out water drop, worker).
- **S3:** the weather text is now two icon boxes (Weather app / Siesta). Three band photos on "Workers"
  (`devpost/gallery/src`, linked as `remotion/public/band`). "Live Activity" and "Phone Widget" labels under the screenshots.
- **S4:** pairing holds 1 s longer. API pills have glyphs. NWS and day-one are icon boxes; the ½ stat sits under them.
- **S5:** formula card for ECTemp (same constants as `models/ectemp.py`) on "US". Position is provisional.
- **S7:** band icon top left, lit in the band's current color (also in the band clip). "Later" moved under it.
- **S11:** icon boxes (nap, clock, heart; catch it early, Sensor Bio + Siesta). No captions once the wordmark is up.
- **Band clip:** captions on in `Band` (not in `BandNoVoice`).
- **Music:** `scripts/music.py` synthesizes a calm pad + bells to `build/audio/music.wav` (−20 LUFS). `Main` plays it at
  0.2 under the voice and 0.48 in the gaps.
- **Thumbnail:** `brand/siesta_devpost_16x9.png` (3000×1688), a crop of the 3×2 file.

## Pass 4 finished on the real footage (Dec 6, afternoon)
The media came over from GitHub (LFS), so everything above was checked on real frames and rendered.
- **S2 (0:28):** the "cut" is in the recording itself: the cursor sweeps across five cells in about 0.4 s (clip time
  10.2–10.6), so the tooltip flickers Steven → Julian → Vasu → Avon → Toyeshh. As asked, 1b now plays as one whole take
  from 0 (crew grid, tab click, hovers) to 15.3 s at ×1.29 to span the section. The flicker is still there, just shorter.
  The macOS screenshot toolbar fades in at about 15.5 s, so the clip must stop at 15.3.
- **S5 (1:35):** the 4_camera laptop shot shows the wearer's chin and neck above the screen, so it is gone. The phone's live
  screen (4_screenrec) stays on the left for the whole section; formula card, "Core temp (est.)", "No thermometer" and
  the break graphic sit on the right.
- **S7 (2:21):** confirmed in the old render: the 2-frame dip on "finally" gave two near-black frames. Removed; hard cut
  with the "Later" label. "BLUE · On break" moved to (760, 770) so the raised caption does not cover it.
- **Voice:** `scripts/deecho.py` run on all 11 sections (spectral denoise + gentle downward expander + back to −16 LUFS).
  Lengths unchanged, so word timings are valid. Measured: speech level unchanged, quiet parts 4–10 dB lower. It is tail
  suppression, not true de-reverb, and has NOT been listened to. Originals: `build/audio/N_echo.wav` (untracked); to undo,
  copy them back over `N.wav` and re-render.
- **Captions:** the S2 chip now counts as a bottom overlay, so the caption moves above it.
- **Music:** `build/audio/music.wav` from `scripts/music.py` (untracked, regenerate with the script).
- **Checked on stills:** hook boxes, S2, S3 icon boxes / band photos / labels, S4 hold + icon boxes, S5, S7 band icon in
  every color, S11 boxes, wordmark without captions, and the `Band` composition with captions + icon.
- "RED · Break now" also moved to (760, 770), clear of the raised caption.

### Pass 4 final render (14:26)
- `output/siesta_devpost.mp4` and `_captioned.mp4`: 3:57.4, 1920×1080, 30 fps, H.264 CRF 18, AAC 192k, faststart, −16.1 LUFS.
- `output/siesta_band_clip.mp4` (35.8 s, captions + band icon) and `_novoice.mp4` (36.8 s, band icon, no captions).
- Rendered in one chunk per section (`--frames`, muted) and concatenated, with the audio rendered once as WAV and muxed.
  A single full-length render stalled on this machine (Chrome timeout near frame 6113 after 30 min at concurrency 8);
  chunks at `--concurrency=6 --timeout=120000` took about 13 min per cut.
- Not committed (regenerable or scratch): `build/audio/music.wav`, `build/audio/N_echo.wav`, `build/final/chunks/`.
