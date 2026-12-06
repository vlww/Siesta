# Writes video/manifest.json: every asset, its role, in/out points and key events (seconds in the 30 fps proxy).
import json, subprocess, pathlib
V = pathlib.Path(__file__).resolve().parents[2]
def dur(p):
    return round(float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",str(p)]).decode().strip()),3)
clips = {
 "1a": dict(file="clips/(dashboard crew grid, idle)", proxy="build/proxies/1a.mp4", role="S1 hook bg (35%), S3 'dashboard', S9 crew grid, S11 calm bg (40%)", size="1920x1088 Mac screen rec",
   events={"static_crew_grid":"0-83.6","victor_live_card_box_px":[40,155,487,460],"victor_live_line_y":330}),
 "1b": dict(proxy="build/proxies/1b.mp4", role="S2 readiness heat grid", events={"crew_grid":"0-3.2","readiness_tab_click":3.2,"hovers":"8-16"}),
 "1c": dict(proxy="build/proxies/1c.mp4", role="S9 crew -> wearer detail", events={"crew_grid":"0-2.9","victor_detail_opens":2.9,"readiness_history_visible":"6.5-11","last_clean_frame":11.0,"macos_screenshot_toolbar_appears":11.2}),
 "1d": dict(proxy="build/proxies/1d.mp4", role="S10 /presenter/compare", events={"draw_animation":"0-5","last_clean_frame":9.5,"macos_screenshot_toolbar_appears":9.6,
   "alert_pin_dot_px":[924,121],"over_limit_chip_px":[1087,67],"under_limit_chips_px":[[529,67],[1717,67]],"columns_x":[[45,600],[640,1190],[1235,1785]],"free_areas":"x>1790; y 1000-1080"}),
 "2a": dict(proxy="build/proxies/2a.mp4", role="S3 phone panel, S4B readiness walkthrough", size="666x1440",
   events={"top_score_54_why_tiles":"0-6.5","scroll_1":"7-15","hold_why_tiles_todays_heat":"16-21.9","scroll_2":"22-31","hold_heat_chart_days_in_heat_gauge":"32-41.9","days_in_heat_gauge_frac_xy_at_34s":[0.244,0.35],"control_center_avoid":42}),
 "2b_2c": dict(proxy="build/proxies/2b_2c_blur.mp4", role="S8 history + Me/emergency contact", events={"live_screen":0,"history_tab":1.4,"history_scroll":"2.2-6.9","me_tab":8.8,"contact_rows":12,"phone_number_visible_BLURRED":"12.2-25.8","keyboard_avoid":23.2}),
 "2d_screenrec": dict(proxy="build/proxies/2d_screenrec.mp4", role="S8 sending the text", events={"tap_text_emergency_contact":13.4,"dialog_text_mom_now":"13.5-14.75","confirm_tap":14.8,"texting_mom":15.25,"text_sent":16.25}),
 "2d_camera": dict(proxy="build/proxies/2d_camera.mp4", role="S8 friend's phone receives text", size="1620x1080", events={"message_arrives":16.7,"close_ups":"19-23.9","number_visible":"none (contact name only)"}),
 "2e": dict(proxy="build/proxies/2e.mp4", role="S8 fall countdown", events={"are_you_ok":1.6,"dismissed":6.1}),
 "2f_widget": dict(file="build/photos/2f_homescreenwidget.jpg", role="S3 beside phone", events={"readiness":54}),
 "2f_live_activity": dict(file="build/photos/2f_lockscreenliveactivity.jpg", role="S3 beside phone", events={"next_break":"41 min"}),
 "3_screenrec": dict(proxy="build/proxies/3_screenrec_blur.mp4", role="S4A pairing phone panel (synced, offset 0 to 3_camera)", events={"welcome":"0-9.5","pair_your_band":"10-16.5","press_the_button":17.0,"paired":"23.5-25","about_you":25.5,"who_to_text_number_BLURRED":"28-31","break_alerts":31.5,"today":34}),
 "3_camera": dict(proxy="build/proxies/3_camera.mp4", role="S4A band close-up, S6 green", hdr="HLG -> SDR via LUT", events={"clap":"6-7","band_blue_blinking":17.0,"button_press":"20.5-21.5","blue_until":27,"green":"34.2-end","led_px":[1300,450]}),
 "4_screenrec": dict(proxy="build/proxies/4_screenrec.mp4", role="S5/S7 phone panel (phone t = camera t - 1.0)", events={"start_session_screen":"0-5.5","start_tap":5.5,"live_ring":6,"break_now_red":"170.0-179.9","taking_a_break_tap":180,"break_screen":"180-249.9","cleared":"250.0-254.4","live_again":255}),
 "4_camera": dict(proxy="build/proxies/4_camera.mp4", role="S5 laptop metrics, S6 green close-up, S7 band beats", hdr="HLG -> SDR via LUT",
   events={"laptop_readiness":"0-9","band_blue":8.8,"laptop_live_steady":10,"band_green":11.0,"waiting_laptop_metrics":"14-106","jumping_jacks":"110-146","band_yellow_first_visible":147.0,"send_break_click":170.5,"laptop_break_now":171.0,"band_red":171.3,"band_blue_on_break":181.2,"band_purple":250.6,"laptop_cleared":"250-252","band_green_again":255.6,
   "led_px":{"11":[1311,600],"148":[1560,585],"175":[1240,640],"182":[1275,600],"251":[1500,540],"256":[1485,525]},"laptop_screen_px":[60,80,1080,700]}),
 "5_bike": dict(file="build/photos/5_bike.jpg", role="S10 'went to the gym'", note="rotated 90deg CW to upright (EXIF lost in HEIC->JPG)"),
 "5_tshirt_pic": dict(file="build/photos/5_tshirt_pic.jpg", role="S10 'T-shirt'"),
 "5_hoodienobreaks_pic": dict(file="build/photos/5_hoodienobreaks_pic.jpg", role="S10 '2 hoodies'"),
 "5_hoodiebreaks_pic": dict(file="build/photos/5_hoodiebreaks_pic.jpg", role="S10 '2 hoodies + breaks'"),
 "5_graphs": dict(files=["build/photos/5_tshirt_graph.jpg","build/photos/5_hoodienobreaks_graph.jpg","build/photos/5_hoodiebreaks_graph.jpg"], role="S10 Sensor Bio app HR graphs"),
}
for k,c in clips.items():
    if "proxy" in c: c["duration"] = dur(V/c["proxy"])
audio = json.load(open(V/"build/audio/report.json")) if (V/"build/audio/report.json").exists() else {}
m = {"canvas":"1920x1080@30","clips":clips,
     "audio":{str(i):{"file":f"build/audio/{i}.wav","duration":dur(V/f"build/audio/{i}.wav"),"words":f"build/words/{i}.json"} for i in range(1,12)},
     "music":None}
json.dump(m, open(V/"manifest.json","w"), indent=1)
print(json.dumps(m, indent=1))
