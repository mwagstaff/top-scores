const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const {
  __private: {
    normalizeTeamShortNameEntry,
    knownTeamLogoNameCandidates,
    extractTeamShortNameEntriesFromMatch,
    buildTeamShortNamesPayloadFromMaps,
    buildPersistedTeamShortNamesDataset,
    restoreScrapedTeamShortNamesFromDataset,
    buildResolvedTeamShortNameLookup,
    applyTeamShortNamesToApiValue,
    collectTeamShortNameScrapeCandidates,
  },
} = require("./server");

test("cold short names load independently while the operational bootstrap is stalled", async () => {
  const source = fs.readFileSync(require.resolve("./server"), "utf8");
  const start = source.indexOf("async function ensureTeamShortNamesCacheReady()");
  const end = source.indexOf("\nfunction resolveManualMappingCandidates", start);
  assert.ok(start >= 0 && end > start);
  let reads = 0;
  const context = {
    scrapedTeamShortNamesByKey: new Map(),
    scrapedTeamShortNamesLastUpdated: null,
    operationalBootstrapPromise: new Promise(() => {}),
    OP_DATASET_TEAM_SHORT_NAMES: "team_short_names",
    loadTeamShortNameOverrides() {},
    async loadOperationalDatasetSafe(name) {
      assert.equal(name, "team_short_names");
      reads += 1;
      return {
        payload: buildPersistedTeamShortNamesDataset(
          new Map([["manchester city", normalizeTeamShortNameEntry("Manchester City", "Man City")]]),
          "2026-10-20T17:46:00.000Z"
        ),
      };
    },
    restoreScrapedTeamShortNamesFromDataset,
  };
  vm.runInNewContext(source.slice(start, end), context);
  let completed = false;
  const pending = context.ensureTeamShortNamesCacheReady().then(() => { completed = true; });
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(completed, true, "short names must not await the full startup cache");
  await pending;
  assert.equal(context.scrapedTeamShortNamesByKey.get("manchester city").short_name, "Man City");
  await context.ensureTeamShortNamesCacheReady();
  assert.equal(reads, 1, "warm requests should use the cached names");
});

test("extractTeamShortNameEntriesFromMatch returns per-side short name mappings", () => {
  const entries = extractTeamShortNameEntriesFromMatch({
    home_team: "Paris Saint-Germain",
    home_short_name: "Paris SG",
    away_team: "Manchester City",
    away_short_name: "Man City",
    details_url: "https://www.bbc.co.uk/sport/football/live/c1234567890",
  });

  assert.equal(entries.length, 2);
  assert.deepEqual(
    entries.map((entry) => [entry.name, entry.short_name]),
    [
      ["Paris Saint-Germain", "Paris SG"],
      ["Manchester City", "Man City"],
    ]
  );
});

test("buildTeamShortNamesPayloadFromMaps prefers override values over scraped ones", () => {
  const scraped = new Map();
  const override = new Map();
  const scrapedEntry = normalizeTeamShortNameEntry("Paris Saint-Germain", "Paris SG", {
    updated_at: "2026-04-10T10:00:00.000Z",
    source: "scraped",
  });
  const overrideEntry = normalizeTeamShortNameEntry("Paris Saint-Germain", "Paris", {
    updated_at: "2026-04-11T10:00:00.000Z",
    source: "filesystem_override",
  });

  scraped.set(scrapedEntry.key, scrapedEntry);
  override.set(overrideEntry.key, overrideEntry);

  const payload = buildTeamShortNamesPayloadFromMaps(scraped, override);
  assert.equal(payload.short_names["Paris Saint-Germain"], "Paris");
});

test("knownTeamLogoNameCandidates expands between long and short team names", () => {
  const overrides = new Map();
  const bosnia = normalizeTeamShortNameEntry("Bosnia-Herzegovina", "Bosnia", {
    updated_at: "2026-04-15T10:00:00.000Z",
    source: "test",
  });
  overrides.set(bosnia.key, bosnia);
  const lookup = buildResolvedTeamShortNameLookup(new Map(), overrides);

  assert.deepEqual(knownTeamLogoNameCandidates("Bosnia-Herzegovina", lookup), [
    "Bosnia-Herzegovina",
    "Bosnia",
  ]);
  assert.deepEqual(knownTeamLogoNameCandidates("Bosnia", lookup), [
    "Bosnia",
    "Bosnia-Herzegovina",
  ]);
});

