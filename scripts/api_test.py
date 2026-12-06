import os, json, time, httpx
from dotenv import load_dotenv

load_dotenv()
KEY = os.environ["SENSORBIO_API_KEY"]
ME = os.environ["MY_USER_ID"]
BASE = "https://api.sensorbio.com"
client = httpx.Client(http2=True, headers={"Authorization": f"APIKey {KEY}"}, timeout=30)

def get(path, **params):
    r = client.get(BASE + path, params=params)
    print(f"\n=== {path} {params} → {r.status_code}")
    if r.status_code != 200 or not r.content:
        print(r.text[:800]); return None
    return r.json()

# 1. Org members: try page=1, fall back to page=0
users = get("/v1/organizations/users", page=1) or get("/v1/organizations/users", page=0)
if users: print(json.dumps(users, indent=2)[:2000])

# 2. My biometrics from the last 6 hours, with 0 treated as "not measured"
since = int((time.time() - 6 * 3600) * 1000)
bio = get("/v1/biometrics", user_id=ME, **{"last-timestamp": since, "limit": 200})
if bio:
    rows = bio["data"]
    clean = lambda k: [r[k] for r in rows if r.get(k)]   # drops 0 / missing
    hr, hrv, br, spo2 = clean("bpm"), clean("hrv"), clean("brpm"), clean("spo2")
    avg = lambda v: round(sum(v) / len(v), 1) if v else None
    print(f"{len(rows)} readings in last 6h | HR avg {avg(hr)} | HRV avg {avg(hrv)} ms "
          f"({len(hrv)} valid) | breathing {avg(br)} ({len(br)} valid) | SpO2 {avg(spo2)} ({len(spo2)} valid)")
    nxt = bio.get("links", {}).get("next")
    if nxt: print("next page:", nxt.replace("api.getsensr.io", "api.sensorbio.com"))