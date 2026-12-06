"use strict";
// Optional integration test. Only use an isolated local Mongo instance.
// No API listener, production configuration or upstream calls are needed.
const test = require("node:test"),
  assert = require("node:assert/strict");
const { EventEmitter } = require("node:events");
const { sample } = require("./fixture.cjs");
test(
  "Mongo publication, restart, deadline rollover, immutable picks and final scores",
  { skip: !process.env.SCOUT_TEST_MONGO },
  async (t) => {
    const fs = require("node:fs"), path = require("node:path");
    const dir = fs.mkdtempSync(path.join(require("node:os").tmpdir(), "scout-history-"));
    process.env.SCOUT_EVALUATION_DIR = dir;
    t.after(() => fs.rmSync(dir, {recursive:true, force:true}));
    const uri = new URL(process.env.SCOUT_TEST_MONGO);
    assert.equal(uri.hostname, "127.0.0.1");
    uri.pathname = "/scout_test_" + process.pid;
    process.env.MONGODB_URI_TOP_SCORES = uri.href;
    const mongo = require("../mongo_client"),
      bsd = require("../bsd_client");
    const db = await mongo.getDb();
    assert.equal(db.databaseName, uri.pathname.slice(1));
    t.after(async () => {
      await db.dropDatabase();
      await mongo.closeMongoConnection();
    });
    const clock = Date.now();
    let now = clock;
    t.mock.method(Date, "now", () => now);
    const stamp = (ms) => new Date(clock + ms).toISOString();
    // Use the next real second for the deadline and advance the mocked clock.
    const data = sample(30),
      teams = Array.from({ length: 19 }, (_, id) => ({ id, name: "T" + id, short_name: "T" + id }));
    const bootstrap = {
      teams,
      events: [
        { id: 1, deadline_time: stamp(60000) },
        { id: 2, deadline_time: stamp(900000) },
      ],
      elements: data.players.map((p) => ({
        id: p.id,
        team: p.team,
        web_name: p.name,
        element_type: p.pos,
        now_cost: p.price,
        minutes: 540,
        starts: 6,
        status: "a",
      })),
    };
    const fixtures = bootstrap.events.map((e) => ({
      id: e.id,
      event: e.id,
      kickoff_time: e.deadline_time,
      team_h: 1,
      team_a: 2,
    }));
    const live = {
      elements: data.players.map((p) => ({ id: p.id, stats: { minutes: 90, total_points: 3 }, explain: [] })),
    };
    t.mock.method(bsd, "getPremierLeaguePredictions", async () => [
      {
        event: { id: 9, league_id: 1, home_team: "T1", away_team: "T2", event_date: stamp(60000) },
        markets: { match_result: { prob_home: 70 }, expected_goals: { home: 2, away: 1 } },
      },
    ]);
    const options = {
      source: () => ({ bootstrap, fixtures, bootstrapAt: stamp(0), fixturesAt: stamp(0) }),
      fetchBootstrap: async () => bootstrap,
      fetchFixtures: async () => fixtures,
      remote: async () => live,
      matchTeam: (a, b) => a === b,
      nameScore: () => 0,
      legacy: () => ({}),
    };
    const { createScout } = require("./service");
    const routes = {};
    function service() {
      const s = createScout(options);
      s.register({ get: (path, fn) => (routes[path] = fn), post: (path, fn) => (routes[path] = fn) }, "");
      t.after(() => s.stop());
      return s;
    }
    async function request(path = "", body, params = {}) {
      const res = Object.assign(new EventEmitter(), {
        set() {},
        status(code) {
          this.code = code;
          return this;
        },
        json(v) {
          this.value = v;
        },
      });
      await routes["/fantasy/scout" + path]({ params, query: {}, body }, res);
      return res;
    }
    const first = service();
    await first.tick();
    const snap = (await request()).value;
    assert.equal(snap.weeks?.[0], 1, snap.error);
    assert.equal(snap.players.find((p) => p.team === 1).details[0].win, 0.7);
    const status = (await request("/status")).value;
    assert.equal(status.revision, snap.revision);
    assert.equal(status.players, undefined);
    assert.equal(status.stale, false);
    assert.equal((await request("/plan", { revision: "obsolete" })).code, 409);
    assert.equal(
      (await request("/plan", { revision: snap.revision })).value.picks.points,
      snap.standard.points,
    );
    assert.equal((await request("/history")).value.rows.length, 0);
    assert.equal((await request("/pitch/:gw", null, { gw: 1 })).value, null);
    first.stop();
    const second = service();
    await second.tick();
    assert.equal((await request()).value.revision, snap.revision);
    now = clock + 61000;
    assert.equal((await request()).code, 503);
    fixtures[0].finished = true;
    bootstrap.events[0].data_checked = true;
    bootstrap.events[0].average_entry_score = 41;
    await second.tick();
    assert.equal((await request()).value.weeks[0], 2);
    const past = (await request("/history/:gw", null, { gw: 1 })).value;
    const { ids, captain, vice, cost } = snap.standard;
    assert.deepEqual((await request("/pitch/:gw", null, { gw: 1 })).value,
      { gw: 1, deadline: snap.deadline, ids, captain, vice, cost });
    assert.equal((await request("/pitch/:gw", null, { gw: 2 })).value, null);
    assert.equal(past.revision, snap.revision);
    assert.equal(past.result.score, 36);
    assert.equal((await request("/history")).value.rows[0].average, 41);
    const file = path.join(dir, "results.json");
    fs.writeFileSync(file, JSON.stringify([{
      key: [snap.season, 1, snap.revision].join("-"), deadline: snap.deadline,
      experts: {PL: {selection:{ids:ids.slice(0,11),preDeadline:true}}},
    }]));
    const history = (await request("/history")).value;
    assert.deepEqual(history.rows[0].experts.PL, {scout:33,expert:33,retrospective:false});
    assert.deepEqual(history.expertTotals.PL, {scout:33,expert:33,weeks:1,retrospective:0});
    assert.ok(await db.collection("fantasy_scout_projections").findOne({ revision: snap.revision }));
  },
);
