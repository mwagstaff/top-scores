"use strict";
const test = require("node:test"),
  assert = require("node:assert/strict");
const { sample } = require("./scout/fixture.cjs");
const { plan, solve } = require("./scout/planner");
const { project, historyRows } = require("./scout/projection");
const { bestXI, counts, legal, lineup, settle } = require("./scout/score");
const { evaluate } = require("./scout/backtest");
const { pool } = require("./scout/worker");
const { expiryFor } = require("./scout/service");
function own(d) {
  const p = bestXI(d.players.slice(0, 15));
  return {
    ids: p.ids,
    captain: p.captain,
    vice: p.vice,
    free: 1,
    bank: 100,
    sell: Object.fromEntries(d.players.slice(0, 15).map((p) => [p.id, p.price])),
    chips: [],
  };
}
test("every legal formation can be forced, including five defenders and one forward", async () => {
  const d = sample(30);
  for (const shape of [
    [3, 4, 3],
    [3, 5, 2],
    [4, 3, 3],
    [4, 4, 2],
    [4, 5, 1],
    [5, 2, 3],
    [5, 3, 2],
    [5, 4, 1],
  ]) {
    const start = [1, ...shape].flatMap((n, i) =>
      d.players
        .filter((p) => p.pos === i + 1)
        .slice(0, n)
        .map((p) => p.id),
    );
    const { picks } = await plan(d, { start, captain: start[2] });
    assert.equal(picks.formation, shape.join("-"));
    assert.equal(picks.captain, start[2]);
    assert.equal(picks.ids.length, 15);
    assert.deepEqual(counts(picks.ids.map((id) => d.players[id - 1])), [0, 2, 5, 5, 3]);
    assert.ok(picks.cost <= 1000);
  }
});
test("linear optimum agrees with exhaustive replacement and formation search on a small pool", async () => {
  const d = sample(17);
  for (const p of d.players) p.weekly[0].play = 1;
  const [s] = await solve(d.players);
  // Re-ranking may change the final bench. Compare each set of 15 under
  // the same linear objective, checking every legal starting arrangement.
  function optimum(pool) {
    let best = -Infinity;
    const points = (p) => p.weekly[0].points;
    for (let a = 0; a < 12; a++)
      for (let b = a + 1; b < 13; b++)
        for (let c = b + 1; c < 14; c++)
          for (let f = c + 1; f < 15; f++) {
            const bench = [pool[a], pool[b], pool[c], pool[f]];
            const xi = pool.filter((p) => !bench.includes(p));
            if (!legal(xi)) continue;
            const value =
              xi.reduce((n, p) => n + points(p), 0) +
              Math.max(...xi.map(points)) +
              bench.reduce((n, p) => n + points(p) * (p.pos === 1 ? 0.035 : 0.085), 0);
            best = Math.max(best, value);
          }
    return best;
  }
  let best = -Infinity;
  for (const g of [1, 15, 16])
    for (const df of [2, 3, 4, 5, 6, 17])
      best = Math.max(best, optimum(d.players.filter((p) => p.id !== g && p.id !== df)));
  assert.equal(s.proven, true);
  assert.ok(Math.abs(optimum(d.players.filter((p) => s.ids.includes(p.id))) - best) < 0.01);
});
test("budget modes, club cap, exclusion and invalid locks", async () => {
  const d = sample(60);
  d.players.forEach((p) => {
    p.price = 40 + p.id * 2;
  });
  const team = own(d);
  team.bank = 0;
  const rich = await plan(d, { mode: "unlimited", exclude: [1] });
  assert.ok(!rich.picks.ids.includes(1));
  const mine = await plan(d, { mode: "mine", team });
  assert.ok(mine.picks.cost <= mine.funds);
  for (const p of d.players)
    assert.ok(mine.picks.ids.filter((id) => d.players[id - 1].team === p.team).length <= 3);
  await assert.rejects(plan(d, { locked: [2], exclude: [2] }), /locked player/);
  await assert.rejects(plan(d, { locked: [1, 20, 39, 58] }), /three players/);
  await assert.rejects(plan(d, { mode: "mine" }), /selling prices/);
});
test("no fabricated affordability, no free moves when exhausted, paid hits are net", async () => {
  const d = sample(45),
    team = own(d);
  team.free = 0;
  const incomplete = await plan(d, { team: { ...team, sell: {} } });
  assert.ok(incomplete.best);
  assert.deepEqual(incomplete.plans, []);
  const hold = await plan(d, { team });
  assert.equal(hold.plans[0].moves.length, 0);
  d.players[26].weekly[0].points = 35;
  const paid = await plan(d, { team, hits: true });
  assert.ok(paid.plans[0].moves.length > 0);
  assert.equal(paid.plans[0].hit, 4 * paid.plans[0].moves.length);
  assert.ok(paid.total > paid.holdTotal);
});
test("a cheaper sale funds a second purchase, accounting for actual selling prices", async () => {
  const d = sample(30),
    team = own(d);
  team.bank = 0;
  team.free = 2;
  d.players.forEach((p) => {
    p.price = 60;
    p.weekly[0] = { play: 1, points: p.id <= 15 ? 4 : 1 };
  });
  team.sell = Object.fromEntries(team.ids.map((id) => [id, 59]));
  d.players[16].price = 38;
  d.players[16].weekly[0].points = 5;
  d.players[26].price = 80;
  d.players[26].weekly[0].points = 18;
  const p = (await plan(d, { team })).plans[0];
  assert.deepEqual(p.moves.map((m) => m.in).sort(), [17, 27]);
  assert.equal(p.bank, 0);
  team.free = 1;
  assert.ok(!(await plan(d, { team })).plans[0].ids.includes(27));
});
test("multiweek plans conserve cash, roll free transfers and scope temporary chips", async () => {
  const d = sample(45),
    team = own(d);
  team.free = 0;
  team.chips = ["3xc", "bboost", "freehit", "wildcard"];
  const r = await plan(d, { team, horizon: 5 });
  assert.equal(r.plans.length, 5);
  assert.equal(r.plans[0].moves.length, 0);
  assert.equal(r.plans[1].free, 1);
  for (const p of r.plans) {
    assert.ok(p.bank >= 0);
    assert.ok(p.moves.length <= p.free);
  }
  assert.equal(r.chips.length, 4);
  assert.ok(r.chips.filter((c) => c.use).length <= 1);
  assert.equal((await plan(d, { team: { ...team, active: "freehit" }, horizon: 5 })).plans.length, 1);
  assert.equal(
    (await plan(d, { team: { ...team, previousFreeHit: true } })).chips.some((c) => c.chip === "freehit"),
    false,
  );
  assert.deepEqual(
    expiryFor(
      {
        chips: [
          { name: "wildcard", start_event: 2, stop_event: 19 },
          { name: "wildcard", start_event: 20, stop_event: 38 },
        ],
      },
      21,
    ),
    { wildcard: 38 },
  );
});
test("keeper, formation-safe auto substitutions, captain fallback, Bench Boost and final scoring agree", () => {
  const d = sample(15),
    by = (id) => d.players[id - 1];
  const xi = [1, 2, 3, 4, 7, 8, 9, 10, 12, 13, 14].map(by),
    bench = [15, 11, 5, 6].map(by);
  for (const p of d.players) p.weekly[0] = { points: p.id, play: 1 };
  for (const id of [1, 2]) by(id).weekly[0] = { points: 0, play: 0 };
  const p = lineup(xi, bench, 0, "", 2, 3, true);
  assert.equal(p.benchPoints, 20);
  assert.equal(p.captainPoints, 3);
  assert.equal(lineup(xi, bench, 0, "3xc", 2, 3, true).points, p.points + 3);
  assert.equal(lineup(xi, bench, 0, "bboost", 2, 3, true).benchPoints, 37);
  const live = {
    elements: d.players.map((p) => ({
      id: p.id,
      stats: { minutes: p.weekly[0].play * 90, total_points: p.weekly[0].points },
    })),
  };
  const r = settle({ ...d, picks: p }, live, 41);
  assert.equal(r.score, p.points);
  assert.equal(r.captain, 3);
  assert.ok(!r.used.includes(11));
});
test("double fixtures are separate, blanks score zero, injuries excluded and forecasts explained", () => {
  const fixtures = [1, 2].map((id) => ({
    id,
    event: 1,
    team_h: 1,
    team_h_difficulty: 2,
    team_a_difficulty: 4,
    team_a: 2,
    kickoff_time: "2026-12-0" + (id * 2) + "T12:00:00Z",
    finished: true,
  }));
  const rows = historyRows(
    {
      elements: [
        {
          id: 1,
          stats: { minutes: 180, total_points: 9 },
          explain: fixtures.map((f) => ({
            fixture: f.id,
            stats: [{ identifier: "minutes", value: 90, points: f.id + 3 }],
          })),
        },
      ],
    },
    fixtures,
    new Map([[1, { team: 1 }]]),
  );
  assert.deepEqual(
    rows[1].map((r) => r.total_points),
    [4, 5],
  );
  const missed = historyRows(
    {
      elements: [
        {
          id: 1,
          stats: { minutes: 90, total_points: 4 },
          explain: [{ fixture: 1, stats: [{ identifier: "minutes", value: 90, points: 4 }] }],
        },
      ],
    },
    fixtures,
    new Map([[1, { team: 1 }]]),
  );
  assert.deepEqual(
    missed[1].map((r) => [r.minutes, r.total_points]),
    [
      [90, 4],
      [0, 0],
    ],
  );
  const bootstrap = {
    teams: [
      { id: 1, name: "Arsenal", short_name: "ARS" },
      { id: 2, name: "Spurs", short_name: "TOT" },
    ],
    events: [],
    elements: [1, 2].map((id) => ({
      id,
      team: 1,
      element_type: 2,
      now_cost: 50,
      minutes: 450,
      starts: 5,
      status: id === 1 ? "a" : "s",
      web_name: "Defender",
    })),
  };
  const players = project({
    bootstrap,
    fixtures,
    history: rows,
    weeks: [1, 2],
    events: [],
    lineups: {},
    now: 0,
    matchTeam: (a, b) => a === b,
    nameScore: () => 0,
    predictions: [
      {
        event: { home_team: "Arsenal", away_team: "Tottenham Hotspur", event_date: fixtures[0].kickoff_time },
        markets: { match_result: { prob_home: 62 }, expected_goals: { home: 2, away: 0.6 } },
      },
      {
        event: { home_team: "Arsenal", away_team: "Tottenham Hotspur", event_date: fixtures[1].kickoff_time },
        markets: { expected_goals: { home: null, away: null } },
      },
    ],
  });
  assert.deepEqual(players[0].details.map(f => f.forecast), [true, false]);
  assert.equal(players[0].details[0].win, 0.62);
  assert.equal(players[0].details[0].difficulty, 2);
  assert.ok(players[0].weekly[0].points > 0);
  assert.equal(players[0].weekly[1].points, 0);
  assert.equal(players[1].available, false);
  assert.equal(players[1].weekly[0].points, 0);
});
test("backtest rejects hindsight, reports partial inputs and position errors", async () => {
  const d = sample(15);
  d.updated = "2026-12-01T00:00:00Z";
  d.standard = bestXI(d.players);
  const r = { participated: [], score: 0, actual: Object.fromEntries(d.players.map((p) => [p.id, 0])) };
  const report = await evaluate(d, r);
  assert.equal(report.comparisons.scout.position.GK.n, 2);
  assert.ok(report.comparisons.form.partial);
  await assert.rejects(evaluate({ ...d, updated: d.deadline }, r), /pre-deadline/);
});
test("worker returns both public squads and honours cancellation", async () => {
  const w = pool(1),
    data = sample();
  try {
    const c = new AbortController();
    c.abort();
    await assert.rejects(w.run({ data }, c.signal), /Cancelled/);
    const result = await w.run({ data });
    assert.equal(result.standard.ids.length, 15);
    assert.ok(result.unlimited);
  } finally {
    w.close();
  }
});