test("collectTeamShortNameScrapeCandidates only returns BBC matches with unknown teams", () => {
  const knownKeys = new Set(["arsenal"]);
  const candidates = collectTeamShortNameScrapeCandidates(
    [
      {
        home_team: "Arsenal",
        away_team: "Paris Saint-Germain",
        details_url: "https://www.bbc.co.uk/sport/football/live/c111",
        date: "2026-04-14",
        time: "20:00",
      },
      {
        home_team: "Arsenal",
        away_team: "Manchester City",
        details_url: "https://www.bbc.co.uk/sport/football/live/c222",
        date: "2026-04-14",
        time: "19:45",
      },
      {
        home_team: "Paris Saint-Germain",
        away_team: "Manchester City",
        details_url: "https://www.bbc.co.uk/sport/football/live/c333",
        date: "2026-04-14",
        time: "20:15",
      },
    ],
    knownKeys
  );

  assert.deepEqual(
    candidates.map((candidate) => ({
      details_url: candidate.details_url,
      missing_team_names: candidate.missing_team_names,
      missing_count: candidate.missing_count,
    })),
    [
      {
        details_url: "https://www.bbc.co.uk/sport/football/live/c333",
        missing_team_names: ["Paris Saint-Germain", "Manchester City"],
        missing_count: 2,
      },
      {
        details_url: "https://www.bbc.co.uk/sport/football/live/c222",
        missing_team_names: ["Manchester City"],
        missing_count: 1,
      },
      {
        details_url: "https://www.bbc.co.uk/sport/football/live/c111",
        missing_team_names: ["Paris Saint-Germain"],
        missing_count: 1,
      },
    ]
  );
});

test("persisted team short names dataset restores scraped entries for Redis hydration", () => {
  const scraped = new Map();
  const paris = normalizeTeamShortNameEntry("Paris Saint-Germain", "Paris SG", {
    updated_at: "2026-04-10T10:00:00.000Z",
    source: "scraped",
    details_url: "https://www.bbc.co.uk/sport/football/live/c111",
  });
  const city = normalizeTeamShortNameEntry("Manchester City", "Man City", {
    updated_at: "2026-04-10T11:00:00.000Z",
    source: "scraped",
    details_url: "https://www.bbc.co.uk/sport/football/live/c222",
  });
  scraped.set(paris.key, paris);
  scraped.set(city.key, city);

  const dataset = buildPersistedTeamShortNamesDataset(
    scraped,
    "2026-04-10T12:00:00.000Z"
  );
  const restored = restoreScrapedTeamShortNamesFromDataset(dataset, {
    source: "redis_operational_dataset",
  });

  assert.equal(restored.updated_at, "2026-04-10T12:00:00.000Z");
  assert.equal(restored.map.size, 2);
  assert.equal(restored.map.get("paris saint germain").short_name, "Paris SG");
  assert.equal(restored.map.get("manchester city").short_name, "Man City");
});

