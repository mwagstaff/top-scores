"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const { historyRows } = require("./bsd_player_performance");

function service(bsd, mongo) {
  const module = { exports: {} };
  vm.runInNewContext(fs.readFileSync(require.resolve("./bsd_player_performance"), "utf8"), {
    module, Date, console,
    require: name => name === "./bsd_client" ? bsd : name === "./mongo_client" ? mongo : require(name),
  });
  return module.exports;
}

test("opening an uncached completed lineup fetches once and stores match stats", async () => {
  let calls = 0;
  const saved = [];
  const api = service({ getEventPlayerStats: async id => {
    calls++;
    await new Promise(resolve => setTimeout(resolve, 5));
    return { event_id: id, player_stats: [{ player_id: 803, rating: 7.2, minutes_played: 90 }] };
  } }, {
    getBsdRecords: async collection => collection === "bsd_events" ? [{ status: "finished" }] : [],
    upsertBsdRecord: async (...args) => saved.push(args),
  });
  const [a, b] = await Promise.all([api.getMatchPerformance("209598"), api.getMatchPerformance("209598")]);
  assert.equal(calls, 1);
  assert.equal(saved[0][0], "bsd_player_stats");
  assert.equal(a.players[0].stats.rating, 7.2);
  assert.equal(b.players[0].player_id, "803");
});

test("cached stats are returned without upstream work and upcoming matches do not fetch", async () => {
  const api = service({ getEventPlayerStats() { throw new Error("must not fetch"); } }, {
    getBsdRecords: async (collection, query) => collection === "bsd_events"
      ? [{ status: query._id === "upcoming" ? "notstarted" : "finished" }]
      : [{ updated_at: new Date().toISOString(), payload: { player_stats: [] } }],
  });
  assert.equal((await api.getMatchPerformance("finished")).players.length, 0);
  assert.equal((await api.getMatchPerformance("upcoming")).players.length, 0);
});

test("history joins event IDs, keeps unrated appearances, excludes unused subs and sorts by kickoff", () => {
  const stats = [
    { event_id: 1, team_id: 20, minutes_played: 90, rating: null },
    { event_id: 2, team_id: 20, minutes_played: 90, rating: 8.1 },
    { event_id: 3, team_id: 20, minutes_played: 0, rating: null },
    { event_id: 4, team_id: 20, minutes_played: 20, rating: 6.2 },
  ];
  const events = [1, 2, 3].map(id => ({ id, status: "finished", event_date: `2026-10-0${id}T12:00:00Z`,
    home_team_id: id === 2 ? 13 : 20, away_team_id: id === 2 ? 20 : 13, home_team: "Home", away_team: "Away", home_score: 1, away_score: 2 }));
  const rows = historyRows(stats, events);
  assert.deepEqual(rows.map(row => row.event_id), ["2", "1"]);
  assert.equal(rows[0].is_home, false);
  assert.equal(rows[0].stats.rating, 8.1);
  assert.equal(rows[1].stats.rating, null);
  assert.equal(rows[0].home_score, 1);
});

test("history uses cached fixtures and stores the result for subsequent profile opens", async () => {
  const saved = [];
  const api = service({
    getPlayerStats: async () => [{ event_id: 1, player_id: 803, team_id: 20, minutes_played: 90, rating: 7 }],
    getEvent: async () => { throw new Error("should use cached event"); },
  }, {
    getBsdRecords: async collection => collection === "bsd_events" ? [{ payload: {
      id: 1, status: "finished", event_date: "2026-10-17T12:00:00Z", home_team_id: 20,
      home_team: "Everton", away_team: "Chelsea", home_score: 1, away_score: 2,
    } }] : [],
    upsertBsdRecord: async (...args) => saved.push(args),
  });
  const payload = await api.getPlayerPerformance("803");
  assert.equal(payload.matches[0].home_team, "Everton");
  assert.equal(payload.matches[0].match.match_details_id, "1");
  assert.equal(saved[0][0], "bsd_player_history");
});

test("cached history only links matches currently available in the details store", async () => {
  let available = true;
  const api = service({ getPlayerStats() { throw new Error("history is cached"); } }, {
    getBsdRecords: async collection => collection === "bsd_player_history"
      ? [{ updated_at: new Date().toISOString(), payload: { matches: [{ event_id: "1" }, { event_id: "2" }] } }]
      : collection === "bsd_events" && available ? [{ payload: {
        id: 1, status: "finished", event_date: "2026-10-17T12:00:00Z",
        home_team: "Everton", away_team: "Chelsea", home_score: 0, away_score: 2,
      } }] : [],
  });
  const first = await api.getPlayerPerformance("803");
  assert.equal(first.matches[0].match.match_details_id, "1");
  assert.equal(first.matches[0].match.home_score, 0);
  assert.equal(first.matches[1].match, null);
  available = false;
  const second = await api.getPlayerPerformance("803");
  assert.equal(second.matches[0].match, null);
});

const { liveMatchPlayers, currentFixturePlayerStats, livePlayerElement } = require("./server").__private;

test("live involvement requires a confirmed squad place or a performance record", () => {
  const match = { home_team: "Arsenal", home_team_id: "1" };
  const lineups = { home: { players: [{ id: 10, name: "A. Player" }], substitutes: [{ id: 11, name: "B. Player" }] } };
  const stats = [{ player_id: "10", team_id: 1, minutes_played: 32 }];
  const players = liveMatchPlayers(match, { lineup_status: "confirmed", lineups }, stats);
  assert.equal(players.size, 2);
  assert.equal(players.get("10").row.minutes_played, 32);
  assert.equal(players.get("11").team, "Arsenal");
  assert.deepEqual([...liveMatchPlayers(match, { lineup_status: "predicted", lineups }, stats).keys()], ["10"]);
});

