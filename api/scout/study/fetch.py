"""Cache public inputs for the December 2026 experiment. Keep the cache for exact reruns."""

import json, subprocess, sys, time, hashlib
from pathlib import Path

root = Path(sys.argv[1])
root.mkdir(parents=True, exist_ok=True)


def fetch(url, name):
    path = root / name
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        data = subprocess.check_output(
            ["curl", "-fsSL", "--retry", "3", "--max-time", "45", url]
        )
        if not name.endswith(".csv"):
            json.loads(data)
        path.write_bytes(data)
        time.sleep(0.2)
    return path


for year in range(2023, 2027):
    season = f"{year}-{(year+1)%100}"
    fetch(
        f"https://raw.githubusercontent.com/vaastav/Fantasy-Premier-League/master/data/{season}/gws/merged_gw.csv",
        season + ".csv",
    )
base = "https://fantasy.premierleague.com/api/"
b = json.loads(
    fetch(base + "bootstrap-static/", "bootstrap-static-bootstrap-static").read_text()
)
if not b["events"][0]["deadline_time"].startswith("2026-"):
    raise ValueError("Use a cached 2026/27 bootstrap")
for p in b["elements"]:
    fetch(base + f'element-summary/{p["id"]}/', f'history/{p["id"]}')
for gw in range(6, 14):
    fetch(base + f"event/{gw}/live/", f"live-event_{gw}_live")
files = [
    *sorted(root.glob("live-event_*_live")),
    *root.glob("*.csv"),
    root / "bootstrap-static-bootstrap-static",
    *sorted((root / "history").iterdir()),
]
(root / "sources.sha256").write_text(
    "".join(
        hashlib.sha256(f.read_bytes()).hexdigest()
        + "  "
        + str(f.relative_to(root))
        + "\n"
        for f in files
    )
)
