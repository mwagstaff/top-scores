# Should we change the £100m Scout?

**5 December 2026 · Keep the current settings.** The most consistent development candidate gained only 12 points over 41 validation weeks. Its estimated advantage of 0.29 points per week falls short of the proposed one-point target. The paired 95% interval runs from −0.27 to +1.00. It won five weeks, tied 32 and lost four. The selection settings remain unchanged. The separate evaluation service was enabled on Sky after this review.

[Full results, source links and all 107 gameweeks](FPL_SCOUT_RESULTS.md)

## What this establishes

The weekly optimiser appears close to the best squads found by a wider search under the same forecasts. The larger uncertainty is the forecasts themselves. There are **zero settled live Scout weeks** in the archive at review time. We cannot yet measure the performance of the complete BSD-backed model or establish global optimality.

| Validation strategy | Points per week | Total |
| --- | ---: | ---: |
| Current fallback | 59.56 | 2,442 |
| Adaptive bench, chosen before validation | 59.85 | 2,454 |
| Best projected team from four searches | 60.10 | 2,464 |
| Higher expected-goal and expected-assist weighting | 57.02 | 2,338 |
| Ownership | 55.10 | 2,259 |
| Recent form | 52.37 | 2,147 |
| Season points per appearance | 50.63 | 2,076 |

The four-search result is exploratory. Selecting it after inspecting validation would require fresh evidence. The higher underlying-statistics weight led development at 65.03 but lost 104 points to the baseline in validation. Removing defensive contribution reduced validation scores by 26 points. Improving average player error alone was insufficient. Giving recent appearances more influence lowered player error but cost 48 squad points.

## Expert comparison

Over 2026/27 GW6–13, the reconstructed starting XI averaged 51.00 against Fantasy Football Scout's 59.125. **GW7–9 accounted for the entire net 65-point deficit.** In GW8 alone, Konsa and Muharemović contributed 23 points for Fantasy Football Scout. Against the Premier League's published XI over the six matched weeks, we averaged 52.67 against 52.83. Our full simulated score averaged 56.125 against the overall FPL average of 48.5 over eight weeks.

These are descriptive comparisons. Experts had access to team news and different selection constraints. Fantasy Football Scout also limits starting XI expenditure. The common measure counts the eleven published starters once each, with no captain multiplier or substitutions. No captain or bench order was inferred from the screenshot. The overall FPL average includes managers with chips, transfers and persistent squads. The linked articles identify the line-ups retrieved for this study. Historical edits to articles cannot be ruled out. Missing expert weeks are excluded.

## Evidence and limitations

