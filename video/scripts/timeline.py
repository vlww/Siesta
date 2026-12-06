# Builds video/remotion/src/timeline.json and video/output/siesta_devpost.srt.
# Every time is computed from the Whisper word timestamps (build/words/N.json) and the clip events in manifest.json.
# Section time t=0 is the section start; the voice starts at LEAD.
import json, pathlib, re

V = pathlib.Path(__file__).resolve().parents[1]
M = json.load(open(V / "manifest.json"))
EV = lambda c: M["clips"][c]["events"]
CD = lambda c: M["clips"][c]["duration"]
LEAD, TAIL, FPS = 0.3, 0.5, 30

GREEN, YELLOW, RED, BLUE, PURPLE = "#3fbf6a", "#f2c84b", "#e0401c", "#4a8fe0", "#9b6bd6"
SHADE, AMBER, ORANGE, EMBER = "#8db7b9", "#f2b45a", "#ef7a2a", "#e0401c"

WORDS = {i: json.load(open(V / f"build/words/{i}.json"))["words"] for i in range(1, 12)}
ADUR = {i: M["audio"][str(i)]["duration"] for i in range(1, 12)}

def norm(s): return re.sub(r"[^a-z0-9]", "", s.lower())

def w(sec, word, n=1, end=False):
    """Section time of the n-th occurrence of `word` in section `sec`'s voice."""
    k = 0
    for x in WORDS[sec]:
        if norm(x["w"]) == norm(word):
            k += 1
            if k == n: return round(LEAD + (x["e"] if end else x["s"]), 3)
    raise KeyError(f"{sec}: {word} #{n}")

PH_H = 972                      # phone panel height, 90% of 1080
def phone_w(h): return round(h * 666 / 1440)

def row(n, bw, gap=40):
    """Left edges of n boxes of width bw, centred on the canvas."""
    x0 = (1920 - n * bw - (n - 1) * gap) / 2
    return [round(x0 + i * (bw + gap)) for i in range(n)]
def box(icon, at, end, x, y, bw, bh, **kw): return dict(t="iconbox", icon=icon, at=at, end=end, x=x, y=y, w=bw, h=bh, **kw)

sections = []
def section(n, length, els, dip=True):
    sections.append(dict(n=n, len=round(length, 3), audio=f"audio/{n}.wav", els=els, dip=dip))
def base_len(n): return ADUR[n] + LEAD + TAIL

# ---------------- 1 · Hook ----------------
L1 = base_len(1)
h_top, h_tx, h_hb = w(1, "top"), w(1, "Texas"), w(1, "House")
HY, HH, HW = 480, 400, 440                      # hook boxes: one row under the headline number
x3 = row(3, HW)
x2 = row(2, 560)
section(1, L1, [
    dict(t="video", src="1a", at=0, end=L1, frm=0, box=[0, 0, 1920, 1088]),
    dict(t="dim", at=0, end=L1, op=0.72),
    # 9,000 a year; construction workers; athletes
    dict(t="stat", at=w(1, "9"), end=h_top, pre="~", num=9000, label="Americans die from heat every year (est.)",
         source="Source: NPR / Boston University", x=960, y=250),
    box("people", w(1, "9") + 0.25, h_top, x3[0], HY, HW, HH, label="Every year, in the US"),
    box("worker", w(1, "Construction"), h_top, x3[1], HY, HW, HH, label="Construction workers"),
    box("runner", w(1, "athletes"), h_top, x3[2], HY, HW, HH, label="Athletes"),
    # top 3 in high school sports
    dict(t="stat", at=h_top, end=h_tx, pre="Top ", num=3, label="causes of death in high school sports", x=960, y=250),
    box("football", h_top + 0.1, h_tx, x3[0], HY, HW, HH),
    box("basketball", h_top + 0.3, h_tx, x3[1], HY, HW, HH),
    box("baseball", h_top + 0.5, h_tx, x3[2], HY, HW, HH),
    # Texas heat
    box("heat", h_tx, h_hb, x2[0], 290, 560, 500, head="Texas", label="Extremely hot"),
    box("worker", w(1, "extremely"), h_hb, x2[1], 290, 560, 500, label="Working outside"),
    # HB 2127
    dict(t="hb", at=h_hb, end=L1, strike=w(1, "can't"), x=960, y=250),
    box("capitol", h_hb + 0.2, L1, x3[0], HY, HW, HH, label="State law"),
    box("nowater", w(1, "cities"), L1, x3[1], HY, HW, HH, strike=w(1, "can't"), label="No required water breaks", labelSize=28),
    box("worker", w(1, "construction", 2), L1, x3[2], HY, HW, HH, label="Construction workers"),
])

