import os

os.environ["SIESTA_DATA_SOURCE"] = "file"   # tests never call the Sensor Bio API
for k in ("TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN"):
    os.environ[k] = ""
os.environ["IMESSAGE_FALLBACK"] = "off"     # tests never send a real text
os.environ["EMERGENCY_CONTACT_NUMBER"] = ""
os.environ["HEAT_SOURCE"] = "july"          # no NWS calls in tests
os.environ.pop("LIVE_SOURCE", None)
os.environ["DISPLAY_NAMES"] = "off"        # privacy default: Wearer N
