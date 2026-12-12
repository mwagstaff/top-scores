"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { buildRatings, ratingIndex } = require("./bsd_ratings");
const { snapshotKey, createSnapshots } = require("./watchability_snapshots");
const { calculateWatchability } = require("./watchability");

const updated_at = "2026-12-06T11:00:00Z";
const now = Date.parse(updated_at);
const row = id => ({
  team: { id, name: "United" }, updated_at, as_of: updated_at.slice(0, 10),
  global_rating_status: "ok", global_rating: 1800, global_rank: id,
});
const missing = { ...row(3), global_rating_status: "too_few_matches", global_rating: null, global_rank: null };

test("BSD uses provider rank for rounded ties, IDs for namesakes and keeps unranked home associations", () => {
  const { teams } = buildRatings([row(2), missing, row(1)], [{ _id: "3", country: "Scotland" }], now);
  assert.deepEqual(teams.map(t => t.BsdId), ["1", "2", "3"]);
  const lookup = ratingIndex(teams);
  assert.equal(lookup("alias", 1).Rank, 1);
  assert.equal(lookup("United", 3).Country, "SCO");
  assert.equal(lookup("United", 3).Elo, null);
  assert.equal(lookup("United"), null);
  assert.equal(ratingIndex([teams[0]])("United", 999), null);
});

test("BSD can finish writing a snapshot one second later, regardless of feed order", () => {
  const first = { ...row(1), updated_at: "2026-12-09T22:05:29Z", as_of: "2026-12-10" };
  const viking = { ...first, team: { id: 2076, name: "Viking FK" }, global_rank: 2,
    updated_at: "2026-12-09T22:05:30Z" };
  const unranked = { ...missing, updated_at: viking.updated_at, as_of: first.as_of };
  for (const rows of [[first, viking, unranked], [unranked, viking, first]]) {
    const result = buildRatings(rows, [], Date.parse(viking.updated_at));
    assert.equal(result.updated, viking.updated_at);
    assert.deepEqual(result.teams.map(t => t.BsdId), ["1", "2076"]);
    assert.deepEqual(result.staleUnranked, []);
  }
});

test("accept exactly 24 hours, enforce both age and spread, and use the newest ranked timestamp", () => {
  const old = { ...row(2), updated_at: new Date(now - 86400000).toISOString() };
  const ahead = { ...row(1), updated_at: new Date(now + 1).toISOString() };
  assert.equal(buildRatings([old, row(1)], [], now).updated, updated_at);
  assert.throws(() => buildRatings([old, ahead], [], now), /conflicts with ranked snapshot/);
  assert.throws(() => buildRatings([old, row(1)], [], now + 1), /stale updated_at/);
  assert.throws(() => buildRatings([row(1)], [], now - 300001), /future/);
  assert.throws(() => buildRatings([row(1), { ...old, as_of: "2026-12-04" }], [], now), /as_of/);
});

test("BATE and Nürnberg share BSD rank 350 across refreshes but receive distinct display ranks", () => {
  const fresh = "2026-12-10T14:05:33Z";
  const club = (id, name, global_rank, global_rating, stamp = fresh) => ({
    ...row(id), team: { id, name }, global_rank, global_rating, updated_at: stamp, as_of: "2026-12-10",
  });
  const rows = Array.from({ length: 349 }, (_, i) => club(5000 + i, "Club", i + 1, 2000 - i));
  rows.push(club(1287, "1. FC Nürnberg", 350, 1464.3),
    club(3902, "BATE Borisov", 350, 1465.3, "2026-12-10T12:05:34Z"),
    club(4, "Bursaspor", 351, 1463.7));
  const { teams, updated } = buildRatings(rows, [], Date.parse(fresh));
  assert.equal(updated, fresh);
  assert.deepEqual(teams.slice(349).map(t => [t.BsdId, t.Rank, t.BsdRank]), [
    ["3902", 350, 350], ["1287", 351, 350], ["4", 352, 351],
  ]);
  assert.equal(rows[349].global_rank, 350);
});

test("fill rank gaps and absent ranks deterministically, preserving provider order for rounded ties", () => {
  const rows = [{ ...row(2), global_rank: 4 }, { ...row(1), global_rank: 4 },
    { ...row(5), global_rank: 1 }, { ...row(6), global_rank: null, global_rating: 1700 }, missing];
  for (const input of [rows, [...rows].reverse()]) {
    const { teams } = buildRatings(input, [{ _id: "3", country: "Scotland" }], now);
    assert.deepEqual(teams.map(t => [t.BsdId, t.Rank, t.BsdRank]), [
      ["5", 1, 1], ["1", 2, 4], ["2", 3, 4], ["6", 4, null], ["3", null, null],
    ]);
  }
});

test("reject contradictory provider ranks even across a missing rank", () => {
  assert.throws(() => buildRatings([{ ...row(1), global_rating: 1600 },
    { ...row(3), global_rank: null, global_rating: 1700 }, row(2)], [], now), /global_rank/);
});

test("bad snapshots fail before publication", () => {
  for (const bad of [row(1), { ...row(2), updated_at: "other" },
    { ...row(2), global_rating: null }, { ...missing, global_rating_status: undefined }]) {
    assert.throws(() => buildRatings([row(1), bad], [], now));
  }
  assert.throws(() => buildRatings([{ ...row(1), updated_at: "invalid" }], [], now), /invalid, future or stale updated_at/);
  assert.throws(() => buildRatings([row(1)], [], now + 86400001));
});