# ---------------- 2 · The finding ----------------
L2 = base_len(2)
frm2, clean2 = 0.0, 15.3                                       # the macOS screenshot toolbar fades in at about 15.5 s
rate2 = round((clean2 - frm2) / L2, 3)                          # the whole take (crew grid, tab click, hovers), sped up to span the section
section(2, L2, [
    dict(t="video", src="1b", at=0, end=L2, frm=frm2, rate=rate2, box=[0, 0, 1920, 1088]),
    dict(t="chip", at=w(2, "15"), end=w(2, "nothing"), text="15 wearers · 14 nights · Sensor Bio data", dot=SHADE, bottom=True),
    dict(t="dim", at=w(2, "nothing"), end=L2, op=0.7, fade=0.4),
    dict(t="stat", at=w(2, "more"), end=L2, pre="", num=8, suf=" of 15", label="had a dangerous morning", x=1540, y=290, backing=True),
])

# ---------------- 3 · What Siesta is ----------------
L3 = base_len(3)
cut3 = w(3, "dashboard")
px3 = 300
wk3, mob3 = w(3, "Workers"), w(3, "mobile")
section(3, L3, [
    dict(t="phone", src="2a", at=0, end=cut3, frm=0, x=px3, y=54, h=PH_H),
    # weather app vs Siesta, as two icon boxes
    box("heat", w(3, "weather"), wk3, 860, 230, 470, 520, head="Weather app", label="How hot it is"),
    box("you", w(3, "Siesta", 2), wk3, 1370, 230, 470, 520, head="Siesta", headColor=ORANGE, accent=ORANGE, label="How much heat you can take", labelSize=29),
    # the band itself, from our own photos (devpost/gallery/src, linked as public/band)
    dict(t="card", src="band/led-green.jpg", at=wk3, end=mob3, box=[850, 300, 330, 330], tilt=-3),
    dict(t="card", src="band/led-red.jpg", at=wk3 + 0.12, end=mob3, box=[1200, 270, 330, 330], label="Sensor Bio band"),
    dict(t="card", src="band/led-blue.jpg", at=wk3 + 0.24, end=mob3, box=[1550, 300, 330, 330], tilt=3),
    dict(t="phone", src="photos/2f_lockscreenliveactivity.jpg", img=True, at=mob3, end=cut3, x=880, y=120, h=740, slide="up"),
    dict(t="phone", src="photos/2f_homescreenwidget.jpg", img=True, at=mob3 + 0.25, end=cut3, x=1290, y=120, h=740, slide="up"),
    dict(t="label", text="Live Activity", at=mob3 + 0.1, end=cut3, x=880, y=876, w=phone_w(740)),
    dict(t="label", text="Phone Widget", at=mob3 + 0.35, end=cut3, x=1290, y=876, w=phone_w(740)),
    dict(t="video", src="1a", at=cut3, end=L3, frm=10, box=[0, 0, 1920, 1088]),
    dict(t="chip", at=cut3, end=L3, text="Crew dashboard", dot=SHADE),
])

