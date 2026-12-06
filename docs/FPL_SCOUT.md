# FPL Scout

Open **Scout** from FPL in Top Scores or visit `/fpl/scout`. The public pitch is available without a linked team. Both clients use the same API for projections, legal squads, captaincy, bench order, transfers and history. All changes are previews. The manager confirms any changes separately in FPL.

On the main FPL pitch, select the binoculars in the manager row to see the Scout’s team and bench. Your avatar stays first. The Scout ranks among rivals by gameweek points, following any tied rivals. The comparison uses the last £100m selection saved before that week’s deadline, with normal captaincy and automatic substitutions and no chips or transfer hits. It appears once play starts, remains available after settlement and is hidden for weeks without a locked selection. The separate Scout button still opens planning.

When no fixture in the next gameweek has a usable BSD expected-goals forecast, Scout shows “The Scout is in the stands”. Performance stays available. Picks return on refresh as soon as coverage begins, with a warning if some forecasts are missing. Both clients respect reduced motion.

## Reading a recommendation

- **Scout picks** builds a new squad for the next open deadline. The standard budget is £100m. Unlimited removes the spending cap. My budget uses bank plus selling proceeds and accounts for savings on retained players. The displayed market value can exceed that budget.
- Search or select a player for fixture evidence, availability, alternatives and controls to keep, start, exclude or captain them. These constraints apply to the independent Scout squad. Reset clears them.
- **Your team** preserves the supplied XI, captain, vice and bench order. **Best existing XI** shows the changes possible with zero transfers. Compare the recommended transfers against this second figure to isolate their benefit.
- The planner considers one, three or five upcoming gameweeks, limited by the remaining season. It can roll transfers, fund purchases through cheaper replacements and optionally take four-point deductions. Prices stay fixed at the latest snapshot. Figures include already incurred costs where supplied. Individual swaps show player projections before formation, captaincy and deductions.
- Chip previews compare using a chip now with saving it within the visible fixture window and its eligibility dates. Wildcard uses at least three weeks where possible. Free Hit previews last one week. Later non-Wildcard estimates use the projected squad or its last known composition. Check chip availability and any restored squad after Free Hit.
- **Performance** opens the original deadline team, final scoring players and comparisons with the FPL average and available manager history. Only overlapping scored weeks count for a manager comparison.
- **Expert comparisons** shows Fantasy Football Scout and Premier League Scout alongside Top Scores for each gameweek and across the season. Each pair uses only settled weeks with both starting XIs recorded. Captain multipliers and automatic substitutes are excluded. A missing team never counts as zero. Late captures are included and labelled. On iPhone, pull down on Scout or Performance to refresh.

## Website navigation

Scout, Mine, Best XI and Transfers switch the line-up above the pitch. Each shows its projected total when available. Open Projected points, Transfer planner, Captain and chips or Squad settings beside the pitch on desktop or below the bench on mobile. Back to pitch returns to the selected line-up. Browser Back also works between these views. A direct link opens the requested view with the receiving browser’s own team and settings.

## Using Scout on iPhone

Switch line-ups above the pitch. Tap the points total for the comparison and scoring breakdown. Incoming players have a mint outline and an IN badge, with the outgoing names below the bench. The transfer planner, captain and chip advice, and squad settings each have their own view. At accessibility text sizes the pitch switches to a list.

While FPL is active the app checks for changes about every two minutes. It also refreshes previously used Scout data during existing iOS background refresh opportunities. iOS controls the timing. A protected local cache is scoped to the API and manager. It restores the public selection and default comparison, skips private inputs after six hours and rejects expired gameweeks. Manual scenarios stay in memory. Pull down to refresh after changing the team in FPL.

## Where the team comes from

The signed-in app can read the current private team. Public manager picks are the latest published gameweek and can be out of date. Both clients allow manual corrections to the squad, prices, bank, transfers and chips. Missing affordability inputs leave transfer advice unavailable until supplied.

The website prepares Scout while FPL is open. Switching between FPL and Scout keeps the selected line-up, planning inputs and recommendations in memory. Visible FPL pages check for updates every two minutes and when the browser regains focus or connectivity. An unchanged forecast only needs a status check. Where browser storage is available, the complete public forecast survives reloads until its deadline. Personal plans and shared squads stay out of this disk cache and need a fresh lookup after a full reload.

Pairing a browser syncs preferences. To share a private squad, match the browser code on its Scout page, enable that browser in the app's website sync settings and refresh FPL or Scout on the phone. This permission also enables the upcoming FPL pitch. See [pairing and revocation](FPL_PREFERENCES_SYNC.md). The website stores the allowed planning fields in its existing SQLite database. Permission lasts 30 days and each snapshot is usable for six hours. Revoking access or changing manager removes the grant. Already viewed information can remain visible until refresh.

