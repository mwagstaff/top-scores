const test = require("node:test");
const assert = require("node:assert/strict");

const {
  __private: {
    buildTeamRankingsUniverseSignature,
    buildTeamRankingsResponseCacheKey,
  },
} = require("./server");

function buildDataset(items, updatedAt) {
  return {
    items,
    updated_at: updatedAt,
    source: "test",
  };
}

test("team rankings universe signature ignores match timestamp churn", () => {
  const matchesA = [
    {
      league: "Premier League",
      home_team: "Arsenal",
      away_team: "Chelsea",
      date: "2026-04-18",
      time: "15:00",
    },
    {
      league: "Premier League",
      home_team: "Liverpool",
      away_team: "Everton",
      date: "2026-04-18",
      time: "17:30",
    },
  ];
  const matchesB = [
    {
      league: "Premier League",
      home_team: "Arsenal",
      away_team: "Chelsea",
      date: "2026-04-18",
      time: "15:00",
      home_score: 1,
      away_score: 0,
    },
    {
      league: "Premier League",
      home_team: "Liverpool",
      away_team: "Everton",
      date: "2026-04-18",
      time: "17:30",
      match_time: "12'",
    },
  ];

  assert.deepEqual(
    buildTeamRankingsUniverseSignature(matchesA, null),
    buildTeamRankingsUniverseSignature(matchesB, null)
  );
});

test("team rankings cache key stays stable when only merged timestamps change", () => {
  const mergedA = buildDataset(
    [
      { league: "Premier League", home_team: "Arsenal", away_team: "Chelsea" },
      { league: "Premier League", home_team: "Liverpool", away_team: "Everton" },
    ],
    "2026-04-18T00:00:00.000Z"
  );
  const mergedB = buildDataset(
    [
      { league: "Premier League", home_team: "Arsenal", away_team: "Chelsea", home_score: 1 },
      { league: "Premier League", home_team: "Liverpool", away_team: "Everton", match_time: "20'" },
    ],
    "2026-04-18T00:00:30.000Z"
  );
  const teamDataset = buildDataset([{ Club: "Arsenal", Rank: 1, Elo: 2000 }], "2026-04-18T00:00:00.000Z");

  const keyA = buildTeamRankingsResponseCacheKey({
    source: "merged",
    type: "club",
    leagueFilter: null,
    mergedDataset: mergedA,
    clubEloDataset: teamDataset,
    footballDatabaseDataset: teamDataset,
    nationalEloDataset: teamDataset,
  });
  const keyB = buildTeamRankingsResponseCacheKey({
    source: "merged",
    type: "club",
    leagueFilter: null,
    mergedDataset: mergedB,
    clubEloDataset: teamDataset,
    footballDatabaseDataset: teamDataset,
    nationalEloDataset: teamDataset,
  });

  assert.equal(keyA, keyB);
});

test("team rankings cache key changes when league-specific team universe changes", () => {
  const mergedA = buildDataset(
    [
      { league: "Premier League", home_team: "Arsenal", away_team: "Chelsea" },
      { league: "Championship", home_team: "Leeds United", away_team: "Southampton" },
    ],
    "2026-04-18T00:00:00.000Z"
  );
  const mergedB = buildDataset(
    [
      { league: "Premier League", home_team: "Arsenal", away_team: "Chelsea" },
      { league: "Premier League", home_team: "Liverpool", away_team: "Everton" },
      { league: "Championship", home_team: "Leeds United", away_team: "Southampton" },
    ],
    "2026-04-18T00:00:30.000Z"
  );
  const teamDataset = buildDataset([{ Club: "Arsenal", Rank: 1, Elo: 2000 }], "2026-04-18T00:00:00.000Z");

  const keyA = buildTeamRankingsResponseCacheKey({
    source: "merged",
    type: "club",
    leagueFilter: "Premier League",
    mergedDataset: mergedA,
    clubEloDataset: teamDataset,
    footballDatabaseDataset: teamDataset,
    nationalEloDataset: teamDataset,
  });
  const keyB = buildTeamRankingsResponseCacheKey({
    source: "merged",
    type: "club",
    leagueFilter: "Premier League",
    mergedDataset: mergedB,
    clubEloDataset: teamDataset,
    footballDatabaseDataset: teamDataset,
    nationalEloDataset: teamDataset,
  });

  assert.notEqual(keyA, keyB);
});

test("a corrected BSD ID invalidates rankings even when the displayed names stay unchanged", () => {
  const match = { home_team: "Celtic", home_team_id: "228", away_team: "Rangers" };
  assert.notDeepEqual(buildTeamRankingsUniverseSignature([match]),
    buildTeamRankingsUniverseSignature([{ ...match, home_team_id: "132" }]));
});

test("Monaco club and country remain distinct, including league-filtered queries", async () => {
  const { buildRankedTeamsForSource } = require("./server").__private;
  const matches = [
    { league: "Ligue 1", home_team: "Monaco", home_team_id: "101", away_team: "Nice" },
    { league: "Friendly", home_team: "Monaco", home_team_id: "999", away_team: "England" },
  ];
  const clubs = [{ BsdId: "101", Club: "Monaco", Elo: 1810, Rank: 32 }];
  const national = [{ Team: "Monaco", Elo: 903 }];
  const lookup = async league => (await buildRankedTeamsForSource(matches, clubs, [], national, "clubelo", league))
    .filter(t => t.Name === "Monaco").map(t => [t.Type, t.Points]);
  assert.deepEqual(await lookup("Ligue 1"), [["club", 1810]]);
  assert.deepEqual(await lookup(null), [["club", 1810], ["national", 903]]);
});

test("configured rivalries use either fixture order and never override a conflicting ID by name", () => {
  const { watchabilityRivalryForMatch: find } = require("./server").__private;
  const { rivalries, featured_clubs } = require("./watchability_config.json");
  assert.equal(Object.keys(featured_clubs).length, 32);
  for (const r of rivalries) {
    assert.ok(["iconic", "major", "significant"].includes(r.tier));
    assert.equal(find({ home_team_id: String(r.ids[1]), away_team_id: r.ids[0] }), r);
  }
  const names = { home_team: "Lazio", away_team: "Roma" };
  assert.equal(find(names).tier, "major");
  assert.equal(find({ ...names, home_team_id: "999" }), null);
});