test("only BSD strengths are compressed for watchability", () => {
  const original = calculateWatchability({ homeElo: 2000, awayElo: 1400 });
  const adjusted = calculateWatchability({ homeElo: 2000, awayElo: 1400, bsdRatings: true });
  assert.deepEqual(adjusted, calculateWatchability({ homeElo: 1950, awayElo: 1475 }));
  assert.notDeepEqual(original, adjusted);
});

test("pre-match snapshots survive restart, skip unchanged or started games and isolate reschedules", async () => {
  const fixture = { match_details_id: "42", date: "2026-12-06", time: "12:00", tv_channels: ["TV"] };
  const writes = [], cache = new Map();
  const options = {
    cache, kickoff: () => now + 3600000, started: () => false, score: () => ({ stars: 4 }),
    save: async (_, rows) => writes.push(...rows),
    read: async () => writes.map(r => ({ _id: r.id, payload: r.payload })),
  };
  const first = createSnapshots(options);
  await first.refresh([fixture], now);
  await first.refresh([fixture], now);
  await first.refresh([{ ...fixture, time: "13:00" }], now + 3600000);
  assert.equal(writes.length, 1);
  await createSnapshots(options).restore([fixture]);
  assert.equal(cache.get(snapshotKey(fixture)).stars, 4);
  assert.equal(cache.has(snapshotKey({ ...fixture, time: "13:00" })), false);
});

test("older Suwon row before ranked clubs does not set the publication timestamp", () => {
  const stale = { ...missing, team: { id: 5136, name: "Suwon FC" },
    global_rating_status: "not_linked", updated_at: "2026-12-06T08:05:20Z" };
  const { teams, updated, staleUnranked } = buildRatings([stale, row(1)], [], now);
  assert.equal(updated, updated_at);
  assert.deepEqual(teams.map(t => t.BsdId), ["1"]);
  assert.deepEqual(staleUnranked, [{ id: 5136, name: "Suwon FC", status: "not_linked", updated_at: stale.updated_at }]);
});

test("older unranked home associations keep their own date and no points across midnight", () => {
  const older = { ...missing, as_of: "2026-12-04", updated_at: "2026-12-04T08:00:00Z" };
  const { teams } = buildRatings([row(1), older], [{ _id: "3", country: "Scotland" }], now);
  assert.equal(teams[1].From, older.as_of);
  assert.equal(teams[1].Elo, null);
  assert.equal(teams[1].Rank, null);
});

test("reject mixed ranked snapshots and malformed unranked rows with team and field diagnostics", () => {
  for (const [bad, field] of [
    [{ ...row(2), updated_at: "2026-12-05T10:00:00Z" }, "updated_at"],
    [{ ...row(2), as_of: "2026-12-05" }, "as_of"],
    [{ ...missing, updated_at: "2026-12-06T11:01:00Z" }, "updated_at"],
    [{ ...missing, updated_at: null }, "updated_at"],
    [{ ...missing, global_rank: 2 }, "global_rank"],
    [{ ...missing, global_rating: 1500 }, "global_rating"],
    [row(1), "duplicate team.id"], [{ ...row(3), global_rank: 0 }, "global_rank"],
  ]) {
    assert.throws(() => buildRatings([row(1), bad], [], now), error =>
      error.message.includes(String(bad.team.id)) && error.message.includes("United") && error.message.includes(field));
  }
  assert.throws(() => buildRatings([missing], [], now), /No globally ranked/);
});

test("BATE keeps its rating and raw rank while Brno gets the next display rank, including across midnight", () => {
  const bate = { ...row(3902), global_rating: 1465.3, global_rank: 350 };
  for (const stamp of ["2026-12-06T18:05:36Z", "2026-12-07T00:05:36Z"]) {
    const brno = { ...row(2557), global_rating: 1465.2, global_rank: 349,
      updated_at: stamp, as_of: stamp.slice(0, 10) };
    const kalmar = { ...brno, team: { id: 7, name: "Kalmar" }, global_rating: 1464.5, global_rank: 350 };
    for (const rows of [[bate, brno, kalmar], [kalmar, brno, bate]]) {
      const result = buildRatings(rows, [], Date.parse(stamp));
      assert.equal(result.updated, stamp);
      assert.deepEqual(result.teams.map(t => [t.BsdId, t.Elo, t.Rank, t.BsdRank]), [
        ["3902", 1465.3, 1, 350], ["2557", 1465.2, 2, 349], ["7", 1464.5, 3, 350],
      ]);
      assert.deepEqual(result.olderRanked, [{ id: 3902, name: "United", updated_at, global_rank: 350 }]);
    }
  }
});

test("older positions cannot break ties or mask current conflicts within the one-second write window", () => {
  const older = { ...row(1), updated_at: "2026-12-06T10:00:00Z" };
  const current = row(2);
  assert.deepEqual(buildRatings([older, current], [], now).teams.map(t => t.BsdId), ["2", "1"]);
  const earlier = { ...row(3), updated_at: "2026-12-06T10:59:59Z", global_rating: 1900 };
  assert.throws(() => buildRatings([earlier, older, current], [], now), /global_rank/);
  assert.throws(() => buildRatings([{ ...earlier, as_of: "2026-12-05" }, current], [], now), /as_of/);
  for (const as_of of ["2026-12-07", "2026-12-04", "2026-02-30"]) {
    assert.throws(() => buildRatings([{ ...older, as_of }, current], [], now), /as_of/);
  }
  assert.throws(() => buildRatings([{ ...older, global_rank: -1 }, current], [], now), /global_rank/);
  assert.throws(() => buildRatings([{ ...older, global_rating: null }, current], [], now), /global_rating/);
});