test("personal rows freeze purchases, count hits once and preserve the submitted squad", async () => {
  const data=sample(45),team={...own(data),spent:4,free:0,used:2};
  const before=structuredClone(team);
  const a=await plan(data,{team,advice:true,horizon:3,exact:3,maxHit:4});
  assert.deepEqual(team,before);
  assert.equal(a.rows[0].gain,0);
  for(const row of a.rows){
    const n=Number(row.id);
    assert.equal(row.pick.moves.length,n);
    assert.equal(row.pick.hit,4+4*n);
    assert.equal(row.allowed,n<=1);
    const squad=row.pick.ids.map(id=>data.players[id-1]);
    assert.equal(row.weekly[1],bestXI(squad,1).points);
    assert.equal(row.weekly[2],bestXI(squad,2).points);
    assert.ok(Math.abs(row.total-a.rows[0].total-row.gain)<0.002);
  }
  assert.equal(a.rows.at(-1).id,"3");
});
test("Wildcard expires at the feed deadline, waives spent hits and respects competing chips",async()=>{
  const data={...sample(45),expiry:{wildcard:15,bboost:15},chipDeadlines:{wildcard:"2027-01-01T18:30:00Z"}};
  const team={...own(data),free:0,used:2,spent:4,chips:["wildcard"]};
  const input={team,advice:true,horizon:3};
  const a=await plan(data,input);
  assert.equal(a.deadline,data.chipDeadlines.wildcard);
  assert.match(a.detail,/expires this deadline/);
  assert.equal(a.rows.at(-1).pick.hit,0);
  assert.equal(a.rows.at(-1).next,1);
  assert.equal((await plan(data,{...input,wildcard:"save"})).suggested,"0");
  team.active="bboost";
  assert.ok(!(await plan(data,input)).rows.some(r=>r.id==="wildcard"));
});
test("personal player preferences constrain purchases and captain independently of public picks",async()=>{
  const data=sample(45),team=own(data);
  const a=await plan(data,{team,advice:true,horizon:1,exclude:[2],captain:17});
  assert.equal(a.rows[0].allowed,false);
  const row=a.rows.find(r=>r.id==="1");
  assert.equal(row.pick.captain,17);
  assert.equal(row.pick.moves[0].out,2);
  assert.equal(a.suggested,"1");
});

test("timing compares a later rebuild on the same horizon and stops at the current chip window",async()=>{
  const data=sample(45),team={...own(data),chips:["wildcard"],free:0};
  data.expiry={wildcard:16};
  for(const p of data.players){
    p.price=50;
    p.weekly.forEach((week,i)=>{
      week.play=1;
      week.points=(i===0 ? p.id<=15 : p.id>15) ? 7 : 1;
    });
  }
  team.sell=Object.fromEntries(team.ids.map(id=>[id,50]));
  const input={team,advice:true,horizon:3};
  const partial=await plan(data,{...input,quick:true});
  assert.equal(partial.pending,true);
  assert.equal(partial.suggested,undefined);
  const advice=await plan(data,input);
  assert.equal(advice.suggested,"0");
  assert.match(advice.timing,/GW16/);
  assert.equal(advice.rows[0].gain,0);
  data.expiry.wildcard=15;
  const last=await plan(data,input);
  assert.equal(last.suggested,"wildcard");
  assert.doesNotMatch(last.detail,/GW16/);
});