# ---------------- 4 · Pairing and readiness ----------------
L4 = base_len(4)
blue_at = w(4, "blue")
off3 = EV("3_camera")["band_blue_blinking"] - blue_at       # clip time at section 0 (phone and camera share a clock)
jump = w(4, "connected")
paired = 23.3
partB = w(4, "Every") + 1.0                                    # the pairing shot holds 1 s into "Every morning" so the cut is not abrupt
cam_box = [600, 190, 1240, 698]                              # 1920x1080 camera fit into the right half (scaled down, not cropped)
def cam_pt(x, y): return round(cam_box[0] + x * cam_box[2] / 1920), round(cam_box[1] + y * cam_box[3] / 1080)
lx, ly = cam_pt(*[1300, 450])
pB_x = 330
# 2a mapping: top at "Every"; fast scroll to the Why tiles at "Using"; real time from the hold so the scroll to the gauge plays under "Then ... NWS"
ev2a = EV("2a")
s_using = w(4, "Using")
fast_rate = 4
fast_end = s_using + (16.0 - 6.5) / fast_rate
gauge_frac = ev2a["days_in_heat_gauge_frac_xy_at_34s"]
gx, gy = round(pB_x + gauge_frac[0] * phone_w(PH_H)), round(54 + gauge_frac[1] * PH_H)
section(4, L4, [
    # part A: split screen
    dict(t="phone", src="3_screenrec", at=0, end=jump, frm=off3, x=110, y=54, h=PH_H, slide=None),
    dict(t="phone", src="3_screenrec", at=jump, end=partB, frm=paired, x=110, y=54, h=PH_H, slide=None),
    dict(t="video", src="3_camera", at=0, end=jump, frm=off3, box=cam_box, radius=18),
    dict(t="video", src="3_camera", at=jump, end=partB, frm=paired, box=cam_box, radius=18),
    dict(t="chip", at=w(4, "SensorBio"), end=partB, text="Sensor Bio SDK · Bluetooth", dot=BLUE, x=cam_box[0], bottom=True),
    dict(t="tag", at=blue_at, end=partB, color=BLUE, label="BLUE · Connected", x=lx - 60, y=cam_box[1] - 80),
    # part B: readiness walkthrough
    dict(t="phone", src="2a", at=partB, end=s_using, frm=0, x=pB_x, y=54, h=PH_H, slide=None),
    dict(t="phone", src="2a", at=s_using, end=fast_end, frm=6.5, rate=fast_rate, x=pB_x, y=54, h=PH_H, slide=None),
    dict(t="badge", at=s_using, end=fast_end, text=f"×{fast_rate}"),
    dict(t="phone", src="2a", at=fast_end, end=L4, frm=16.0, x=pB_x, y=54, h=PH_H, slide=None),
    dict(t="stack", at=w(4, "SensorBio", 2), end=w(4, "Then"), x=900, y=250, head="Sensor Bio API", dot=SHADE, glyphs=["sleep", "heart", "wave", "breath"],
         items=[["Sleep", w(4, "sleep")], ["Resting HR", w(4, "resting")], ["HRV", w(4, "heart", 2)], ["Breathing rate", w(4, "breathing")]]),
    box("bars", w(4, "Then") + 0.25, w(4, "Siesta", 2), 880, 110, 450, 400, head="Today's heat", label="NWS hourly heat index"),
    box("dayone", w(4, "half"), w(4, "Siesta", 2), 1370, 110, 450, 400, head="Day one", headColor=EMBER, label="First day on the job"),
    dict(t="stat", at=w(4, "half") + 0.15, end=w(4, "Siesta", 2), pre="~", frac="½", label="of workplace heat deaths happen on day 1",
         source="Source: OSHA", x=1350, y=730),
    dict(t="arrow", at=w(4, "long"), end=L4, tx=gx + 70, ty=gy, label="Days in the heat", x=1100, y=gy),
])

# ---------------- 5 · Live session ----------------
L5 = base_len(5)
ev4 = EV("4_screenrec")
p5 = ev4["start_tap"] - 2.5
cut5 = w(5, "From")
# No camera shot here (the 4_camera angle shows the wearer's face). The phone's live screen stays up on the left for the
# whole section and the right side carries the formula and the break graphic.
P5X, R5X = 110, 660
section(5, L5, [
    dict(t="phone", src="4_screenrec", at=0, end=L5, frm=p5, x=P5X, y=54, h=PH_H, slide=None),
    dict(t="chip", at=w(5, "every"), end=cut5 + 1.2, text="Live · 1 reading per second", dot=RED, x=R5X, y=500),
    dict(t="formula", at=w(5, "US"), end=w(5, "predicts"), x=R5X, y=120),
    dict(t="chip", at=w(5, "core"), end=w(5, "predicts"), text="Core temp (est.)", dot=AMBER, x=R5X, y=560),
    dict(t="tag", at=w(5, "no"), end=w(5, "predicts"), color=SHADE, label="No thermometer", x=R5X, y=660),
    dict(t="timeline", at=w(5, "predicts"), brk=w(5, "five"), end=L5, x=R5X + 200, y=300),
])

