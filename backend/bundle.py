"""Hosted server: unpack the data bundle (a Render Secret File) into data/ at startup.

data/ never goes to GitHub (the repo is public). The few small files the server needs are packed by
scripts/make_deploy_bundle.py into one JSON file, uploaded as a private Secret File on the host, and
written into data/ here if they aren't already there. Locally there is no bundle and nothing happens.
"""
from __future__ import annotations

import json
import logging
from pathlib import Path

from backend.config import DATA, env

log = logging.getLogger("siesta")
DEFAULT = "/etc/secrets/siesta_data.json"   # where Render mounts Secret Files


def unpack() -> None:
    f = Path(env("SIESTA_BUNDLE", DEFAULT) or DEFAULT)
    if not f.exists():
        return
    try:
        files = json.loads(f.read_text())["files"]
    except Exception as e:  # noqa: BLE001
        log.warning("data bundle unreadable (%s)", type(e).__name__)
        return
    DATA.mkdir(parents=True, exist_ok=True)
    n = 0
    for name, body in files.items():
        dst = DATA / Path(name).name          # flat: no paths from the bundle
        if not dst.exists():
            dst.write_text(json.dumps(body))
            n += 1
    log.info("data bundle: %d files unpacked", n)
