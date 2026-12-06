#!/usr/bin/env bash
# Deploy the Siesta server + crew console to Google Cloud Run.
# Usage: scripts/deploy_cloudrun.sh <gcp-project-id> [region]
#   First time only, create the project and link billing yourself, e.g.:
#     gcloud projects create siesta-heat-<suffix> --name=Siesta
#     gcloud billing projects link siesta-heat-<suffix> --billing-account=<ACCOUNT_ID>
# Secrets: read from .env by backend/config.py and passed as service env vars (never printed, never in the image).
# The access key lives in data/deploy_access_key.txt (gitignored); it is generated on the first deploy.
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT=${1:?project id}
REGION=${2:-us-central1}
SERVICE=siesta

gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com --project "$PROJECT"

(cd dashboard-v2 && npm run build >/dev/null)

KEYFILE=data/deploy_access_key.txt
[ -s "$KEYFILE" ] || .venv/bin/python -c "import secrets; print(secrets.token_urlsafe(18))" > "$KEYFILE"

ENVFILE=$(mktemp -t siesta-env).yaml
trap 'rm -f "$ENVFILE"' EXIT
PYTHONPATH=. .venv/bin/python - "$ENVFILE" "$KEYFILE" <<'PY'
import json, sys
from backend.config import env
out, keyfile = sys.argv[1], sys.argv[2]
names = ["SENSORBIO_API_KEY", "SENSORBIO_SDK_KEY", "MY_USER_ID", "NWS_USER_AGENT", "SITE_NAME", "EMPLOYER_BREAK",
         "TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN", "TWILIO_FROM_NUMBER", "EMERGENCY_CONTACT_NUMBER"]
vals = {n: env(n) for n in names if env(n)}
vals.update({"LIVE_SOURCE": "replay", "SIESTA_ACCESS_KEY": open(keyfile).read().strip()})
with open(out, "w") as f:
    for k, v in vals.items():
        f.write(f"{k}: {json.dumps(v)}\n")
print("env vars set:", ", ".join(sorted(vals)))   # names only
PY

# one always-on instance: the live session lives in memory and the biometrics refresh runs every 5 min
gcloud run deploy "$SERVICE" --project "$PROJECT" --region "$REGION" --source . \
  --allow-unauthenticated --env-vars-file "$ENVFILE" \
  --min-instances 1 --max-instances 1 --no-cpu-throttling --cpu 1 --memory 1Gi \
  --timeout 3600 --session-affinity --quiet

URL=$(gcloud run services describe "$SERVICE" --project "$PROJECT" --region "$REGION" --format 'value(status.url)')
KEY=$(cat "$KEYFILE")
echo
echo "Dashboard (open once, it remembers the key): $URL/k/$KEY"
echo "Phone server address (Me tab):              $URL/k/$KEY"
echo "$URL" > data/deploy_url.txt