# ---------------- 6 · Traffic light intro ----------------
L6 = base_len(6)
c3g = 34.0
a6 = EV("3_camera")["green"].split("-")[0]
split6 = CD("3_camera") - c3g
section(6, L6, [
    dict(t="video", src="3_camera", at=0, end=split6, frm=c3g, box=[0, 0, 1920, 1080]),
    dict(t="video", src="4_camera", at=split6, end=L6, frm=EV("4_camera")["band_green_again"], box=[0, 0, 1920, 1080]),
    dict(t="dots", at=w(6, "traffic"), end=L6, x=1830, y=300),
])

# ---------------- 7 · The band ----------------
ev = EV("4_camera")
PH_OFF = 1.0                                  # phone time = camera time - 1.0
segA_from = ev["band_green"] - w(7, "Green")  # green lands on "Green"
segA_end = w(7, "Green") + 2.3
yel = w(7, "yellow", 2)                        # "my band is now yellow"
segD_cam = ev["band_yellow_first_visible"] - 1.0
segD_at = yel - 1.0                            # real time from 1 s before the first visible yellow
segC_from, segC_to, segC_rate = 113.0, 146.0, 8
segC_at = segD_at - (segC_to - segC_from) / segC_rate
segB_from, segB_rate = segA_from + segA_end, 24
segB_src_end = segB_from + (segC_at - segA_end) * segB_rate
red_land = w(7, "red") + 0.2
segE_from = ev["send_break_click"] - 0.3        # the Send-break click plays in real time, then red
segD_to = red_land - (ev["band_red"] - segE_from)
fin = w(7, "finally")
purple_at = w(7, "purple")
segF_from = ev["band_purple"] - (purple_at - fin)
L7 = base_len(7)
blue_land = segD_to + (ev["band_blue_on_break"] - segE_from)
pan_in = segD_to + 0.2
section(7, L7, [
    dict(t="video", src="4_camera", at=0, end=segA_end, frm=segA_from, box=[0, 0, 1920, 1080]),
    dict(t="video", src="4_camera", at=segA_end, end=segC_at, frm=segB_from, rate=segB_rate, box=[0, 0, 1920, 1080]),
    dict(t="badge", at=segA_end, end=segC_at, text=f"×{segB_rate}"),
    dict(t="video", src="4_camera", at=segC_at, end=segD_at, frm=segC_from, rate=segC_rate, box=[0, 0, 1920, 1080]),
    dict(t="badge", at=segC_at, end=segD_at, text=f"×{segC_rate}"),
    dict(t="video", src="4_camera", at=segD_at, end=segD_to, frm=segD_cam, box=[0, 0, 1920, 1080]),
    dict(t="video", src="4_camera", at=segD_to, end=fin, frm=segE_from, box=[0, 0, 1920, 1080]),
    dict(t="video", src="4_camera", at=fin, end=L7, frm=segF_from, box=[0, 0, 1920, 1080]),
    dict(t="later", at=fin, end=fin + 1.0, x=48, y=292),
    # phone moments
    dict(t="phone", src="4_screenrec", at=0, end=3.3, frm=segA_from - PH_OFF, x=1856 - phone_w(864), y=108, h=864, slide="right"),
    dict(t="phone", src="4_screenrec", at=pan_in, end=fin - 0.4, frm=segE_from - PH_OFF + (pan_in - segD_to), x=1856 - phone_w(864), y=108, h=864, slide="right"),
    dict(t="phone", src="4_screenrec", at=fin + 0.1, end=L7, frm=segF_from - PH_OFF + 0.1, x=48, y=420, h=626, slide="left"),
    # the band as an icon, top left, lit in the real band's current color (also in the stand-alone band clip)
    dict(t="bandicon", at=0, end=L7, x=48, y=40, states=[[0, None, "Band"], [w(7, "Green"), GREEN, "Green"], [yel, YELLOW, "Yellow"], [red_land, RED, "Red"],
                                                          [blue_land, BLUE, "Blue"], [purple_at, PURPLE, "Purple"]]),
    # callouts
    dict(t="chip", at=w(7, "uses"), end=segA_end, text="Sensor Bio SDK · LED + haptics", dot=SHADE, bottom=True),
    dict(t="tag", at=w(7, "Green"), end=segA_end, color=GREEN, label="GREEN · On track", x=1450, y=560),
    dict(t="tag", at=yel, end=segD_to, color=YELLOW, label="YELLOW · Strain rising", x=1420, y=830),
    dict(t="tag", at=red_land, end=blue_land, color=RED, label="RED · Break now", x=760, y=770),
    dict(t="chip", at=w(7, "crew"), end=fin, text="Sent from the crew dashboard", dot=RED, bottom=True),
    dict(t="tag", at=blue_land, end=fin, color=BLUE, label="BLUE · On break", x=760, y=770),
    dict(t="tag", at=purple_at, end=L7, color=PURPLE, label="PURPLE · Cleared", x=1380, y=930),
])
S7 = dict(segA_from=segA_from, segB=(segB_from, segB_src_end), segC=(segC_at, segC_from, segC_to), segD=(segD_at, segD_cam),
          segE_from=segE_from, segF_from=segF_from, red_land=red_land, blue_land=blue_land, purple=purple_at, green=w(7, "Green"), yellow=yel)