- A read-only Sky audit found two selections and two retained forecast inputs. GW14 was locked at 10:59:52 UTC before the 11:00 deadline. GW15 was provisional. No final results existed. The 38 BSD prediction documents could not establish multi-season deadline coverage. The player history collection held 13 gameweeks.
- Re-solving the actual GW14 archived player projections reproduced the published £98.3m team, Barnes captain, Haaland vice and 61.314 expected points. The wider search found no projected improvement. GW14 is excluded from historical scores. Both expert XIs are recorded for later settlement.
- The historical study uses [public fixture histories](https://github.com/vaastav/Fantasy-Premier-League/tree/master/data), supplemented by [official FPL](https://fantasy.premierleague.com/api/bootstrap-static/) player histories for GW11–13. Official settled gameweek totals, participation minutes and cards were checked for all eight current-season weeks. Prior seasons use the published historical scoring in force at the time.
- The first five weeks of each season establish history. Each subsequent replay rebuilds cumulative statistics and team results using earlier rounds, with a five-hour completion buffer. Current-season deadlines are official. Older cut-offs approximate the deadline as two hours before first kick-off. Target-week outcomes are isolated from prediction. Doubles sum both fixtures. The importer infers historical club from the opposite side's opponent ID and deduplicates repeated player-fixture records.
- **All 107 historical weeks are exploratory.** The retrospective schedule can reveal postponements. Fixture rows supply the roster, round price and ownership, whose exact publication times are unverified. Players with no fixture are absent, including possible bench enablers. Departed players can remain in the pool. Historical corrections may be present. No contemporary injuries, eligibility flags, set-piece roles, predicted line-ups or complete BSD forecast archive were available. Historical team strength uses goals without BSD xG. All strategies share these limitations. Production can withhold picks when BSD coverage is absent.
- The merged archive's xP field lacked trustworthy forecast timestamps and gave implausibly strong development results. It and its blend were excluded. Official FPL projections, the legacy Assistant Manager, availability calibration and BSD-specific tuning require genuine deadline evidence. The local evaluator compares the first two and an equal-weight FPL blend where available.

## Design and decision rule

Each week starts with £100m and the same eligible pool. Enforce positional quotas, three per club, legal starters, captain, vice and ordered automatic substitutions. Ignore chips and transfer costs. Historical form uses up to five matches, with no history scored zero. Season and form rates scale with fixture count. Ownership ranks by selected count. Baseline comparisons reuse Scout appearance probabilities.

Development covered 2023/24 and 2024/25 GW6–38. Adaptive bench was selected for positive gains in both seasons. Validation covered 2025/26 GW6–38 and 2026/27 GW6–13. Estimates pair the same weeks across models. Four-week block resampling allows some dependence between adjacent weeks. Small subgroups are descriptive and can overlap. Congestion means a club had fixtures less than 72 hours apart. The secondary rolling comparison is exploratory and assumes earlier results through two rounds ago were available.

The current search values reserve keepers at 3.5% and outfield reserves at 8.5%. Adaptive first solves normally, then weights keeper cover by starter absence probability and outfield cover by expected absent outfield starters divided by three, capped at 50%. Light uses zero, deep uses 10% and 20%. Reranking chooses among those four squads using the existing full XI, captain fallback and ordered substitution calculation. Reference adds three weight pairs with longer solve limits. It found just 0.050 more expected points per validation week on average. That is an observed gain, not an upper bound. Proven solver status applies to the linear objective. A small exhaustive test checks the fuller objective. Hindsight uses known points to optimise the XI and captain with a legal bench, solely as a ceiling for this pool.

Other experiments vary the recent window (3, 8 or 10), exponential decay, expected versus realised attacking rates, appearance smoothing, congestion penalties, realised returns, clean sheets, bonus and defensive contributions. Exact settings are in [run.js](../api/scout/study/run.js). No personal teams enter this evaluation.

**Next decision.** Keep publication unchanged. Evaluate adaptive, reranking and the official blend prospectively. Prioritise missed starts, captain returns and fixture forecast calibration when deadline data accumulates. Reconsider adoption when independent gains reach one point per week, persist across periods, have a positive lower uncertainty bound, and pass legality and latency checks. Record inconclusive results without automatically promoting a model.

## Reproduce locally

Use Node with the locked API dependencies, Python 3.11+ and curl. Use an empty directory for a fresh download or the saved study cache for the original evidence. Upstream files can change. The cache includes SHA-256 checksums. From the repository root run

```sh
D="$HOME/Documents/Top-Scores-Scout-2026-12-05"
rtk python3 api/scout/study/fetch.py "$D"
rtk python3 api/scout/study/import.py "$D"
rtk proxy node api/scout/study/run.js "$D"/20??-??.json
rtk python3 api/scout/study/report.py "$D" > "$D/report.md"
rtk proxy node --test api/fantasy_scout.test.js api/scout/storage.test.js api/scout/study/study.test.js
rtk python3 -B -m unittest discover -s api/scout/study
```

Run the Mongo storage test only with SCOUT_TEST_MONGO pointing at an isolated loopback test instance. The report expects the fixed December study window. Each JSON result retains squad IDs, captain, vice, cost, projections, realised scoring components, errors and timings. Timing varies with machine and concurrency.

## Continuous evaluation on Sky

Enabled on 5 December 2026. The [user service](../ops/systemd/top-scores-scout-evaluation.service) runs independently of the API under the Sky operator account. User lingering keeps it running across logouts and starts it on boot. It reads public Scout selections and results from local Mongo. It never publishes picks, changes weights or writes to Mongo.

The evaluator polls once a minute and every two seconds in the final 15 minutes. It saves alternatives once per distinct forecast revision. Republishing identical inputs preserves the first calculation time. The report follows the latest published revision and checks the settled score against the API. A revision first evaluated after the deadline counts as retrospective, including a last-second update missed between polls. GW14 began in this category. GW15 was first captured before deadline.

From the workstation, inspect the service and reports with

```sh
rtk ssh sky 'systemctl --user status top-scores-scout-evaluation --no-pager'
rtk ssh sky 'cat ~/.local/share/top-scores-scout-evaluation/data/results.json'
rtk ssh sky 'cat ~/.local/share/top-scores-scout-evaluation/data/totals.json'
rtk ssh sky 'journalctl --user -u top-scores-scout-evaluation -n 30 --no-pager'
```

The weekly report lists pending weeks, errors and settled comparisons. Totals separate prospective and retrospective alternatives and include points, difference against published Scout and wins, ties and losses. Empty totals mean there are no graded weeks in that group. Each revision file contains the actual line-ups, coverage and calculation time. Preserve the data directory across releases.

### Three additional comparisons from GW15, December 2026

The evaluator reads the matching compressed forecast revision from `fantasy_scout_projections`. It reuses the publisher’s resolved line-up roles and checks every first-week points and appearance forecast before applying the first two changes. The public Scout keeps its original settings.

- `relativeFixtures` scales attacking returns against the club’s own last ten matches, with five prior matches at 1.42 goals, and solves a fresh squad.
- `captaincy` keeps all 15 published players and bench order. It chooses captain and vice using ten matches, 45% underlying attacking weight and twelve prior matches for appearance smoothing.
- `legacyBlend` solves a fresh squad using equal weights for published and genuine archived Assistant Manager forecasts. It requires complete legacy coverage. The older `blend` uses official FPL forecasts instead.

Each calculation is frozen separately under `data/alternatives/` by revision and model. In `results.json`, use **each model’s own** `alternatives[name].preDeadline` when reviewing these three. The top-level timestamp belongs to the original experiments. Missing inputs and failed reproductions appear as per-model errors and are retried. Only the final published revision counts. The snapshot-only CLI lacks compressed inputs and runs the original comparisons only.

Review after approximately ten settled weeks from GW15. Use matched prospective weeks, points gained per week, wins/ties/losses, captain and substitution effects, and sensitivity to the largest gain. Report gaps separately. GW14 is retrospective for all three. No model is promoted automatically.

### Automatic expert comparisons

The [expert timer](../ops/systemd/top-scores-scout-experts.timer) runs separately from model evaluation. For weeks with a public Scout snapshot, it checks the Fantasy Football Scout homepage pitch and the Premier League news sitemap and Scout Selection article. It checks hourly, every five minutes within 48 hours of deadline and every minute in the final hour. The timer wakes each minute to decide which checks are due.

The collector matches photo codes or player names and clubs to the archived FPL roster. It checks the gameweek, publication date, formation, distinct players and club limits. The bench is excluded. Each source has an independent status and revision history in `experts-SEASON-GW.json`. The last valid pre-deadline XI is retained through transient errors and locked at deadline. If missing, the collector retries hourly for five days and records any late capture separately. A source that never publishes a recognisable XI is omitted from scoring. Changes to third-party page formats can require parser maintenance.

The evaluator automatically picks up changed files, including after settlement. In `results.json`, inspect `experts` for collection status and `comparisons` for settled scores. In `totals.json`, `expertXI` compares each source against the published Top Scores starting XI on matched weeks only. Wins and positive differences favour the external source. Each starter counts once, without captain bonuses or substitutions. Prospective and retrospective here refer to when the expert XI was captured. The historical study still uses its fixed [expert dataset](../api/scout/study/experts.json).

Check the schedule and retrieval logs with `systemctl --user list-timers top-scores-scout-experts.timer` and `journalctl --user -u top-scores-scout-experts.service` on Sky.

### Install or update independently

Run from the repository root. The evaluator has its own dependencies and copies of the solver modules so a normal API release cannot replace an experiment mid-study. Use a separate data directory for materially different experiments.

```sh
rtk ssh sky 'mkdir -p ~/.local/share/top-scores-scout-evaluation/app ~/.config/systemd/user'
rtk proxy bash -c 'cd api && rsync -aR fantasy_team_short_name_mappings.json scout/{backtest,planner,projection,score}.js scout/fixture.cjs scout/study/{run,shadow,alternatives,study.test,experts,experts.test}.js sky:.local/share/top-scores-scout-evaluation/app/'
rtk scp ops/systemd/top-scores-scout-evaluation.service ops/systemd/top-scores-scout-experts.{timer,service} sky:.config/systemd/user/
rtk ssh sky 'cd ~/.local/share/top-scores-scout-evaluation/app && npm install --ignore-scripts --save-exact mongodb@6.21.0 highs@1.16.0 cheerio@1.2.0 && node --test scout/study/*.test.js'
rtk ssh sky 'systemctl --user daemon-reload && systemctl --user enable --now top-scores-scout-experts.timer && systemctl --user enable top-scores-scout-evaluation && systemctl --user restart top-scores-scout-evaluation'
```

To stop evaluation while preserving all records, use `systemctl --user disable --now top-scores-scout-experts.timer top-scores-scout-evaluation` on Sky. For an independent local pass run `rtk proxy node --env-file=.env.local scout/study/shadow.js "$D/shadow"` from the API directory.
