"use strict";
const test = require("node:test"),
  assert = require("node:assert/strict");
const fs = require("node:fs"),
  os = require("node:os"),
  path = require("node:path");
const { sample } = require("../fixture.cjs");
const { select, searches, score } = require("./run");
const { record, grade } = require("./shadow");
const { legal, bestXI } = require("../score");
test("wider search includes the original, returns legal squads and matches exhaustive 16-player reference", async () => {
  const pool = sample(16).players;
  const picks = await searches(pool);
  for (const pick of Object.values(picks)) {
    assert.equal(new Set(pick.ids).size, 15);
    assert.ok(pick.cost <= 1000);
    assert.ok(legal(pick.ids.slice(0, 11).map((id) => pool[id - 1])));
    assert.ok(picks.reference.points >= pick.points);
  }
  const exact = Math.max(
    ...pool.filter((p) => p.pos === 1).map((g) => bestXI(pool.filter((p) => p !== g)).points),
  );
  assert.equal(picks.reference.points, exact);
});
test("frozen picks survive reruns, enforce timestamps and reject incomplete settlement", async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "scout-study-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const s = sample();
  s.standard = await select(s.players);
  await assert.rejects(record(dir, { ...s, updated: s.deadline }));
  await assert.rejects(record(dir, { ...s, deadline: "bad" }));
  const first = await record(dir, s);
  assert.deepEqual(await record(dir, s), first);
  const frozen = JSON.parse(fs.readFileSync(path.join(dir, first.key + ".json")));
  const r = {
    participated: s.players.map((p) => p.id),
    actual: Object.fromEntries(s.players.map((p) => [p.id, 2])),
    score: 24,
  };
  assert.equal(grade(s, frozen, r).scores.published.score, 24);
  assert.throws(() => grade(s, frozen, { ...r, actual: {} }));
  assert.throws(() => grade(s, { ...frozen, revision: "wrong" }, r));
  assert.throws(() => grade(s, frozen, { ...r, score: 23 }));
});
test("actual points use vice and auto-sub when captain misses out", async () => {
  const players = sample().players,
    pick = await select(players);
  const actual = Object.fromEntries(
    players.map((p) => [
      p.id,
      { minutes: p.id === pick.captain ? 0 : 90, total_points: p.id === pick.captain ? 0 : 2 },
    ]),
  );
  const result = score(players, pick, actual);
  assert.deepEqual([result.score, result.xi, result.captain, result.subs, result.missed], [24, 20, 4, 2, 1]);
  delete actual[1];
  assert.throws(() => score(players, pick, actual));
});
test("continuous evaluation reuses identical revisions, notices settlement and separates retrospective totals", async (t) => {
  const { refresh } = require("./shadow");
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "scout-watch-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const s = {
    ...sample(),
    _id: "test",
    deadline: new Date(Date.now() + 600000).toISOString(),
    updated: new Date(Date.now() - 3000).toISOString(),
  };
  s.standard = await select(s.players);
  let result = null;
  const db = {
    collection: (name) =>
      name.endsWith("selections")
        ? { find: () => ({ sort: () => [s] }), findOne: async () => s }
        : { find: () => ({ toArray: async () => (result ? [result] : []) }), findOne: async () => result },
  };
  const cache = new Map(),
    read = (name) => JSON.parse(fs.readFileSync(path.join(dir, name + ".json")));
  assert.equal(await refresh(db, dir, cache), 2000);
  const initial = read("results")[0];
  s.updated = new Date().toISOString();
  await refresh(db, dir, cache);
  assert.equal(read("results")[0].generated, initial.generated);
  result = {
    _id: s._id,
    updated_at: "1",
    participated: s.players.map((p) => p.id),
    actual: Object.fromEntries(s.players.map((p) => [p.id, 2])),
    score: 24,
  };
  await refresh(db, dir, cache);
  assert.equal(read("totals").prospective.published.points, 24);
  assert.deepEqual(read("totals").retrospective, {});
  await refresh(db, dir, new Map());
  assert.equal(read("totals").prospective.published.weeks, 1);
  result.updated_at = "2";
  result.score = 25;
  await refresh(db, dir, cache);
  assert.equal(read("results")[0].status, "error");
  assert.deepEqual(read("totals").prospective, {});
});