# ---------------- 8 · History and safety net ----------------
L8 = base_len(8)
em = w(8, "emergency")
inst = w(8, "instantly")
tap_land = w(8, "message") + 0.35
sr_from = EV("2d_screenrec")["tap_text_emergency_contact"] - (tap_land - inst)
sr_end = inst + (CD("2d_screenrec") - sr_from) - 0.05
sbs = w(8, "uses")                                  # "Siesta uses the Twilio API": side by side
arrive_land = w(8, "text") + 0.15
cam8_from = EV("2d_camera")["message_arrives"] - (arrive_land - sbs)
fall = w(8, "This")
section(8, L8, [
    dict(t="phone", src="2b_2c", at=0, end=em, frm=1.2, x=560, y=54, h=PH_H, slide=None),
    dict(t="phone", src="2b_2c", at=em, end=inst, frm=10.5, x=560, y=54, h=PH_H, slide=None),
    dict(t="chip", at=w(8, "review"), end=em, text="Every session, saved", dot=SHADE, x=1110, y=500),
    dict(t="chip", at=em, end=inst, text="Emergency contact", dot=RED, x=1110, y=500),
    dict(t="phone", src="2d_screenrec", at=inst, end=sbs, frm=sr_from, x=560, y=54, h=PH_H, slide=None),
    dict(t="phone", src="2d_screenrec", at=sbs, end=sr_end, frm=sr_from + (sbs - inst), x=110, y=54, h=PH_H, slide=None),
    dict(t="video", src="2d_camera", at=sbs, end=sr_end, frm=cam8_from, box=[640, 160, 1200, 800], radius=18, srcw=1620),
    dict(t="video", src="2d_camera", at=sr_end, end=fall, frm=cam8_from + (sr_end - sbs), box=[150, 0, 1620, 1080], srcw=1620),
    dict(t="chip", at=w(8, "Twilio"), end=fall, text="Twilio · SMS", dot=SHADE, bottom=True),
    dict(t="phone", src="2e", at=fall, end=L8, frm=1.0, x=560, y=54, h=PH_H, slide=None),
    dict(t="fall", at=w(8, "hard"), end=L8, x=1110, y=380),
])

# ---------------- 9 · Crew dashboard ----------------
L9 = base_len(9)
c_at = w(9, "while") + 1.6
hist = w(9, "readiness")
c_from = 7.8 - (hist - c_at)                  # readiness history on "readiness"
c_end = c_at + (EV("1c")["last_clean_frame"] - c_from)
section(9, L9, [
    dict(t="video", src="1a", at=0, end=c_at, frm=20, box=[0, 0, 1920, 1088]),
    dict(t="video", src="1c", at=c_at, end=L9, frm=c_from, box=[0, 0, 1920, 1088], freeze_after=c_end),
    dict(t="chip", at=w(9, "heart"), end=w(9, "live"), text="Sensor Bio API · every wearer", dot=SHADE, bottom=True),
    dict(t="chip", at=w(9, "live"), end=c_at, text="Sensor Bio SDK · live, every second", dot=RED, bottom=True),
    dict(t="pulse", at=w(9, "live"), end=c_at, box=EV("1a")["victor_live_card_box_px"]),
    dict(t="chip", at=hist, end=L9, text="Readiness history", dot=SHADE, bottom=True),
])

