import importlib, unittest

build = importlib.import_module("import").build


class Replay(unittest.TestCase):
    def test_no_target_statistics_or_late_results(self):
        rows = []
        for f, w, day in [(1, 4, 1), (2, 5, 12), (3, 6, 10), (4, 6, 11)]:
            for i in [1, 2]:
                rows.append(
                    dict(
                        position="MID",
                        fixture=f,
                        element=i,
                        round=w,
                        was_home=i == 1,
                        opponent_team=3 - i,
                        kickoff_time=f"2025-01-{day:02}T15:00:00Z",
                        team_h_score=f,
                        team_a_score=0,
                        name=str(i),
                        value=50,
                        selected=10,
                        minutes=90,
                        total_points=f,
                    )
                )
        a = next(build(rows, 2024, {}))
        self.assertEqual(a["actual"][1]["total_points"], 7)
        self.assertEqual(a["input"]["bootstrap"]["elements"][0]["total_points"], 1)
        self.assertEqual(len(a["input"]["events"]), 1)
        self.assertTrue(a["double"])
        rows[-1].update(total_points=100, minutes=0, team_h_score=12)
        self.assertEqual(a["input"], next(build(rows, 2024, {}))["input"])