Personal planning posts the squad and scenario to the Top Scores API. Responses are private with HTTP caching disabled. The API holds up to 64 recent calculated plans in memory for five minutes, keyed by the full request including forecast revision. No FPL sign-in credentials are required by the planning service. Personal scenarios are excluded from public HTML, Mongo archives and backtesting.

## Forecast and selection

1. FPL supplies deadlines, gameweek assignments, player IDs, prices, scoring history, availability and roles. Each fixture gets its own estimate. A blank scores zero and doubles add both projections. Recent form uses up to five completed team matches, including missed appearances. Small samples lean on season and positional estimates.
2. BSD supplies Premier League results, home and away form, expected goals where present, match forecasts and available line-ups. Match by teams, venue and kick-off, with existing name mappings. Missing forecasts fall back to team strength and league estimates. Check the warnings and player evidence for coverage.
3. The model estimates appearance and 60-minute probabilities, then position-specific returns for goals, assists, clean sheets, saves, defensive contributions, bonus and deductions. The weights are initial estimates. Confidence labels indicate evidence coverage and availability.
4. HiGHS runs in bounded worker threads. The search enforces 2 goalkeepers, 5 defenders, 5 midfielders, 3 forwards, at most 3 per club and a legal XI. It uses a linear bench allowance and a small preference for saving marginal transfers. A feasible time-limited solution can be displayed.
5. For each chosen squad the API evaluates legal XIs, captain fallback and ordered automatic substitutions using independent appearance probabilities. This improves the displayed score for that squad. The search cannot guarantee a global optimum under that fuller model. Rotation, correlated absences and late news can all change the outcome.

## Runtime and API

Install the locked API dependencies including HiGHS and its WebAssembly asset. Release the API through the normal operator-managed process, rebuild both web bundles and ship the iOS build. The existing Mongo, BSD and website preference database configuration is sufficient. The API runtime owns publication. The monitor and scraper do not need additional schedules.

The API checks for rollover each minute and normally recalculates every five minutes, increasing to two minutes within six hours of the deadline. It reuses current FPL caches and refreshes independently when needed. BSD predictions are refreshed every three hours or every 30 minutes near the deadline. Upstream outages can delay publication. The last unexpired selection can be restored after restart. A passed deadline is never returned as the next pick.

All paths below are relative to `/api/v1/fantasy/scout`.

| Request | Result |
| --- | --- |
| GET root | Current revision, deadline, warnings, player forecasts and both public squads |
| GET /status | Small refresh response. Fetch the full snapshot again when its revision changes |
| GET /player/:id | Current player evidence |
| GET /manager/:id | Public scores and latest published picks when available |
| POST /plan | Revision, scenario and optional squad in the request body. Money is in tenths of a million. A 409 requires fresh data and a 422 indicates invalid or infeasible inputs |
| GET /history and /history/:gw | Deadline summaries and detailed snapshots. Optional season is the starting calendar year |

The history endpoint reads the evaluator’s local results.json from `~/.local/share/top-scores-scout-evaluation/data` or `SCOUT_EVALUATION_DIR`. The API process needs read access to this directory. Weekly `experts` and season `expertTotals` expose scores and coverage only. A missing report leaves ordinary history available.

Mongo stores BSD forecasts in `bsd_predictions`, fixture rows in `fantasy_player_history`, compressed model inputs in `fantasy_scout_projections`, the last published revision in `fantasy_scout_selections` and settled scores in `fantasy_scout_results`. A selection freezes at its deadline. Final scoring waits for completed fixtures and FPL's checked flag. Retain these collections for evaluation.

## Verification and backtesting

From the repository root, run the following checks with the corresponding dependencies installed.

```sh
rtk proxy node --test api/fantasy_scout.test.js api/scout/storage.test.js
rtk npm --prefix web run check
rtk npm --prefix web run build
rtk npm --prefix web test
rtk proxy node --test web/tests/scout.browser.mjs
rtk npm --prefix api run scout:backtest
```

The storage test skips unless `SCOUT_TEST_MONGO` points to an isolated loopback Mongo instance. It creates and drops its own test database. The separate browser test needs Playwright and Chrome, or an explicit `PLAYWRIGHT_MODULE` and `PLAYWRIGHT_CHANNEL`. Requests are intercepted locally. Run FantasyScoutTests, ScoutRenderingTests, FantasyPreferenceSyncTests and FantasyAutoSubstitutionTests on an iOS simulator.

Run the backtest with the API Mongo environment configured. It reads settled deadline records and emits JSON by gameweek and model version. Compare player error, bias, sample sizes and actual squad scores against FPL projections, season averages, form and the existing Assistant Manager. Review coverage by position, expected minutes and projected points. Partial baselines can have different player pools. Historical match results alone cannot reconstruct pre-deadline availability, prices or forecasts. An empty report is expected before the first archived gameweek settles.

The [December 2026 public squad study](FPL_SCOUT_STUDY.md) covers reconstructed historical replays, independent validation, expert comparisons and the optional local shadow evaluator. Its experiment settings leave published selection defaults unchanged.