# ---------------- 10 · The experiment ----------------
L10 = base_len(10)
bike = w(10, "went")
ph1, ph2, ph3 = w(10, "t"), w(10, "two"), w(10, "simulate")
graphs = w(10, "hot")
d_at = w(10, "crossed")
d_clean = EV("1d")["last_clean_frame"]
section(10, L10, [
    dict(t="question", at=0, end=bike, text="Does a break actually help?"),
    dict(t="img", src="photos/5_bike.jpg", at=bike, end=ph1, box=[555, 0, 810, 1080], fade=0.4),
    dict(t="photos", at=ph1, end=graphs, items=[["photos/5_tshirt_pic.jpg", "T-shirt", ph1], ["photos/5_hoodienobreaks_pic.jpg", "2 hoodies", ph2],
                                                  ["photos/5_hoodiebreaks_pic.jpg", "2 hoodies + breaks", ph3]]),
    dict(t="graphs", at=graphs, end=d_at, items=["photos/5_tshirt_graph.jpg", "photos/5_hoodienobreaks_graph.jpg", "photos/5_hoodiebreaks_graph.jpg"],
         label="Sensor Bio app · heart rate"),
    dict(t="video", src="1d", at=d_at, end=L10, frm=0, box=[0, 0, 1920, 1088], freeze_after=d_at + d_clean),
    dict(t="tag", at=d_at + 0.3, end=w(10, "With", 2), color=RED, label="Over limit", x=770, y=1012),
    dict(t="pulse", at=w(10, "22"), end=w(10, "With", 2), dot=EV("1d")["alert_pin_dot_px"]),
    dict(t="chip", at=w(10, "22"), end=w(10, "With", 2), text="Alert: 5 min early", dot=SHADE, x=64, y=1012),
    dict(t="tag", at=w(10, "stayed"), end=L10, color=SHADE, label="Under limit", x=1380, y=1012),
])

# ---------------- 11 · Close ----------------
v_end = LEAD + ADUR[11]
wm = w(11, "Siesta", 4)
L11 = v_end + 4.5 + 0.6
hs11 = w(11, "Heatstroke")
c3, c2 = row(3, 440), row(2, 520)
section(11, L11, [
    dict(t="video", src="1a", at=0, end=wm, frm=40, box=[0, 0, 1920, 1088]),
    dict(t="dim", at=0, end=wm, op=0.72),
    box("nap", w(11, "short"), hs11, c3[0], 320, 440, 440, label="A short rest or nap"),
    box("clock", w(11, "small"), hs11, c3[1], 320, 440, 440, label="Even a small break"),
    box("heart", w(11, "saving"), hs11, c3[2], 320, 440, 440, label="Can save a life"),
    box("early", w(11, "preventable"), wm, c2[0], 300, 520, 480, label="Catch it early"),
    box("combo", w(11, "combined") - 0.4, wm, c2[1], 300, 520, 480, label="Sensor Bio + Siesta"),
    dict(t="wordmark", at=wm, end=L11, tag=w(11, "short", 2) - 0.12, fadeout=L11 - 0.6),
])

# ---------- global assembly ----------
t = 0.0
starts = []
for s in sections:
    s["start"] = round(t, 3); starts.append((s["n"], round(t, 3))); t += s["len"]
total = round(t, 3)
for s in sections:
    if s["n"] == 7: s["dip"] = False          # 6 -> 7 flows straight from the traffic-light setup
    if s["n"] == 1: s["dip"] = False

# ---------- captions ----------
FIX = [(r"\bSociesta\b", "So Siesta"), (r"\bCenterBio\b", "Sensor Bio"), (r"\bSensorBio\b", "Sensor Bio"), (r"\b[Ss]ensor bio\b", "Sensor Bio"),
       (r"\bt -shirt", "T-shirt"), (r"(?<!A )\bsiesta\b", "Siesta"), (r"\bwearables\b", "wearable's"), (r"\b9 ,000", "9,000")]
def fix(txt):
    for a, b in FIX: txt = re.sub(a, b, txt)
    return txt
cues = []
def merged(ws):
    out = []
    for x in ws:
        if out and norm(x["w"]) == "bio" and norm(out[-1]["w"]) == "sensor":
            out[-1] = dict(out[-1], w=" Sensor Bio" + x["w"].strip()[3:], e=x["e"]); continue
        out.append(dict(x))
    return out
