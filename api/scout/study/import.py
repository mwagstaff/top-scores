"""Convert public fixture CSVs into exploratory weekly inputs. No live credentials."""

import csv, json, sys
from collections import defaultdict
from pathlib import Path
from datetime import datetime, timedelta

stats = "minutes starts total_points goals_scored assists expected_goals expected_assists saves penalties_saved yellow_cards red_cards own_goals penalties_missed bps bonus defensive_contribution".split()


def instant(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def build(rows, season, deadlines):
    games, sides, seen = {}, {}, {}
    for r in rows:
        if r["position"] not in ("GK", "DEF", "MID", "FWD"):
            continue
        f, i, w = int(r["fixture"]), int(r["element"]), int(r["round"])
        home = str(r["was_home"]).lower() == "true"
        sides[f, not home] = int(r["opponent_team"])
        games[f] = dict(
            id=f,
            event=w,
            kickoff_time=r["kickoff_time"],
            home_score=int(r["team_h_score"]),
            away_score=int(r["team_a_score"]),
        )
        item = dict(
            id=i,
            fixture=f,
            home=home,
            web_name=r["name"],
            element_type=["", "GK", "DEF", "MID", "FWD"].index(r["position"]),
            now_cost=int(r["value"]),
            owned=int(r["selected"]),
            stats={k: float(r.get(k) or 0) for k in stats},
        )
        if (i, f) in seen and seen[i, f]["stats"] != item["stats"]:
            raise ValueError((i, f))
        seen[i, f] = item
    for f, g in games.items():
        g.update(team_h=sides[f, True], team_a=sides[f, False])
    teams = [
        dict(id=t, name=str(t), short_name=str(t)) for t in sorted(set(sides.values()))
    ]
    for w in sorted({g["event"] for g in games.values()}):
        if w <= 5:
            continue
        week = [g for g in games.values() if g["event"] == w]
        deadline = (
            instant(deadlines[w]["deadline_time"])
            if w in deadlines
            else min(instant(g["kickoff_time"]) for g in week) - timedelta(hours=2)
        )
        past = [
            g
            for g in games.values()
            if g["event"] < w
            and instant(g["kickoff_time"]) + timedelta(hours=5) < deadline
        ]
        allowed = {g["id"] for g in past}
        history, actual, players = (
            defaultdict(list),
            defaultdict(
                lambda: dict(minutes=0, total_points=0, yellow_cards=0, red_cards=0)
            ),
            {},
        )
        for (i, f), r in seen.items():
            g = games[f]
            if f in allowed:
                history[i].append(dict(date=g["kickoff_time"], **r["stats"]))
            if g["event"] != w:
                continue
            players[i] = {
                k: v for k, v in r.items() if k not in ("fixture", "home", "stats")
            }
            players[i]["team"] = sides[f, r["home"]]
            for k in actual[i]:
                actual[i][k] += r["stats"][k]
        for i, p in players.items():
            for k in stats:
                p[k] = sum(r[k] for r in history[i])
            p["points_per_game"] = p["total_points"] / max(
                1, sum(r["minutes"] > 0 for r in history[i])
            )
        events = [
            dict(
                status="finished",
                event_date=g["kickoff_time"],
                home_team=str(g["team_h"]),
                away_team=str(g["team_a"]),
                home_score=g["home_score"],
                away_score=g["away_score"],
            )
            for g in past
        ]
        fixtures = [
            {k: g[k] for k in ("id", "event", "kickoff_time", "team_h", "team_a")}
            for g in past + week
        ]
        counts = [
            sum(t["id"] in (g["team_h"], g["team_a"]) for g in week) for t in teams
        ]
        yield dict(
            season=season,
            gw=w,
            average=deadlines.get(w, {}).get("average_entry_score"),
            blank=0 in counts,
            double=max(counts) > 1,
            congested=any(
                0
                < (
                    instant(g["kickoff_time"]) - instant(h["kickoff_time"])
                ).total_seconds()
                < 259200
                and {g["team_h"], g["team_a"]} & {h["team_h"], h["team_a"]}
                for g in week
                for h in past + week
            ),
            input=dict(
                bootstrap=dict(teams=teams, elements=list(players.values()), events=[]),
                weeks=[w],
                fixtures=fixtures,
                history=history,
                events=events,
                predictions=[],
                lineups={},
                now=int(deadline.timestamp() * 1000),
                playedByTeam={
                    t["id"]: sum(t["id"] in (g["team_h"], g["team_a"]) for g in past)
                    for t in teams
                },
            ),
            actual=actual,
        )


if __name__ == "__main__":
    root = Path(sys.argv[1])
    for file in sorted(root.glob("20??-??.csv")):
        season = int(file.name[:4])
        rows = list(csv.DictReader(file.open()))
        deadlines = {}
        if season == 2026:
            rows = [r for r in rows if int(r["round"]) <= 10]
            b = json.loads((root / "bootstrap-static-bootstrap-static").read_text())
            deadlines = {
                e["id"]: e for e in b["events"] if e["finished"] and e["data_checked"]
            }
            if (root / "history").exists():
                last = max(int(r["round"]) for r in rows)
                for p in b["elements"]:
                    for r in json.loads((root / "history" / str(p["id"])).read_text())[
                        "history"
                    ]:
                        if last < r["round"] <= 13 and r["round"] in deadlines:
                            rows.append(
                                dict(
                                    r,
                                    name=p["web_name"],
                                    position=["", "GK", "DEF", "MID", "FWD"][
                                        p["element_type"]
                                    ],
                                )
                            )
        for record in build(rows, season, deadlines):
            if season == 2026:
                live = json.loads(
                    (root / f"live-event_{record['gw']}_live").read_text()
                )
                official = {e["id"]: e["stats"] for e in live["elements"]}
                for i in set(official) | set(record["actual"]):
                    for k in ("minutes", "total_points", "yellow_cards", "red_cards"):
                        if record["actual"].get(i, {}).get(k, 0) != official.get(
                            i, {}
                        ).get(k, 0):
                            raise ValueError(
                                ("Official outcome mismatch", record["gw"], i, k)
                            )
            (root / f'{season}-{record["gw"]:02}.json').write_text(json.dumps(record))