test("applyTeamShortNamesToApiValue adds nested snake and camel short-name fields only", () => {
  const scraped = new Map();
  const overrides = new Map();
  const paris = normalizeTeamShortNameEntry("Paris Saint-Germain", "Paris SG");
  const city = normalizeTeamShortNameEntry("Manchester City", "Man City");
  const override = normalizeTeamShortNameEntry("Paris Saint-Germain", "Paris");
  scraped.set(paris.key, paris);
  scraped.set(city.key, city);
  overrides.set(override.key, override);

  const lookup = buildResolvedTeamShortNameLookup(scraped, overrides);
  const payload = {
    home_team: "Paris Saint-Germain",
    away_team: "Manchester City",
    notes: "Paris Saint-Germain should stay untouched in arbitrary text",
    matches: [
      {
        homeTeam: "Paris Saint-Germain",
        awayTeam: "Manchester City",
        team_lineups: {
          home: { team: "Paris Saint-Germain" },
          away: { team: "Manchester City" },
        },
      },
    ],
    foregroundStart: {
      contentState: {
        matches: [
          {
            homeTeam: "Paris Saint-Germain",
            awayTeam: "Manchester City",
          },
        ],
      },
    },
  };

  const transformed = applyTeamShortNamesToApiValue(payload, lookup);

  assert.equal(transformed.home_team, "Paris Saint-Germain");
  assert.equal(transformed.away_team, "Manchester City");
  assert.equal(transformed.home_short_name, "Paris");
  assert.equal(transformed.away_short_name, "Man City");
  assert.equal(
    transformed.notes,
    "Paris Saint-Germain should stay untouched in arbitrary text"
  );
  assert.equal(transformed.matches[0].homeTeam, "Paris Saint-Germain");
  assert.equal(transformed.matches[0].awayTeam, "Manchester City");
  assert.equal(transformed.matches[0].homeShortName, "Paris");
  assert.equal(transformed.matches[0].awayShortName, "Man City");
  assert.equal(transformed.matches[0].team_lineups.home.team, "Paris Saint-Germain");
  assert.equal(transformed.matches[0].team_lineups.away.team, "Manchester City");
  assert.equal(
    transformed.foregroundStart.contentState.matches[0].homeTeam,
    "Paris Saint-Germain"
  );
  assert.equal(
    transformed.foregroundStart.contentState.matches[0].homeShortName,
    "Paris"
  );
});

test("applyTeamShortNamesToApiValue normalizes readable provider short names", () => {
  const transformed = applyTeamShortNamesToApiValue({
    home_team: "Manchester United",
    home_short_name: "Man U",
    away_team: "Manchester City",
    away_short_name: "Man City",
  }, new Map());

  assert.equal(transformed.home_short_name, "Man Utd");
  assert.equal(transformed.away_short_name, "Man City");
});

test("applyTeamShortNamesToApiValue rejects team codes but permits a genuine initialism", () => {
  const transformed = applyTeamShortNamesToApiValue({
    matches: [
      {
        home_team: "Bournemouth",
        home_short_name: "BOU",
        away_team: "Brentford",
        away_short_name: "BRE",
      },
      {
        home_team: "AEK Athens",
        home_short_name: "AEK",
        away_team: "Manchester United",
        away_short_name: "MUN",
      },
    ],
  }, new Map());

  assert.equal(transformed.matches[0].home_short_name, undefined);
  assert.equal(transformed.matches[0].away_short_name, undefined);
  assert.equal(transformed.matches[1].home_short_name, "AEK");
  assert.equal(transformed.matches[1].away_short_name, undefined);
});

test("applyTeamShortNamesToApiValue adds Bolton short name from cache data", () => {
  const scraped = new Map();
  const bolton = normalizeTeamShortNameEntry("Bolton Wanderers", "Bolton");
  scraped.set(bolton.key, bolton);

  const lookup = buildResolvedTeamShortNameLookup(scraped, new Map());
  const transformed = applyTeamShortNamesToApiValue(
    {
      date: "2026-04-14",
      time: "19:45",
      league: "League One",
      home_team: "Bolton Wanderers",
      away_team: "Stevenage",
      tv_channels: ["Sky Sports+"],
      match_details_id: "ckgwd8x7yrlt",
      has_bsd_source: true,
    },
    lookup
  );

  assert.equal(transformed.home_team, "Bolton Wanderers");
  assert.equal(transformed.home_short_name, "Bolton");
  assert.equal(transformed.away_team, "Stevenage");
  assert.equal(transformed.away_short_name, undefined);
});

test("fixture presentation supplies the configured QPR name without a provider short name", () => {
  const { short_names } = require("./team_short_names.json");
  const fullName = "Queens Park Rangers";
  const entry = normalizeTeamShortNameEntry(fullName, short_names[fullName], { source: "filesystem_override" });
  assert.ok(entry);
  const lookup = buildResolvedTeamShortNameLookup(new Map(), new Map([[entry.key, entry]]));
  const fixture = applyTeamShortNamesToApiValue({ home_team: fullName, away_team: "Watford" }, lookup);
  assert.equal(fixture.home_team, fullName);
  assert.equal(fixture.home_short_name, "QPR");
});
