"""Write data/display_names.json: {wearer number: first name} from the org member list.
Only for the demo, with the crew's permission. data/ is gitignored; first names only (no emails, birthdays,
height or weight). Run: PYTHONPATH=. .venv/bin/python scripts/make_display_names.py"""
import asyncio
import json

import httpx

from backend.config import DATA, SENSORBIO_BASE, env
from backend.crew import export_user_ids


async def main():
    headers = {"Authorization": f"APIKey {env('SENSORBIO_API_KEY')}"}
    async with httpx.AsyncClient(http2=True, headers=headers, timeout=30, base_url=SENSORBIO_BASE) as c:
        users, page = [], 1
        while True:
            b = (await c.get("/v1/organizations/users", params={"page": page})).json()
            users += b.get("users") or []
            pg = b.get("pagination") or {}
            if page >= int(pg.get("available_pages") or 1):
                break
            page += 1
    first = {u["id"]: (u.get("name") or "").strip().split(" ")[0].capitalize() for u in users}
    names = {i: first[uid] for i, uid in enumerate(export_user_ids(), 1) if first.get(uid)}
    (DATA / "display_names.json").write_text(json.dumps(names, indent=1))
    print(f"wrote {len(names)} first names to data/display_names.json")


asyncio.run(main())
