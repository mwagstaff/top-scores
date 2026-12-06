"""Paired weekly comparisons. Resample circular four-week blocks within seasons."""

import json, random, sys
from pathlib import Path
from statistics import mean, median
from collections import defaultdict

root = Path(sys.argv[1])
weeks = [json.loads(f.read_text()) for f in sorted(root.glob("20??-??.json.result"))]
assert [(w["season"], w["gw"]) for w in weeks] == [
    (s, g) for s in range(2023, 2027) for g in range(6, 14 if s == 2026 else 39)
]
experts = json.loads(Path(__file__).with_name("experts.json").read_text())


def table(headers, rows):
    print("|" + "|".join(headers.split()) + "|")
    print("|" + "---|" * len(headers.split()))
    for row in rows:
        print(
            "|"
            + "|".join(f"{v:.2f}" if isinstance(v, float) else str(v) for v in row)
            + "|"
        )
    print()


def values(ws, key, field="score"):
    return [w["models"][key][field] for w in ws]


def compare(ws, key):
    groups = defaultdict(list)
    for w in ws:
        groups[w["season"]].append(
            w["models"][key]["score"] - w["models"]["base"]["score"]
        )
    diffs = sum(groups.values(), [])
    rng = random.Random(20261205)
    samples = []
    for _ in range(5000):
        total = 0
        for a in groups.values():
            for j in range(0, len(a), 4):
                start = rng.randrange(len(a))
                total += sum(a[(start + k) % len(a)] for k in range(min(4, len(a) - j)))
        samples.append(total / len(diffs))
    samples.sort()
    return [
        mean(diffs),
        (
            f"{samples[125]:+.2f} to {samples[4874]:+.2f}"
            if len(ws) >= 12
            else "too few weeks"
        ),
        sum(x > 0 for x in diffs),
        diffs.count(0),
        sum(x < 0 for x in diffs),
    ]


dev = [w for w in weeks if w["season"] < 2025]
test = weeks[len(dev) :]
print(
    "# Public £100m Scout replay tables\n\nExploratory reconstructions only. See [method and decision](FPL_SCOUT_STUDY.md). The preselected validation comparison is adaptive versus base. All other validation columns are descriptive. Intervals use 5,000 paired circular four-week block resamples within seasons.\n"
)
print("## Adaptive bench against the unchanged fallback\n")
groups = (
    [(str(y), [w for w in weeks if w["season"] == y]) for y in range(2023, 2027)]
    + [("Development", dev), ("Validation", test)]
    + [
        (k, [w for w in test if fn(w)])
        for k, fn in [
            ("Ordinary", lambda w: not w["blank"] and not w["double"]),
            ("Blank", lambda w: w["blank"]),
            ("Double", lambda w: w["double"]),
            ("Congested", lambda w: w["congested"]),
        ]
    ]
)
table(
    "Period Weeks Base Adaptive Difference 95%-interval Wins Ties Losses",
    [
        [
            k,
            len(ws),
            mean(values(ws, "base")),
            mean(values(ws, "adaptive")),
            *compare(ws, "adaptive"),
        ]
        for k, ws in groups
        if ws
    ],
)
print(
    "## Forecast and search experiments\n\nCaptain includes the multiplier. XI excludes captain bonus and substitutions. Missed counts absent starters. MAE averages weekly player errors. Ownership is a ranking, so has no points error. Hindsight uses known outcomes and is excluded from tuning.\n"
)
rows = []
for k in weeks[0]["models"]:
    a = values(test, k)
    rows.append(
        [
            k,
            mean(values(dev, k)),
            mean(a),
            sum(a),
            min(a),
            *[mean(values(test, k, f)) for f in ["xi", "captain", "subs", "missed"]],
            (
                mean(x["mae"] for x in values(test, k, "accuracy"))
                if k != "ownership"
                else "—"
            ),
            sum(values(test, k, "proven")),
        ]
    )
table("Model Dev Validation Total Worst XI Captain Subs Missed MAE Proven-solves", rows)
# Secondary walk-forward policy. Leave a whole intervening week for settlement.
# Never use the hindsight result, even indirectly, when choosing a model.
options = [
    k for k in dev[0]["models"] if k not in ("hindsight", "form", "season", "ownership")
]
rolling = []
for w in test:
    prior = [
        a
        for a in weeks
        if a["season"] < w["season"]
        or (a["season"] == w["season"] and a["gw"] < w["gw"] - 1)
    ]
    choice = max(options, key=lambda k: sum(values(prior, k)))
    rolling.append(w["models"][choice]["score"])
print(
    f"A secondary rolling policy picked the highest cumulative scoring experimental model using previous seasons and results through two weeks earlier. It averaged {mean(rolling):.2f} in validation. This is exploratory.\n"
)
print("## Validation diagnostics\n")
table(
    "Position MAE Bias RMSE",
    [
        [
            p,
            *[
                mean(w["models"]["base"]["position"][i][k] for w in test)
                for k in ["mae", "bias", "rmse"]
            ],
        ]
        for i, p in enumerate(["GK", "DEF", "MID", "FWD"])
    ],
)
gain = [
    a - b
    for a, b in zip(
        values(test, "reference", "projected"), values(test, "base", "projected")
    )
]
print(
    f"Mean absolute minutes error was {mean(values(test,'base','minutesMAE')):.2f} per player-week. The wider search improved projected points in {sum(x>0 for x in gain)}/{len(test)} weeks, averaging {mean(gain):.3f} extra projected points across all weeks. Median base solve time was {median(values(test,'base','ms')):.0f} ms. Adaptive adds a second solve with median {median(values(test,'adaptive','ms')):.0f} ms on this machine.\n"
)
print(
    "## Expert comparisons\n\nRaw starting XI only. Each link identifies the published team. FPL average includes normal manager scoring and is shown alongside our full score.\n"
)
rows = []
pairs = defaultdict(list)
for w in weeks:
    if w["season"] != 2026:
        continue
    g = w["gw"]
    data = json.loads((root / f"2026-{g:02}.json").read_text())
    scores = {}
    for e in experts:
        if e["season"] != 2026 or e["gw"] != g:
            continue
        assert len(set(e["ids"])) == len(e["ids"]) == 11
        total = sum(data["actual"][str(i)]["total_points"] for i in e["ids"])
        scores[e["source"]] = f"[{total:g}]({e['url']})"
        pairs[e["source"]].append((w["models"]["base"]["xi"], total))
    rows.append(
        [
            g,
            w["models"]["base"]["xi"],
            scores.get("FFScout", "—"),
            scores.get("PL", "—"),
            w["models"]["base"]["score"],
            w["average"],
        ]
    )
table("GW Base-XI FFScout-XI PL-XI Base-full FPL-average", rows)
for k, v in pairs.items():
    print(
        f"Across {len(v)} matched weeks our XI averaged {mean(x for x,y in v):.2f} against {k} at {mean(y for x,y in v):.2f}.\n"
    )
print("## Weekly results\n")
table(
    "Season GW Base Adaptive Difference Captain Subs Missed Form Ownership Hindsight",
    [
        [
            w["season"],
            w["gw"],
            b["score"],
            m["adaptive"]["score"],
            m["adaptive"]["score"] - b["score"],
            b["captain"],
            b["subs"],
            b["missed"],
            m["form"]["score"],
            m["ownership"]["score"],
            m["hindsight"]["score"],
        ]
        for w in weeks
        for m in [w["models"]]
        for b in [m["base"]]
    ],
)
