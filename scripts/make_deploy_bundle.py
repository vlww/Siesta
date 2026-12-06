"""Pack the small data files the hosted server needs into data/deploy_bundle.json (gitignored).

Upload that file's contents as a Render Secret File named siesta_data.json. It holds first names
(shown with the crew's permission), nightly scores and the recorded sessions: keep it out of git.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from backend.crew import export_user_ids  # noqa: E402

DATA = ROOT / "data"
NAMES = ["display_names.json", "team_labels.json", "readiness_and_rides.json", "rides_minute.json",
         "shift_beats.json", "biometrics_cache.json"]
files = {n: json.loads((DATA / n).read_text()) for n in NAMES if (DATA / n).exists()}
files["user_ids.json"] = export_user_ids()
out = DATA / "deploy_bundle.json"
out.write_text(json.dumps({"files": files}, separators=(",", ":")))
print(f"wrote {out.relative_to(ROOT)}: {out.stat().st_size // 1024} KB, files: {', '.join(sorted(files))}")