test("live substitution uses the outgoing BSD identity and preserves added time", () => {
  const players = liveMatchPlayers({}, null, [{ player_id: 10 }, { player_id: 11 }], [
    { type: "substitution", player_out_id: "10", player_in_id: 11, minute: 90, added_time: 3 },
  ]);
  assert.equal(players.get("10").offMinute, "90+3'");
  assert.equal(players.get("11").offMinute, undefined);
});

test("scorer incidents identify the player when a live lineup and stats are missing", () => {
  const match = { away_team: "Chelsea",
    away_goal_scorers: [{ id_player: "14", player: "J. Smith", goal_times: ["5", "10"], own_goal_times: ["33"] }],
    away_assists: [{ player: "J. Smith", assist_times: ["50"] }] };
  const player = liveMatchPlayers(match, null, []).get("14");
  assert.deepEqual(player.row, { goals: 2, goal_assist: 1 });
  assert.equal(player.team, "Chelsea");
});

test("FPL identity rejects conflicting initials and ambiguous abbreviated names", () => {
  const john = { first_name: "John", second_name: "Smith" };
  assert.equal(livePlayerElement("J. Smith", [john]), john);
  assert.equal(livePlayerElement("B. Smith", [john]), null);
  assert.equal(livePlayerElement("J. Smith", [john, { first_name: "James", second_name: "Smith" }]), null);
});

test("live player points and stats use just the current fixture in a double gameweek", () => {
  const kickoff = "2026-11-29T14:00:00Z";
  const match = { kickoff_at: kickoff, home_team: "Arsenal", away_team: "Chelsea" };
  const element = { id: 42, team: 1 };
  const fixture = { id: 1, event: 12, team_h: 1, team_a: 2, kickoff_time: kickoff };
  const live = { id: 42, stats: { total_points: 9 }, explain: [
    { fixture: 2, stats: [{ identifier: "goals_scored", points: 5, value: 1 }] },
    { fixture: 1, stats: [{ identifier: "minutes", points: 1, value: 37 }, { identifier: "assists", points: 3, value: 1 }] },
  ] };
  const context = { fixtures: [fixture, { ...fixture, id: 2, kickoff_time: "2026-11-26T14:00:00Z" }],
    teams: [{ id: 1, name: "Arsenal" }, { id: 2, name: "Chelsea" }], gameweek: 12, live: { elements: [live] } };
  const result = currentFixturePlayerStats(match, { minutes_played: 38, goals: 0 }, element, context);
  assert.equal(result.fpl_fixture_id, 1);
  assert.equal(result.fpl_points, 4);
  assert.equal(result.stats.minutes_played, 38);
  assert.equal(result.stats.goal_assist, 1);
  assert.equal(result.stats.goals, 0);
  live.explain = [];
  assert.equal(currentFixturePlayerStats(match, null, element, context).fpl_points, null);
  context.fixtures.pop();
  live.stats.total_points = 0;
  assert.equal(currentFixturePlayerStats(match, null, element, context).fpl_points, 0);
  assert.equal(currentFixturePlayerStats({ ...match, away_team: "Everton" }, null, element, context).fpl_points, null);
});

test("previous FPL appearance skips an unused substitute and an unfinished fixture", () => {
  const { previousFantasyAppearance } = require("./server").__private;
  const teams = [{ id: 1, name: "Arsenal" }, { id: 2, name: "Chelsea" }];
  const fixtures = [1, 2, 3].map(id => ({ id, team_h: 1, team_a: 2, kickoff_time: '2026-11-0' + id + 'T12:00:00Z' }));
  const matches = fixtures.map(f => ({ match_details_id: String(f.id), home_team: "Arsenal", away_team: "Chelsea",
    kickoff_at: f.kickoff_time, score_status: f.id === 3 ? "HT" : "FT" }));
  const history = fixtures.map(f => ({ fixture: f.id, kickoff_time: f.kickoff_time, minutes: f.id === 2 ? 0 : 62, total_points: 0, goals_scored: 0 }));
  const result = previousFantasyAppearance(matches, history, fixtures, teams);
  assert.equal(result.fpl_fixture_id, 1);
  assert.equal(result.match.match_details_id, "1");
  assert.equal(result.stats.minutes_played, 62);
  assert.equal(result.fpl_points, 0);
});

test("previous appearance selects a newer cup game and merges stats only for the same fixture", () => {
  const { latestPlayerAppearance } = require("./server").__private;
  const fpl = { match: { match_details_id: "1", kickoff_at: "2026-11-22T12:00:00Z" }, stats: { minutes_played: 89, goals: 1 }, fpl_points: 6 };
  const cup = { match: { match_details_id: "2", kickoff_at: "2026-11-25T12:00:00Z" }, stats: { minutes_played: 41 }, fpl_points: null };
  assert.equal(latestPlayerAppearance(cup, fpl), cup);
  assert.equal(latestPlayerAppearance(null, fpl), fpl);
  assert.deepEqual(latestPlayerAppearance({ match: fpl.match, stats: { minutes_played: 90, goals: null } }, fpl),
    { match: fpl.match, stats: { minutes_played: 90, goals: 1 }, fpl_points: 6 });
});