KEEP_CAP = {"I", "Siesta", "Siesta's", "Sensor", "SDK", "API", "Twilio", "US", "Army's", "National", "Weather", "Service.", "Texas,", "Austin", "House", "Bill", "Sensor Bio"}
for s in sections:
    ws = merged(WORDS[s["n"]])
    cur = []
    def flush():
        if not cur: return
        text = fix(" ".join(x["w"].strip() for x in cur).replace(" ,", ","))
        cues.append(dict(s=round(s["start"] + LEAD + cur[0]["s"], 3), e=round(s["start"] + LEAD + cur[-1]["e"] + 0.25, 3), text=text, sec=s["n"]))
        cur.clear()
    for i, x in enumerate(ws):
        cur.append(x)
        txt = " ".join(y["w"].strip() for y in cur)
        nxt = ws[i + 1] if i + 1 < len(ws) else None
        nw = nxt["w"].strip() if nxt else ""
        lone_tail = nxt and re.search(r"[.,?]$", nw) and len(txt + " " + nw) <= 46
        new_sentence = nxt and nw[:1].isupper() and re.sub(r"[^\w']", "", nw) not in {re.sub(r"[^\w']", "", k) for k in KEEP_CAP} and len(cur) >= 3
        if (nxt is None or (len(txt) > 34 and not lone_tail) or re.search(r"[.,?]$", x["w"].strip()) and len(txt) > 12
                or (nxt and nxt["s"] - x["e"] > 0.3) or new_sentence):
            flush()
    flush()
for a, b in zip(cues, cues[1:]):
    if a["e"] > b["s"]: a["e"] = b["s"]
s11 = next(x for x in sections if x["n"] == 11)
wm_abs = s11["start"] + next(e["at"] for e in s11["els"] if e["t"] == "wordmark")
cues = [c for c in cues if c["s"] < wm_abs - 0.05]
# raise captions when a bottom overlay is on screen
for c in cues:
    s = next(x for x in sections if x["n"] == c["sec"])
    c["raise"] = any(e.get("bottom") or (e["t"] in ("chip", "tag") and e.get("y", 2000) > 900 and e.get("x") is not None)
                     for e in s["els"] if e["t"] in ("chip", "tag") and (e.get("bottom") or e.get("y", 0) > 900)
                     and s["start"] + e["at"] < c["e"] and s["start"] + e["end"] > c["s"])

def srt_t(x):
    ms = int(round(x * 1000)); h, ms = divmod(ms, 3600000); m, ms = divmod(ms, 60000); sec, ms = divmod(ms, 1000)
    return f"{h:02}:{m:02}:{sec:02},{ms:03}"
(V / "output").mkdir(exist_ok=True)
with open(V / "output/siesta_devpost.srt", "w") as f:
    for i, c in enumerate(cues, 1):
        f.write(f"{i}\n{srt_t(c['s'])} --> {srt_t(c['e'])}\n{c['text']}\n\n")

# ---------- wordmark geometry from the brand file ----------
svg = (V.parent / "brand/siesta_wordmark_white.svg").read_text()
paths = re.findall(r'<path([^>]*)/>', svg)
letters = [re.search(r'd="([^"]+)"', p).group(1) for p in paths if "transform" not in p]
flame = [p for p in paths if "transform" in p][0]
wordmark = dict(viewBox=re.search(r'viewBox="([^"]+)"', svg).group(1), g=re.search(r'<g transform="([^"]+)"', svg).group(1),
                letters=letters, flame_t=re.search(r'transform="([^"]+)"', flame).group(1), flame_d=re.search(r'd="([^"]+)"', flame).group(1))

out = dict(fps=FPS, total=total, sections=sections, captions=cues, wordmark=wordmark, s7=S7)
json.dump(out, open(V / "remotion/src/timeline.json", "w"), indent=1)
print("total", total, "s =", f"{int(total//60)}:{total%60:05.2f}")
for n, st in starts: print(f"  section {n:2}: {int(st//60)}:{st%60:05.2f}  len {next(x for x in sections if x['n']==n)['len']:.2f}")
print("S7", json.dumps(S7))
print(len(cues), "captions")
