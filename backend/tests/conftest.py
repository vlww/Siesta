import os

os.environ["SIESTA_DATA_SOURCE"] = "file"   # tests never call the Sensor Bio API
for k in ("TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN"):
    os.environ[k] = ""