test("new alternatives freeze independently, retry missing inputs and never inherit an earlier timestamp", async (t) => {
  const { project } = require("../projection");
  const { totals } = require("./shadow");
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "scout-alternatives-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const s = sample(30);
  const teams = Array.from({ length: 20 }, (_, id) => ({ id, name: "Club" + id, short_name: "T" + id }));
  const input = {
    weeks: [15],
    now: Date.now(),
    history: {},
    predictions: [],
    lineups: {},
    events: [
      {
        status: "finished",
        event_date: "2025-01-01",
        home_team: "Club0",
        away_team: "Club1",
        home_score: 5,
        away_score: 0,
      },
    ],
    fixtures: teams
      .slice(0, 10)
      .map(({ id }) => ({ id, event: 15, team_h: id, team_a: id + 10, kickoff_time: "2027-01-01" })),
    bootstrap: {
      teams,
      events: [],
      elements: s.players.map((p) => ({
        id: p.id,
        team: p.team,
        element_type: p.pos,
        web_name: p.name,
        now_cost: 45,
        minutes: 900,
        starts: 10,
        goals_scored: 3,
      })),
    },
    legacy: Object.fromEntries(s.players.map((p) => [p.id, p.id / 5])),
  };
  s.players = project({ ...input, matchTeam: (a, b) => a === b });
  s.standard = await select(s.players);
  s.deadline = new Date(Date.now() + 600000).toISOString();
  s.updated = new Date().toISOString();
  const doc = { revision: s.revision, compressed: require("node:zlib").gzipSync(JSON.stringify(input)) };
  const { replay } = require("./alternatives");
  const forecast = replay(s, doc);
  assert.ok(forecast({ relativeAttack: true })[0].weekly[0].points < s.players[0].weekly[0].points);
  assert.throws(() => replay(s, { ...doc, revision: "other" }));
  const first = await record(dir, s, null, {}, async () => null);
  assert.match(first.alternatives.captaincy.error, /Missing matching/);
  assert.equal(first.alternatives.legacyBlend.preDeadline, true);
  const r = {
    participated: s.players.map((p) => p.id),
    actual: Object.fromEntries(s.players.map((p) => [p.id, 2])),
    score: 24,
  };
  const next = await record(dir, s, r, {}, async () => doc);
  assert.deepEqual(next.alternatives.legacyBlend, first.alternatives.legacyBlend);
  for (const name of ["captaincy", "relativeFixtures", "legacyBlend"])
    assert.equal(next.scores[name].score, 24);
  const file = path.join(dir, "alternatives", next.key + "-captaincy.json");
  const saved = JSON.parse(fs.readFileSync(file));
  assert.deepEqual(saved.pick.ids, s.standard.ids);
  fs.writeFileSync(file, JSON.stringify({ ...saved, generated: s.deadline }));
  const again = await record(dir, s, r, {}, async () => {
    throw Error("must reuse archive");
  });
  const summary = totals([again]);
  assert.equal(summary.retrospective.captaincy.weeks, 1);
  assert.equal(summary.prospective.captaincy, undefined);
  assert.equal(summary.prospective.relativeFixtures.ties, 1);
});

test("captaincy preserves bench order, considers vice fallback and ignores bench hauls", () => {
  const { captaincy } = require("./alternatives");
  const s = sample(15);
  for (const p of s.players) p.weekly[0] = { points: 1, play: 1 };
  s.players[0].weekly[0] = { points: 5, play: 0.6 };
  s.players[1].weekly[0].points = 6;
  s.players[14].weekly[0].points = 20;
  const ids = s.players.map((p) => p.id);
  const pick = captaincy({ ids }, s.players);
  assert.deepEqual([pick.captain, pick.vice], [1, 2]);
  assert.deepEqual(pick.ids, ids);
});
