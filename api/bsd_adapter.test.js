"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const vm = require("node:vm");

const { bsdEventToCanonicalMatch, __private } = require("./bsd_adapter");
const venueImageCatalog = require("./bsd_venue_image_overrides.json");
const { DEFAULT_BSD_LEAGUE_ALLOWLIST } = require("./bsd_config");
const {
  mapBsdStatus,
  parseBsdIncidents,
  buildBsdTeamLineups,
  isPlaceholderTeam,
  bsdMinute,
  bsdBroadcastChannels,
  mergeBroadcastChannelSources,
  isCurrentSeasonEvent,
  bsdPlayerEntry,
  parseBsdFormString,
  bsdStandingsRowToCanonical,
  bsdStandingsPayloadToTable,
  bsdStandingsZonesToCanonical,
  completeBsdStandingsRowsFromEvents,
  buildBsdStandingsEventsFilter,
  bsdStandingsEventFromDoc,
  extractBsdPeriodSummary,
  buildCurrentBsdEventsFilter,
  currentSeasonByLeagueFromDocs,
  currentSeasonContextByLeagueFromDocs,
  bsdKickoffLightContext,
  applyBsdTwoLegAggregates,
} = __private;

test("bsdKickoffLightContext classifies the exact venue solar state", () => {
  const gillette = { latitude: 42.0909, longitude: -71.2643 };
  assert.equal(bsdKickoffLightContext("2026-06-19T22:00:00Z", gillette), "day");
  assert.equal(bsdKickoffLightContext("2026-06-19T03:00:00Z", gillette), "night");
  assert.equal(bsdKickoffLightContext("invalid", gillette), null);
  assert.equal(bsdKickoffLightContext("2026-06-19T22:00:00Z", null), null);
});

test("current-season Mongo filter scopes BSD events before payloads are loaded", () => {
  const seasons = currentSeasonByLeagueFromDocs([
    { _id: "27", payload: { id: 27, current_season: { id: 2026 } } },
  ]);
  const filter = buildCurrentBsdEventsFilter(seasons);
  const serialized = JSON.stringify(filter);
  assert.match(serialized, /payload\.season_id/);
  assert.match(serialized, /2026/);
  assert.match(serialized, /finished/);
  assert.match(serialized, /league_id/);
});

const HELPER_DIR = path.resolve(__dirname, "../.helper_files/bsd_api");
function loadHelper(name) {
  return JSON.parse(fs.readFileSync(path.join(HELPER_DIR, name), "utf8"));
}

test("default BSD league allowlist includes required competitions", () => {
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("60"), "World Cup Qualifying CAF");
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("83"), "UEFA Conference League");
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("90"), "UEFA Super Cup");
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("86"), "League One");
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("87"), "League Two");
  assert.ok(DEFAULT_BSD_LEAGUE_ALLOWLIST.includes("91"), "National League");
});

// ---------------------------------------------------------------------------
// Status mapping
// ---------------------------------------------------------------------------

test("mapBsdStatus: notstarted → null", () => {
  assert.equal(mapBsdStatus({ status: "notstarted" }), null);
  assert.equal(mapBsdStatus({ status: "" }), null);
});

test("mapBsdStatus: finished → FT, with pens/ET escalation", () => {
  assert.equal(mapBsdStatus({ status: "finished", period: "FT" }), "FT");
  assert.equal(mapBsdStatus({ status: "finished", penalty_shootout: { home: 4, away: 3 } }), "AET");
  assert.equal(mapBsdStatus({ status: "finished", extra_time_score: "1-1" }), "AET");
  assert.equal(mapBsdStatus({ status: "finished", period: "extra_time" }), "AET");
});

test("mapBsdStatus: in-progress → minute / HT / LIVE", () => {
  assert.equal(mapBsdStatus({ status: "inprogress", period: "2nd_half", current_minute: 46 }), "46");
  assert.equal(mapBsdStatus({ status: "inprogress", period: "2nd_half", current_minute: 64 }), "64");
  assert.equal(mapBsdStatus({ status: "inprogress", period: "1st_half", current_minute: 49 }), "45+4");
  assert.equal(mapBsdStatus({ status: "inprogress", period: "extra_time", current_minute: 101 }), "ET 101");
  assert.equal(mapBsdStatus({ status: "inprogress", period: "extra_time", current_minute: null }), "ET");
  assert.equal(mapBsdStatus({ status: "inprogress", period: "halftime" }), "HT");
  assert.equal(mapBsdStatus({ status: "halftime" }), "HT");
  assert.equal(mapBsdStatus({ status: "inprogress", current_minute: null }), "LIVE");
});

test("mapBsdStatus: future scoreless started event remains upcoming", () => {
  assert.equal(
    mapBsdStatus({
      status: "started",
      period: "",
      current_minute: null,
      home_score: null,
      away_score: null,
      event_date: "2999-07-01T01:00:00Z",
    }),
    null
  );
});

test("mapBsdStatus: abandoned play stays visible, pre-kickoff postponements stay hidden", () => {
  assert.equal(mapBsdStatus({ status: "delayed" }), "DELAYED");
  assert.equal(mapBsdStatus({ status: "delayed", current_minute: 1 }), "1");
  assert.equal(mapBsdStatus({ status: "postponed" }), "POSTPONED");
  assert.equal(mapBsdStatus({ status: "abandoned" }), "POSTPONED");
  assert.equal(mapBsdStatus({ status: "interrupted" }), "POSTPONED");
  assert.equal(mapBsdStatus({ status: "interrupted", period: "1T", current_minute: 179, home_score: 1, away_score: 0 }), "ABANDONED");
  assert.equal(mapBsdStatus({ status: "postponed", period: "1T", home_score: 0, away_score: 0 }), "ABANDONED");
  assert.equal(mapBsdStatus({ status: "abandoned", current_minute: 14, home_score: 0, away_score: 0 }), "ABANDONED");
});

test("interrupted Barrow fixture retains its score without becoming a finished result", () => {
  const match = bsdEventToCanonicalMatch({
    id: 588260,
    league_id: 91,
    home_team: "Barrow AFC",
    away_team: "Forest Green Rovers",
    event_date: "2026-10-24T14:00:00Z",
    status: "interrupted",
    period: "1T",
    current_minute: 179,
    home_score: 1,
    away_score: 0,
  });
  assert.equal(match.score_status, "ABANDONED");
  assert.equal(match.home_score, 1);
  assert.equal(match.away_score, 0);
});

test("mapBsdStatus: future postponed and suspended events retain their status", () => {
  for (const status of ["postponed", "suspended", "abandoned", "interrupted"]) {
    assert.equal(mapBsdStatus({
      status,
      event_date: "2999-09-16T18:45:00Z",
      home_score: null,
      away_score: null,
      period: null,
      current_minute: null,
    }), "POSTPONED", status);
  }
});

test("projectBsdMatches excludes cancelled and replaced fixtures while preserving replacements and history", async () => {
  const wolvesPortsmouth = {
    id: 214044,
    league_id: 12,
    home_team: "Wolverhampton",
    away_team: "Portsmouth",
    event_date: "2026-09-09T18:45:00Z",
    home_score: null,
    away_score: null,
    status: "cancelled",
    replaced_by: null,
  };
  const evertonWolves = {
    ...wolvesPortsmouth,
    id: 601544,
    league_id: 40,
    home_team: "Everton",
    away_team: "Wolverhampton",
  };
  const events = [
    wolvesPortsmouth,
    evertonWolves,
    { ...wolvesPortsmouth, id: 601933, status: "notstarted", event_date: "2026-10-20T18:45:00Z" },
    { ...evertonWolves, id: 602298, status: "notstarted", event_date: "2026-09-16T18:45:00Z" },
    { ...wolvesPortsmouth, id: 601853, status: "postponed", event_date: "2999-09-16T18:45:00Z" },
    { ...wolvesPortsmouth, id: 700001, status: "canceled" },
    { ...wolvesPortsmouth, id: 700002, status: "void" },
    { ...wolvesPortsmouth, id: 700003, status: "notstarted", replaced_by: 601933 },
    { ...evertonWolves, id: 700004, status: "notstarted", replaced_by: "602298" },
    { ...wolvesPortsmouth, id: 700005, status: "finished", home_score: 2, away_score: 1 },
  ];
  const eventDocs = events.map((payload) => ({ _id: String(payload.id), payload }));
  const module = { exports: {} };
  vm.runInNewContext(fs.readFileSync(require.resolve("./bsd_adapter"), "utf8"), {
    module,
    require: (name) => name === "./mongo_client" ? {
      getBsdRecords: async (collection, filter) => collection === "bsd_events"
        ? (filter && filter._id ? eventDocs.filter((doc) => doc._id === filter._id) : eventDocs)
        : [],
      getActiveLiveFootballTvListings: async () => ({ records: [] }),
    } : require(name),
  });

  const matches = await module.exports.projectBsdMatches();
  assert.deepEqual(Array.from(matches, (match) => match.id), ["601933", "602298", "601853", "700005"]);
  assert.equal(matches.find((match) => match.id === "601933").date, "2026-10-20");
  assert.equal(matches.find((match) => match.id === "602298").date, "2026-09-16");
  assert.equal(matches.find((match) => match.id === "601853").score_status, "POSTPONED");
  assert.equal(matches.find((match) => match.id === "700005").score_status, "FT");
  const cancelledDetails = await module.exports.projectBsdMatchDetails(214044);
  assert.equal(cancelledDetails.id, "214044");
  assert.equal(cancelledDetails.score_status, "POSTPONED");
});

// ---------------------------------------------------------------------------
// Minute formatting
// ---------------------------------------------------------------------------

test("bsdMinute formats base and added time, drops 0/empty", () => {
  assert.equal(bsdMinute(45, null), "45'");
  assert.equal(bsdMinute(45, 6), "45+6'");
  assert.equal(bsdMinute(0, null), null);
  assert.equal(bsdMinute(null, null), null);
});

// ---------------------------------------------------------------------------
// Placeholder detection
// ---------------------------------------------------------------------------

test("isPlaceholderTeam flags knockout slots, keeps real teams", () => {
  ["W101", "L33", "1A", "2B", "H2", "G1", "3D/3E/3I", ""].forEach((n) =>
    assert.equal(isPlaceholderTeam(n), true, `${n} should be placeholder`)
  );
  [
    "USA",
    "Uruguay",
    "Cabo Verde",
    "Bosnia & Herzegovina",
    "Türkiye",
    "SC St Tönis 11/20",
  ].forEach((n) => assert.equal(isPlaceholderTeam(n), false, `${n} should be real`));
});

// ---------------------------------------------------------------------------
// Incidents → scorers / cards / assists / VAR (CLAUDE.md example shapes)
// ---------------------------------------------------------------------------

test("parseBsdIncidents: goal with assist, cards, VAR", () => {
  const incidents = [
    { type: "goal", assist: "M. Araújo", minute: 45, player: "A. Canobbio", player_id: 2908, is_home: true, goal_type: "regular", added_time: 6 },
    { type: "goal", minute: 70, player: "X. Own", player_id: 999, is_home: true, goal_type: "own_goal" },
    { type: "card", minute: 33, player: "S. Ezatolahi", player_id: 53951, is_home: false, card_type: "yellow" },
    { type: "card", minute: 67, player: "N. Ngoy", player_id: 1447, is_home: true, card_type: "red" },
    { type: "varDecision", minute: 25, player: "M. Taremi", player_id: 3487, is_home: false, decision: "goalAwarded", confirmed: false },
  ];
  const r = parseBsdIncidents(incidents);
  assert.deepEqual(r.home_goal_scorers, [{ player: "A. Canobbio", id_player: "2908", goal_times: ["45+6'"] }]);
  assert.deepEqual(r.home_assists, [{ player: "M. Araújo", assist_times: ["45+6'"] }]);
  // Own goal by home player is credited to the away side's own_goal_times.
  assert.deepEqual(r.away_goal_scorers, [{ player: "X. Own", id_player: "999", own_goal_times: ["70'"] }]);
  assert.deepEqual(r.away_yellow_cards, [{ player: "S. Ezatolahi", id_player: "53951", yellow_card_times: ["33'"] }]);
  assert.deepEqual(r.home_red_cards, [{ player: "N. Ngoy", id_player: "1447", red_card_times: ["67'"] }]);
  assert.equal(r.away_var_events.length, 1);
  assert.equal(r.away_var_events[0].id_player, "3487");
  // confirmed:false means the goal-award decision did NOT stand — disallowed.
  assert.equal(r.away_var_events[0].detail, "VAR: Goal disallowed");
});

test("parseBsdIncidents: preserves manager card names outside the match timeline", () => {
  const incidents = [
    { type: "card", minute: -5, player: "J. Nagelsmann", is_home: true, card_type: "yellow", player_id: null, is_manager: true },
    { type: "card", minute: -5, player: "G. Alfaro", is_home: false, card_type: "yellow", player_id: null, is_manager: true },
  ];

  const r = parseBsdIncidents(incidents);

  assert.deepEqual(r.home_yellow_cards, [{ player: "J. Nagelsmann", yellow_card_times: ["-5'"] }]);
  assert.deepEqual(r.away_yellow_cards, [{ player: "G. Alfaro", yellow_card_times: ["-5'"] }]);
});

test("isDisallowedGoalVarDecision: true only when the VAR outcome disallows a goal", () => {
  const { isDisallowedGoalVarDecision } = __private;
  assert.equal(isDisallowedGoalVarDecision("goalAwarded", false), true);
  assert.equal(isDisallowedGoalVarDecision("goalNotAwarded", true), true);
  // Confirmed goal awards, rejected non-awards, non-goal reviews, and
  // missing/ambiguous confirmation state are all noise — never surfaced.
  assert.equal(isDisallowedGoalVarDecision("goalAwarded", true), false);
  assert.equal(isDisallowedGoalVarDecision("goalNotAwarded", false), false);
  assert.equal(isDisallowedGoalVarDecision("penaltyAwarded", false), false);
  assert.equal(isDisallowedGoalVarDecision("redCard", false), false);
  assert.equal(isDisallowedGoalVarDecision("offsideCheck", false), false);
  assert.equal(isDisallowedGoalVarDecision("goalAwarded", undefined), false);
  assert.equal(isDisallowedGoalVarDecision("", false), false);
});

test("parseBsdIncidents: drops VAR decisions that do not disallow a goal", () => {
  const incidents = [
    // Goal-award decision that stood on review — not noteworthy, no event.
    { type: "varDecision", minute: 12, player: "A", is_home: true, decision: "goalAwarded", confirmed: true },
    // Non-goal review — not what the user wants to see/be notified about.
    { type: "varDecision", minute: 30, player: "B", is_home: false, decision: "redCard", confirmed: false },
    { type: "varDecision", minute: 55, player: "C", is_home: true, decision: "offsideCheck", confirmed: false },
  ];
  const r = parseBsdIncidents(incidents);
  assert.deepEqual(r.home_var_events, []);
  assert.deepEqual(r.away_var_events, []);
});

test("parseBsdIncidents: keeps Haaland goal when goalNotAwarded is not confirmed", () => {
  const r = parseBsdIncidents([
    { type: "goal", minute: 60, player: "E. Haaland", player_id: 852, is_home: false, goal_type: "regular" },
    { type: "varDecision", minute: 60, player: "E. Haaland", player_id: 852, is_home: false, decision: "goalNotAwarded", confirmed: false },
  ]);

  assert.deepEqual(r.away_goal_scorers, [{ player: "E. Haaland", id_player: "852", goal_times: ["60'"] }]);
  assert.deepEqual(r.away_var_events, []);
});

test("parseBsdIncidents: real helper fixture parses without throwing", () => {
  const doc = loadHelper("events_id_incidents.json");
  const r = parseBsdIncidents(doc.incidents);
  // Belgium v Iran fixture: a red card and a yellow card are present.
  assert.ok(r.home_red_cards.length + r.away_red_cards.length >= 1);
  assert.ok(r.home_yellow_cards.length + r.away_yellow_cards.length >= 1);
});

test("extractBsdPeriodSummary: reads final AET and penalty scores from period incidents", () => {
  const summary = extractBsdPeriodSummary([
    { text: "PEN", type: "period", minute: 999, is_live: false, away_score: 4, home_score: 3 },
    { text: "ET", type: "period", minute: 120, is_live: false, away_score: 1, home_score: 1 },
    { text: "FT", type: "period", minute: 90, is_live: false, away_score: 1, home_score: 1 },
  ]);
  assert.deepEqual(summary.penaltyShootout, { home: 3, away: 4 });
  assert.deepEqual(summary.extraTimeScore, { home: 1, away: 1 });
  assert.deepEqual(summary.fullTimeScore, { home: 1, away: 1 });
});

// ---------------------------------------------------------------------------
// Lineups (real helper fixture)
// ---------------------------------------------------------------------------

test("buildBsdTeamLineups: maps formation, starters, subs, grid positions", () => {
  const doc = loadHelper("events_id_lineups.json");
  const incidents = loadHelper("events_id_incidents.json").incidents;
  const lineups = buildBsdTeamLineups(doc, incidents);
  assert.ok(lineups.home, "home lineup present");
  assert.equal(typeof lineups.home.formation, "string");
  assert.ok(lineups.home.starting_lineup.length >= 11);
  const gk = lineups.home.starting_lineup.find((p) => p.position_category === "goalkeeper");
  assert.ok(gk, "goalkeeper category mapped");
  // assignFormationGridPositions attaches grid metadata.
  assert.ok(Number.isInteger(lineups.home.starting_lineup[0].formation_row_index));
  assert.ok(Array.isArray(lineups.home.substitutions));
  const substitution = [...lineups.home.substitutions, ...lineups.away.substitutions][0];
  assert.match(String(substitution.player_on.id_player), /^\d+$/);
  assert.match(String(substitution.player_off.id_player), /^\d+$/);
});

// ---------------------------------------------------------------------------
// Event → canonical match (identity gate)
// ---------------------------------------------------------------------------

test("bsdEventToCanonicalMatch: canonicalises names, league, zoned date, status", () => {
  const event = {
    id: 8325,
    league_id: 27,
    league_name: "World Cup 2026",
    home_team: "Cabo Verde",
    away_team: "Uruguay",
    home_team_id: 476,
    away_team_id: 480,
    home_score: 1,
    away_score: 2,
    status: "finished",
    period: "FT",
    season_id: 2026,
    round_number: 3,
    event_date: "2026-06-21T19:00:00Z",
    venue_id: 273,
  };
  const m = bsdEventToCanonicalMatch(event, {
    venuesById: new Map([["273", { latitude: 42.0909, longitude: -71.2643 }]]),
  });
  assert.equal(m.home_team, "Cape Verde"); // alias-normalised to BSD spelling
  assert.equal(m.away_team, "Uruguay");
  assert.equal(m.league, "FIFA World Cup 2026"); // matches what BSD emits
  assert.equal(m.score_status, "FT");
  assert.equal(m.season_id, 2026);
  assert.equal(m.round_number, 3);
  assert.equal(m.home_score, 1);
  assert.equal(m.away_score, 2);
  assert.equal(m.match_details_id, "8325");
  assert.equal(m.has_bsd_source, true);
  assert.equal(m.venue_id, "273");
  assert.equal(m.kickoff_at, "2026-06-21T19:00:00.000Z");
  assert.equal(m.light_context, "day");
  // 19:00Z in June → 20:00 Europe/London (BST), so the composite id matches BSD.
  assert.equal(m.date, "2026-06-21");
  assert.equal(m.time, "20:00");
  const compositeId = `${m.date}|${m.time}|${m.league}|${m.home_team}|${m.away_team}`;
  assert.equal(compositeId, "2026-06-21|20:00|FIFA World Cup 2026|Cape Verde|Uruguay");
});

test("bsdEventToCanonicalMatch: includes provider team short names when available", () => {
  const match = bsdEventToCanonicalMatch({
    id: 209572,
    league_id: 1,
    home_team: "Manchester United",
    away_team: "Manchester City",
    home_team_id: 17,
    away_team_id: 12,
    status: "notstarted",
    event_date: "2026-09-13T15:30:00Z",
  }, {
    teamsById: new Map([
      ["17", { name: "Manchester United", short_name: "Man U" }],
      ["12", { name: "Manchester City", short_name: "Man City" }],
    ]),
  });

  assert.equal(match.home_team, "Manchester United");
  assert.equal(match.away_team, "Manchester City");
  assert.equal(match.home_short_name, "Man U");
  assert.equal(match.away_short_name, "Man City");
});

test("bsdEventToCanonicalMatch: resolves team identity by BSD ID, not provider name", () => {
  const baseEvent = {
    id: 601024,
    league_id: 7,
    home_team: "Real Madrid",
    home_team_id: 57,
    away_team: "Inter",
    status: "finished",
    event_date: "2026-09-08T19:00:00Z",
  };

  const interMilan = bsdEventToCanonicalMatch({ ...baseEvent, away_team_id: 77 });
  const interEscaldes = bsdEventToCanonicalMatch({ ...baseEvent, away_team_id: 398 });

  assert.equal(interMilan.away_team_id, "77");
  assert.equal(interMilan.away_team, "Inter Milan");
  assert.equal(interEscaldes.away_team_id, "398");
  assert.equal(interEscaldes.away_team, "Inter Club d'Escaldes");

  const nonInterConflict = bsdEventToCanonicalMatch({
    ...baseEvent,
    home_team: "Nantes",
    home_team_id: 108,
  });
  assert.equal(nonInterConflict.home_team, "Paris FC");
});

test("bsdEventToCanonicalMatch: unknown BSD IDs fail closed without a name alias", () => {
  const match = bsdEventToCanonicalMatch({
    id: 999999,
    league_id: 7,
    home_team: "Inter",
    home_team_id: 999999,
    away_team: "Real Madrid",
    away_team_id: 57,
    status: "notstarted",
    event_date: "2026-09-13T19:00:00Z",
  });

  assert.equal(match.home_team, "Inter");
  assert.equal(match.home_team_id, "999999");
  assert.equal(match.away_team, "Real Madrid");
});

test("bsdStandingsRowToCanonical: resolves the team record by BSD ID", () => {
  const row = bsdStandingsRowToCanonical({
    position: 1,
    team_id: 17,
    team_name: "Manchester City",
    played: 1,
    won: 1,
    drawn: 0,
    lost: 0,
    gf: 2,
    ga: 0,
    gd: 2,
    pts: 3,
  });

  assert.equal(row.team, "Manchester United");
});

test("applyBsdTwoLegAggregates follows previous_leg_event_id and includes extra time", () => {
  const firstLeg = {
    id: 224834,
    league_id: 7,
    season_id: 1112,
    round_number: 636,
    round_name: "Playoff round",
    home_team_id: 132,
    away_team_id: 1404,
    event_date: "2026-08-19T19:00:00Z",
    status: "finished",
    home_score: 3,
    away_score: 0,
  };
  // BSD's live endpoint returns a reduced event without season_id or round_number.
  const secondLeg = {
    id: 224835,
    league_id: 7,
    season_id: 1112,
    round_number: 636,
    round_name: "Playoff round",
    home_team_id: 1404,
    away_team_id: 132,
    event_date: "2026-08-25T19:00:00Z",
    status: "finished",
    home_score: 4,
    away_score: 1,
    extra_time_score: { home: 1, away: 0 },
    penalty_shootout: { home: 5, away: 4 },
    previous_leg_event_id: 224834,
  };
  const matches = [
    { id: "224834", home_score: 3, away_score: 0 },
    { id: "224835", home_score: 5, away_score: 1 },
  ];

  applyBsdTwoLegAggregates([firstLeg, secondLeg], matches);

  assert.equal(matches[0].aggregate_home_score, undefined);
  assert.equal(matches[1].first_leg_home_score, 0);
  assert.equal(matches[1].first_leg_away_score, 3);
  assert.equal(matches[1].aggregate_home_score, 5);
  assert.equal(matches[1].aggregate_away_score, 4);
});

test("applyBsdTwoLegAggregates does not infer a tie without previous_leg_event_id", () => {
  const firstMatch = {
    id: 1,
    league_id: 7,
    season_id: 1112,
    round_number: 635,
    round_name: "Playoff round",
    home_team_id: 132,
    away_team_id: 1404,
    event_date: "2026-08-19T19:00:00Z",
    status: "finished",
    home_score: 3,
    away_score: 0,
  };
  const laterMatch = {
    ...firstMatch,
    id: 2,
    home_team_id: 1404,
    away_team_id: 132,
    event_date: "2026-08-25T19:00:00Z",
  };
  const matches = [
    { id: "1", home_score: 3, away_score: 0 },
    { id: "2", home_score: 1, away_score: 1 },
  ];

  applyBsdTwoLegAggregates([firstMatch, laterMatch], matches);

  assert.equal(matches[1].aggregate_home_score, undefined);
  assert.equal(matches[1].first_leg_home_score, undefined);
});

test("applyBsdTwoLegAggregates ignores a link whose teams do not match", () => {
  const firstLeg = {
    id: 10,
    home_team_id: 1,
    away_team_id: 2,
    home_score: 2,
    away_score: 0,
  };
  const secondLeg = {
    id: 11,
    home_team_id: 3,
    away_team_id: 1,
    home_score: 1,
    away_score: 1,
    previous_leg_event_id: 10,
  };
  const matches = [{ id: "11", home_score: 1, away_score: 1 }];

  applyBsdTwoLegAggregates([firstLeg, secondLeg], matches);

  assert.equal(matches[0].aggregate_home_score, undefined);
  assert.equal(matches[0].first_leg_home_score, undefined);
});

test("applyBsdTwoLegAggregates waits for the linked first leg to finish", () => {
  const firstLeg = {
    id: 20,
    league_id: 7,
    home_team_id: 1,
    away_team_id: 2,
    home_score: 1,
    away_score: 0,
    status: "inprogress",
  };
  const secondLeg = {
    id: 21,
    league_id: 7,
    home_team_id: 2,
    away_team_id: 1,
    home_score: null,
    away_score: null,
    previous_leg_event_id: 20,
  };
  const matches = [{ id: "21", home_score: null, away_score: null }];

  applyBsdTwoLegAggregates([firstLeg, secondLeg], matches);

  assert.equal(matches[0].aggregate_home_score, undefined);
  assert.equal(matches[0].first_leg_home_score, undefined);
});

test("bsdEventToCanonicalMatch: includes cached venue details only in the detail projection", () => {
  const event = {
    id: 209914,
    league_id: 1,
    home_team: "Sunderland",
    away_team: "Manchester City",
    status: "notstarted",
    event_date: "2027-05-30T15:00:00Z",
    venue_id: 7,
  };
  const venue = {
    name: "Stadium of Light",
    city: "Sunderland",
    country: "England",
    capacity: 48707,
    latitude: 54.91404,
    longitude: -1.388983,
    built_year: 1969,
  };

  const summary = bsdEventToCanonicalMatch(event, {
    venuesById: new Map([["7", venue]]),
  });
  const details = bsdEventToCanonicalMatch(event, {
    detail: true,
    venuesById: new Map([["7", venue]]),
  });

  assert.equal(summary.venue_details, undefined);
  assert.deepEqual(details.venue_details, {
    id: "7",
    name: "Stadium of Light",
    city: "Sunderland",
    country: "England",
    capacity: 48707,
    built_year: 1969,
    latitude: 54.91404,
    longitude: -1.388983,
    image_url: "https://sports.bzzoiro.com/img/venue/7/",
  });
});

test("bsdEventToCanonicalMatch: replaces BSD's missing Coventry venue image", () => {
  const details = bsdEventToCanonicalMatch({
    id: 209548,
    league_id: 1,
    home_team: "Coventry City",
    away_team: "Hull City",
    status: "finished",
    event_date: "2026-08-29T14:00:00Z",
    venue_id: 198,
  }, {
    detail: true,
    venuesById: new Map([["198", {
      name: "Coventry Building Society Arena",
      city: "Coventry",
      country: "England",
    }]]),
  });

  assert.equal(
    details.venue_details.image_url,
    "https://thumb.wikimedia.org/wikipedia/commons/thumb/1/14/Coventry_%2C_Coventry_Building_Society_Arena_-_geograph.org.uk_-_6974082.jpg/1920px-Coventry_%2C_Coventry_Building_Society_Arena_-_geograph.org.uk_-_6974082.jpg"
  );
});

test("bsdEventToCanonicalMatch: replaces Easter Road's blue placeholder", () => {
  const details = bsdEventToCanonicalMatch({
    id: 209549,
    league_id: 13,
    home_team: "Hibernian",
    away_team: "Hearts",
    status: "finished",
    event_date: "2026-08-29T14:00:00Z",
    venue_id: 221,
  }, {
    detail: true,
    venuesById: new Map([["221", {
      name: "Easter Road",
      city: "Edinburgh",
      country: "Scotland",
    }]]),
  });

  assert.equal(
    details.venue_details.image_url,
    "https://thumb.wikimedia.org/wikipedia/commons/thumb/7/75/Easter_Road_-_Edinburgh_Derby.jpg/1920px-Easter_Road_-_Edinburgh_Derby.jpg"
  );
});

test("bsdEventToCanonicalMatch: suppresses known placeholders without replacements", () => {
  const details = bsdEventToCanonicalMatch({
    id: 209550,
    league_id: 7,
    home_team: "FC Lugano",
    away_team: "Inter",
    status: "notstarted",
    event_date: "2026-09-10T19:00:00Z",
    venue_id: 1753,
  }, {
    detail: true,
    venuesById: new Map([["1753", {
      name: "AIL Arena",
      city: "Lugano",
      country: "Switzerland",
    }]]),
  });

  assert.equal(details.venue_details.image_url, null);
});

test("BSD venue image catalog covers every verified replacement", () => {
  const placeholderIds = venueImageCatalog.upstream_placeholder_venue_ids;
  const replacements = Object.entries(venueImageCatalog.venues);

  assert.equal(new Set(placeholderIds).size, 189);
  assert.equal(replacements.length, 181);
  assert.equal(venueImageCatalog.unresolved_venues.length, 8);
  for (const [venueId, replacement] of replacements) {
    assert.ok(placeholderIds.includes(venueId));
    assert.match(replacement.image_url, /^https:\/\/(?:thumb|upload)\.wikimedia\.org\//);
    assert.match(replacement.source_page, /^https:\/\/commons\.wikimedia\.org\/wiki\/File:/);
    assert.ok(replacement.license);
  }
});

test("bsdEventToCanonicalMatch: maps BSD league 90 to UEFA Super Cup", () => {
  const match = bsdEventToCanonicalMatch({
    id: 9001,
    league_id: 90,
    league_name: "UEFA Super Cup 2026",
    home_team: "Paris Saint-Germain",
    away_team: "Tottenham Hotspur",
    status: "notstarted",
    event_date: "2026-08-12T19:00:00Z",
  });

  assert.equal(match.league, "UEFA Super Cup");
});

test("bsdEventToCanonicalMatch: maps BSD league 83 to UEFA Conference League", () => {
  const match = bsdEventToCanonicalMatch({
    id: 8301,
    league_id: 83,
    league_name: "UEFA Conference League 26/27",
    home_team: "Brighton & Hove Albion",
    away_team: "Basel",
    status: "notstarted",
    event_date: "2026-08-27T19:00:00Z",
  });

  assert.equal(match.league, "UEFA Conference League");
});

test("bsdEventToCanonicalMatch: maps lower English leagues to catalog names", () => {
  const event = {
    id: 8601,
    home_team: "Notts County",
    away_team: "Leicester City",
    status: "notstarted",
    event_date: "2026-08-15T14:00:00Z",
  };

  assert.equal(bsdEventToCanonicalMatch({ ...event, league_id: 86 }).league, "League One");
  assert.equal(bsdEventToCanonicalMatch({ ...event, id: 8701, league_id: 87 }).league, "League Two");
  assert.equal(bsdEventToCanonicalMatch({ ...event, id: 9101, league_id: 91 }).league, "National League");
});

test("bsdEventToCanonicalMatch: surfaces BSD last_updated as updated_at", () => {
  // The Live Activity stale-live heuristic needs updated_at to keep a match
  // that's genuinely still in progress past kickoff+2h (extra time, heavy
  // stoppage) on the widget.
  const base = {
    id: 8375,
    league_id: 27,
    home_team: "Canada",
    away_team: "Morocco",
    home_score: 0,
    away_score: 3,
    status: "inprogress",
    period: "2nd_half",
    current_minute: 98,
    event_date: "2026-07-04T17:00:00Z",
  };
  const withTimestamp = bsdEventToCanonicalMatch({
    ...base,
    last_updated: "2026-07-04T19:04:25Z",
  });
  assert.equal(withTimestamp.updated_at, "2026-07-04T19:04:25Z");

  const withoutTimestamp = bsdEventToCanonicalMatch(base);
  assert.equal(withoutTimestamp.updated_at, null);
});

test("bsdEventToCanonicalMatch: surfaces round_name as league_subcategory", () => {
  const event = {
    id: 8359,
    league_id: 27,
    league_name: "World Cup 2026",
    home_team: "South Africa",
    away_team: "Canada",
    status: "notstarted",
    event_date: "2026-06-28T19:00:00Z",
    round_name: "Round of 32",
  };
  const m = bsdEventToCanonicalMatch(event);
  // league stays bare — normalizeMatchRecord() strips "League: <stage>" suffixes
  // on the server, so the stage must travel as its own field (matching the
  // BSD/BBC pipeline's league_subcategory convention) rather than embedded text.
  assert.equal(m.league, "FIFA World Cup 2026");
  assert.equal(m.league_subcategory, "Round of 32");
});

test("bsdEventToCanonicalMatch: undetermined knockout slots surface as TBC rather than being dropped", () => {
  const m = bsdEventToCanonicalMatch({
    id: 8390,
    league_id: 27,
    home_team: "W101",
    away_team: "W102",
    status: "notstarted",
    round_name: "Final",
    event_date: "2026-07-19T19:00:00Z",
  });
  assert.ok(m);
  assert.equal(m.home_team, "TBC");
  assert.equal(m.away_team, "TBC");
  assert.equal(m.league_subcategory, "Final");
});

test("bsdEventToCanonicalMatch: detail includes scorers + lineups", () => {
  const event = {
    id: 8317, league_id: 27, home_team: "Scotland", away_team: "Morocco",
    home_score: 0, away_score: 1, status: "finished", event_date: "2026-06-19T19:00:00Z",
  };
  const m = bsdEventToCanonicalMatch(event, {
    detail: true,
    incidentsPayload: loadHelper("events_id_incidents.json"),
    lineupsPayload: loadHelper("events_id_lineups.json"),
  });
  assert.ok(m.team_lineups, "team_lineups attached in detail mode");
  assert.ok(Array.isArray(m.home_goal_scorers));
});

test("bsdEventToCanonicalMatch: penalty_shootout maps to penalty_result", () => {
  const event = {
    id: 206718, league_id: 7, home_team: "Paris Saint-Germain", away_team: "Arsenal",
    home_score: 1, away_score: 1, status: "finished", event_date: "2026-05-30T16:00:00Z",
    penalty_shootout: { home: 4, away: 3 },
  };
  const m = bsdEventToCanonicalMatch(event);
  assert.equal(m.score_status, "AET");
  assert.equal(m.penalty_result, "Paris Saint-Germain win 4 - 3 on penalties");
});

test("bsdEventToCanonicalMatch: final penalty period incident keeps AET score and winner", () => {
  const event = {
    id: 8361, league_id: 27, home_team: "Germany", away_team: "Paraguay",
    home_score: 3, away_score: 4, status: "started", current_minute: 121,
    event_date: "2026-06-29T19:00:00Z",
  };
  const m = bsdEventToCanonicalMatch(event, {
    incidentsPayload: {
      event_id: 8361,
      incidents: [
        { text: "PEN", type: "period", minute: 999, is_live: false, away_score: 4, home_score: 3 },
        { text: "ET", type: "period", minute: 120, is_live: false, away_score: 1, home_score: 1 },
      ],
    },
  });
  assert.equal(m.score_status, "AET");
  assert.equal(m.home_score, 1);
  assert.equal(m.away_score, 1);
  assert.equal(m.penalty_result, "Paraguay win 4 - 3 on penalties");
});

test("bsdEventToCanonicalMatch: no penalty_shootout → penalty_result is null", () => {
  const event = {
    id: 1, league_id: 1, home_team: "Arsenal", away_team: "Chelsea",
    home_score: 2, away_score: 1, status: "finished", event_date: "2026-05-30T16:00:00Z",
  };
  const m = bsdEventToCanonicalMatch(event);
  assert.equal(m.penalty_result, null);
});

test("bsdEventToCanonicalMatch: extra time goals are added to the regular-time score (no shootout)", () => {
  // Match 8373: Argentina 1-1 Cabo Verde after 90, then 2-1 in extra time → 3-2 final.
  const event = {
    id: 8373, league_id: 27, home_team: "Argentina", away_team: "Cabo Verde",
    home_score: 1, away_score: 1, status: "finished", period: "extra_time",
    event_date: "2026-07-03T22:00:00Z",
    extra_time_score: { home: 2, away: 1 },
  };
  const m = bsdEventToCanonicalMatch(event);
  assert.equal(m.home_score, 3);
  assert.equal(m.away_score, 2);
  assert.equal(m.score_status, "AET");
});

// ---------------------------------------------------------------------------
// TV broadcasts join
// ---------------------------------------------------------------------------

test("bsdBroadcastChannels: maps to structured GB TvChannel objects, dedupes", () => {
  const channels = bsdBroadcastChannels({
    event_id: "363",
    channels: [
      { channel_name: "NOW TV UK" },
      { channel_name: "Sky Sports Premier League" },
      { channel_name: "sky sports premier league" }, // dup (case-insensitive)
      { channel_name: "" }, // dropped
    ],
  });
  assert.deepEqual(channels, [
    { name: "NOW TV UK", country: "United Kingdom", countryCode: "GB", logo: null },
    { name: "Sky Sports Premier League", country: "United Kingdom", countryCode: "GB", logo: null },
  ]);
});

test("bsdBroadcastChannels: empty / missing payload → []", () => {
  assert.deepEqual(bsdBroadcastChannels(null), []);
  assert.deepEqual(bsdBroadcastChannels({}), []);
  assert.deepEqual(bsdBroadcastChannels({ channels: [] }), []);
});

test("mergeBroadcastChannelSources unions supplementary channels after BSD and dedupes", () => {
  const bsd = bsdBroadcastChannels({
    channels: [{ channel_name: "Sky Sports Main Event" }],
  });
  const merged = mergeBroadcastChannelSources(bsd, [
    { name: "sky sports main event", country: "United Kingdom", countryCode: "GB", logo: null },
    { name: "Sky Sports Premier League", country: "United Kingdom", countryCode: "GB", logo: null },
  ]);
  assert.deepEqual(merged.map((channel) => channel.name), [
    "Sky Sports Main Event",
    "Sky Sports Premier League",
  ]);
});

test("bsdEventToCanonicalMatch: joins channels via channelsByEventId map", () => {
  const event = {
    id: 363, league_id: 1, league_name: "Premier League",
    home_team: "West Ham United", away_team: "Arsenal",
    status: "notstarted", event_date: "2026-05-10T15:30:00Z",
  };
  const channelsByEventId = new Map([
    ["363", [{ name: "NOW TV UK", country: "United Kingdom", countryCode: "GB", logo: null }]],
  ]);
  const m = bsdEventToCanonicalMatch(event, { channelsByEventId });
  assert.deepEqual(m.tv_channels, [
    { name: "NOW TV UK", country: "United Kingdom", countryCode: "GB", logo: null },
  ]);
});

test("bsdEventToCanonicalMatch: joins channels via broadcastsPayload (detail)", () => {
  const event = {
    id: 9835, league_id: 36, league_name: "Liga F",
    home_team: "Real Madrid", away_team: "Club Atlético de Madrid",
    status: "notstarted", event_date: "2026-05-10T15:00:00Z",
  };
  const m = bsdEventToCanonicalMatch(event, {
    broadcastsPayload: { event_id: "9835", channels: [{ channel_name: "DAZN UK" }] },
  });
  assert.equal(m.tv_channels.length, 1);
  assert.equal(m.tv_channels[0].name, "DAZN UK");
  assert.equal(m.tv_channels[0].countryCode, "GB");
});

test("bsdEventToCanonicalMatch: detail payload unions BSD and supplementary channels", () => {
  const event = {
    id: 9835, league_id: 1, home_team: "Arsenal", away_team: "Chelsea",
    status: "notstarted", event_date: "2026-05-10T15:00:00Z",
  };
  const m = bsdEventToCanonicalMatch(event, {
    broadcastsPayload: {
      event_id: "9835",
      channels: [{ channel_name: "Sky Sports Main Event" }],
    },
    supplementaryChannels: [
      { name: "Sky Sports Premier League", country: "United Kingdom", countryCode: "GB", logo: null },
    ],
  });
  assert.deepEqual(m.tv_channels.map((channel) => channel.name), [
    "Sky Sports Main Event",
    "Sky Sports Premier League",
  ]);
});

test("bsdEventToCanonicalMatch: no broadcasts → tv_channels is []", () => {
  const event = {
    id: 7, league_id: 1, home_team: "Liverpool", away_team: "Everton",
    status: "notstarted", event_date: "2026-05-11T12:00:00Z",
  };
  assert.deepEqual(bsdEventToCanonicalMatch(event).tv_channels, []);
});

// ---------------------------------------------------------------------------
// Season filtering
// ---------------------------------------------------------------------------

test("isCurrentSeasonEvent: keeps current + live (no season), drops historical finished results", () => {
  const seasonByLeague = new Map([["27", 188]]);
  const finished = { league_id: 27, status: "finished" };
  assert.equal(isCurrentSeasonEvent({ ...finished, season_id: 188 }, seasonByLeague), true);
  assert.equal(isCurrentSeasonEvent({ ...finished, season_id: 189 }, seasonByLeague), false);
  assert.equal(isCurrentSeasonEvent({ ...finished, season_id: null }, seasonByLeague), true);

  const unavailableSeason = currentSeasonContextByLeagueFromDocs([
    { _id: "90", payload: { id: 90, current_season: null } },
  ]);
  assert.equal(
    isCurrentSeasonEvent(
      { league_id: 90, status: "finished", season_id: 1899, event_date: "2026-08-12" },
      unavailableSeason
    ),
    true
  );
});

test("isCurrentSeasonEvent: never excludes non-finished events, even from a stale season_id", () => {
  // bsd_leagues' current_season lags the real fixture calendar around a
  // season turnover — next season's notstarted fixtures must still surface.
  const seasonByLeague = new Map([["1", 337]]);
  assert.equal(
    isCurrentSeasonEvent({ league_id: 1, season_id: 1058, status: "notstarted" }, seasonByLeague),
    true
  );
  assert.equal(
    isCurrentSeasonEvent({ league_id: 1, season_id: 1058, status: "inprogress" }, seasonByLeague),
    true
  );
});

test("current-season projection accepts a finished event with an inconsistent BSD season id when its date is in range", () => {
  const seasons = currentSeasonContextByLeagueFromDocs([
    {
      _id: "90",
      payload: {
        id: 90,
        current_season: {
          id: 1880,
          start_date: "2026-07-01",
          end_date: "2027-06-30",
        },
      },
    },
  ]);
  const superCupFinal = {
    league_id: 90,
    season_id: 1899,
    status: "finished",
    event_date: "2026-08-12T19:00:00+00:00",
  };

  assert.equal(isCurrentSeasonEvent(superCupFinal, seasons), true);
  assert.equal(
    isCurrentSeasonEvent(
      { ...superCupFinal, event_date: "2025-08-13T19:00:00+00:00" },
      seasons
    ),
    false
  );

  const serializedFilter = JSON.stringify(buildCurrentBsdEventsFilter(seasons));
  assert.match(serializedFilter, /2026-07-01/);
  assert.match(serializedFilter, /2027-07-01/);
});

// ---------------------------------------------------------------------------
test("bsdPlayerEntry emits a BSD portrait URL without changing the details id contract", () => {
  const player = bsdPlayerEntry(
    { id: 6525, name: "Cameron Burgess", jersey_number: 15, position: "D" },
    { playerImageSource: "bsd" }
  );
  assert.equal(player.id_player, "6525");
  assert.equal(player.bsd_player_id, "6525");
  assert.equal(player.cutout_url, "https://sports.bzzoiro.com/img/player/6525/");
});

// Standings
// ---------------------------------------------------------------------------

test("parseBsdFormString: uppercases, filters to W/D/L, keeps last 5 newest-first", () => {
  assert.deepEqual(parseBsdFormString("WWWWL"), ["L", "W", "W", "W", "W"]);
  assert.deepEqual(parseBsdFormString("wdlwdlw"), ["W", "L", "D", "W", "L"]);
  assert.deepEqual(parseBsdFormString(""), []);
  assert.deepEqual(parseBsdFormString(null), []);
});

test("bsdStandingsPayloadToTable: flat (English Premier League) maps rows, league name from map", () => {
  const payload = loadHelper("leagues_id_standings_english_premier_league.json");
  const table = bsdStandingsPayloadToTable(payload, { leagueId: "1", updatedAt: "2026-06-01T00:00:00.000Z" });
  assert.equal(table.league_id, "1");
  assert.equal(table.league_name, "Premier League");
  assert.equal(table.season, "Premier League 25/26");
  assert.equal(table.updated_at, "2026-06-01T00:00:00.000Z");
  assert.equal(table.groups.length, 0);
  assert.equal(table.rows.length, 20);
  assert.equal(table.realtime, false);
  assert.deepEqual(table.zones, []);

  const top = table.rows[0];
  assert.equal(top.position, 1);
  assert.equal(top.team, "Arsenal");
  assert.equal(top.points, 85);
  assert.equal(top.goal_difference, 44);
  assert.deepEqual(top.form, ["W", "W", "W", "W", "W"]);
  // The clean baseline carries no live/realtime fields — those are added by the
  // in-progress overlay at serving time.
  assert.equal("live" in top, false);
  assert.equal("bsd_live" in top, false);
});

test("bsdStandingsPayloadToTable: preserves valid BSD position zones", () => {
  const payload = {
    league_id: 12,
    season: { name: "Championship 26/27" },
    grouped: false,
    zones: [
      { key: "promo", label: "Promotion", type: "promotion", from: 1, to: 2 },
      { key: "playoff", label: "Promotion Playoffs", type: "promotion", from: 3, to: 8 },
      { key: "rel", label: "Relegation", type: "relegation", from: 22, to: 24 },
    ],
    standings: [],
  };

  const table = bsdStandingsPayloadToTable(payload, { leagueId: "12" });

  assert.deepEqual(table.zones, payload.zones);
});

test("bsdStandingsZonesToCanonical: drops malformed zones", () => {
  assert.deepEqual(
    bsdStandingsZonesToCanonical([
      null,
      { key: "missing-label", from: 1, to: 2 },
      { key: "backwards", label: "Backwards", from: 4, to: 3 },
      { key: "fractional", label: "Fractional", from: 1.5, to: 2 },
      { key: "valid", label: " Valid zone ", type: " other ", from: "4", to: "6" },
    ]),
    [{ key: "valid", label: "Valid zone", type: "other", from: 4, to: 6 }]
  );
});

test("bsdStandingsPayloadToTable: grouped (World Cup) builds groups[] sorted A-L, no top-level rows", () => {
  const payload = loadHelper("leagues_id_standings_world_cup.json");
  const table = bsdStandingsPayloadToTable(payload, { leagueId: "27" });
  assert.equal(table.league_id, "27");
  assert.equal(table.league_name, "FIFA World Cup 2026");
  assert.equal(table.rows.length, 0);
  assert.ok(table.groups.length > 0);
  assert.deepEqual(
    table.groups.map((g) => g.name),
    [...table.groups.map((g) => g.name)].sort()
  );

  const groupA = table.groups.find((g) => g.name === "Group A");
  assert.ok(groupA);
  assert.equal(groupA.rows[0].team, "Mexico");
  assert.equal(groupA.rows[0].points, 9);
});

test("bsdStandingsPayloadToTable: falls back to leagueNameById, then the raw id, when unmapped", () => {
  const payload = { league_id: 99, season: { name: "Test League" }, grouped: false, standings: [] };
  const withMap = bsdStandingsPayloadToTable(payload, {
    leagueId: "99",
    leagueNameById: new Map([["99", "Some League"]]),
  });
  assert.equal(withMap.league_name, "Some League");

  const withoutMap = bsdStandingsPayloadToTable(payload, { leagueId: "99" });
  assert.equal(withoutMap.league_name, "99");
});

test("bsdStandingsPayloadToTable: returns null for missing/malformed payload", () => {
  assert.equal(bsdStandingsPayloadToTable(null, { leagueId: "1" }), null);
  assert.equal(bsdStandingsPayloadToTable({ league_id: 1, grouped: false }, { leagueId: "1" }), null);
});

test("bsdStandingsPayloadToTable: completes a new Championship table from same-season BSD fixtures", () => {
  const payload = {
    league_id: 12,
    season: { id: 1111, name: "Championship 26/27" },
    grouped: false,
    standings: [
      {
        position: 1,
        team_id: 218,
        team_name: "Blackburn Rovers",
        played: 1,
        won: 0,
        drawn: 1,
        lost: 0,
        gf: 2,
        ga: 2,
        gd: 0,
        pts: 1,
      },
      {
        position: 2,
        team_id: 11,
        team_name: "Wolverhampton",
        played: 1,
        won: 0,
        drawn: 1,
        lost: 0,
        gf: 2,
        ga: 2,
        gd: 0,
        pts: 1,
      },
    ],
  };
  const events = [
    {
      league_id: 12,
      season_id: 1111,
      home_team_id: 218,
      home_team: "Blackburn Rovers",
      away_team_id: 11,
      away_team: "Wolverhampton",
    },
    {
      league_id: 12,
      season_id: 1111,
      home_team_id: 199,
      home_team: "Birmingham City",
      away_team_id: 8,
      away_team: "West Ham United",
    },
    {
      league_id: 12,
      season_id: 999,
      home_team: "Old Season FC",
      away_team: "Another Old Team",
    },
    {
      league_id: 1,
      season_id: 1111,
      home_team: "Wrong League FC",
      away_team: "Another Wrong Team",
    },
  ];

  const table = bsdStandingsPayloadToTable(payload, { leagueId: "12", events });

  assert.equal(table.rows.length, 4);
  assert.deepEqual(
    table.rows.map((row) => [row.position, row.team, row.played, row.points]),
    [
      [1, "Blackburn Rovers", 1, 1],
      [2, "Wolverhampton Wanderers", 1, 1],
      [3, "Birmingham City", 0, 0],
      [4, "West Ham United", 0, 0],
    ]
  );
});

test("bsdStandingsPayloadToTable: seeds a new National League table from fixtures", () => {
  const table = bsdStandingsPayloadToTable({
    league_id: 91,
    season: { id: 1903, name: "National League 26/27" },
    grouped: false,
    standings: [],
  }, {
    leagueId: "91",
    events: [{
      league_id: 91,
      season_id: 1903,
      home_team: "York City",
      away_team: "Rochdale",
    }],
  });

  assert.equal(table.league_name, "National League");
  assert.deepEqual(table.rows.map((row) => row.team), ["Rochdale", "York City"]);
});

test("completeBsdStandingsRowsFromEvents: unplayed teams rank above a played team with a loss", () => {
  const rows = [
    {
      position: 1,
      team: "Defeated FC",
      played: 1,
      won: 0,
      drawn: 0,
      lost: 1,
      goals_for: 0,
      goals_against: 2,
      goal_difference: -2,
      points: 0,
      form: ["L"],
      rank_status: null,
    },
  ];
  const events = [
    {
      league_id: 12,
      season_id: 1111,
      home_team: "Defeated FC",
      away_team: "Unplayed FC",
    },
  ];

  const completed = completeBsdStandingsRowsFromEvents(rows, events, {
    leagueId: "12",
    seasonId: 1111,
  });

  assert.deepEqual(
    completed.map((row) => [row.position, row.team]),
    [
      [1, "Unplayed FC"],
      [2, "Defeated FC"],
    ]
  );
});

test("completeBsdStandingsRowsFromEvents: does not manufacture a table for a knockout cup", () => {
  const rows = [];
  const events = [
    { league_id: 40, season_id: 1112, home_team: "Team A", away_team: "Team B" },
  ];

  assert.equal(
    completeBsdStandingsRowsFromEvents(rows, events, { leagueId: "40", seasonId: 1112 }),
    rows
  );
});

test("completeBsdStandingsRowsFromEvents: seeds EFL league tables from fixtures", () => {
  const events = [
    { league_id: 86, season_id: 2026, home_team: "Notts County", away_team: "Leicester City" },
    { league_id: 87, season_id: 2026, home_team: "Bristol Rovers", away_team: "Walsall" },
  ];

  assert.deepEqual(
    completeBsdStandingsRowsFromEvents([], events, { leagueId: "86", seasonId: 2026 })
      .map((row) => row.team),
    ["Leicester City", "Notts County"]
  );
  assert.deepEqual(
    completeBsdStandingsRowsFromEvents([], events, { leagueId: "87", seasonId: 2026 })
      .map((row) => row.team),
    ["Bristol Rovers", "Walsall"]
  );
});

test("BSD standings event helpers query and unwrap exact league-season fixture teams", () => {
  const standingsDocs = [
    {
      _id: "12",
      payload: { season: { id: 1111 } },
    },
    {
      _id: "40",
      payload: { season: { id: 1112 } },
    },
    {
      _id: "1",
      payload: { season: { id: 1113 }, standings: Array.from({ length: 20 }) },
    },
  ];
  const filter = buildBsdStandingsEventsFilter(standingsDocs);
  assert.equal(filter.$or.length, 1);

  assert.deepEqual(
    bsdStandingsEventFromDoc({
      league_id: 12,
      season_id: 1111,
      home_team: "Blackburn Rovers",
      away_team: "Wolverhampton",
      payload: {
        league_id: 999,
        season_id: 999,
        home_team: "Stale Home",
        away_team: "Stale Away",
      },
    }),
    {
      league_id: 12,
      season_id: 1111,
      home_team: "Blackburn Rovers",
      away_team: "Wolverhampton",
    }
  );
});


test("match stats join starters and substitutes by BSD ID without using scouting ratings", () => {
  const lineups = buildBsdTeamLineups({ lineups: { home: {
    players: [{ id: 1, name: "Same name", rating: 150 }, { id: 2, name: "Same name" }],
    substitutes: [{ id: 3, name: "Substitute" }],
  } } }, [], { playerStatsPayload: { player_stats: [
    { player_id: 2, rating: 7.1, minutes_played: 90, goals: 0, expected_goals: null },
    { player_id: 3, rating: null, minutes_played: 5 },
  ] } });
  const starters = lineups.home.starting_lineup;
  assert.equal(starters.find(p => p.id_player === "1").match_stats, undefined);
  const stats = starters.find(p => p.id_player === "2").match_stats;
  assert.equal(stats.rating, 7.1);
  assert.equal(stats.goals, 0);
  assert.equal(stats.expected_goals, null);
  assert.equal(lineups.home.substitutes[0].match_stats.rating, null);
  assert.equal(lineups.home.substitutes[0].match_stats.minutes_played, 5);
  for (const rating of [0, 93, -1, "invalid", null]) {
    assert.equal(bsdPlayerEntry({ id: 4, name: "Player" }, { rating }).match_stats.rating, null);
  }
});

test("grouped standings preserve different zone legends without leaking across groups", () => {
  const promotion = { key: "promo", label: "Promotion", type: "promotion", from: 1, to: 1 };
  const relegation = { key: "rel", label: "Relegation", type: "relegation", from: 4, to: 4 };
  const table = bsdStandingsPayloadToTable({ league_id: 64, grouped: true,
    groups: { "League A": [], "League B": [], "League C": [] },
    zones: { "League A": [relegation], "League B": [promotion] },
  });
  assert.deepEqual(table.zones, []);
  assert.deepEqual(table.groups.map(g => g.zones), [[relegation], [promotion], []]);
});

test("match detail joins momentum and stats while fixture lists stay lightweight", async () => {
  const event = { id: 123, league_id: 1, home_team: "Arsenal", away_team: "Chelsea", event_date: "2026-11-12T20:00:00Z", status: "finished", home_score: 1, away_score: 0 };
  const reads = [];
  const module = { exports: {} };
  vm.runInNewContext(fs.readFileSync(require.resolve("./bsd_adapter"), "utf8"), {
    module,
    require: name => name === "./mongo_client" ? {
      getBsdRecords: async (name, filter, options) => {
        reads.push({ name, filter, options });
        if (name === "bsd_events") return [{ _id: "123", payload: event }];
        if (name === "bsd_next_goal_calls") return [{ _id: "456", payload: { minute: 10, side: "home", probability: 0.74, outcome: "hit", resolved_minute: 34 } }];
        if (name === "bsd_event_stats") return [{ _id: "123", updated_at: "2026-11-12T22:00:00Z", payload: { momentum: [{ m: 1, v: 20 }, { m: 2, v: -10 }], stats: { home: { ball_possession: 54 }, away: { ball_possession: 46 } } } }];
        if (name === "bsd_incidents") return [{ payload: { incidents: [{ type: "goal", minute: 1, is_home: true, player: "Scorer" }] } }];
        return [];
      },
      getActiveLiveFootballTvListings: async () => ({ records: [] }),
    } : require(name),
  });
  const details = await module.exports.projectBsdMatchDetails("123");
  assert.equal(details.momentum.status, "available");
  assert.equal(details.next_goal.status, "settled");
  assert.equal(details.next_goal.calls[0].summary, "10′ · Called Arsenal to score next (74%) · Correct · Arsenal scored at 34′");
  assert.equal(reads.find(r => r.name === "bsd_next_goal_calls").filter.event_id, "123");
  assert.equal(details.momentum.annotations[0].label, "Goal · Scorer");
  assert.equal(details.momentum.updated_at, "2026-11-12T22:00:00Z");
  assert.equal(reads.find(r => r.name === "bsd_event_stats").options.projection["payload.momentum"], 1);
  assert.equal(details.match_stats.status, "available");
  assert.equal(details.match_stats.periods[0].rows[0].home, 54);
  assert.equal(reads.find(r => r.name === "bsd_event_stats").options.projection["payload.stats"], 1);
  assert.equal(reads.find(r => r.name === "bsd_event_stats").options.projection["payload.shotmap"], 1);
  assert.equal(reads.filter(r => r.name === "bsd_event_stats").length, 1);
  assert.equal(bsdEventToCanonicalMatch(event).match_stats, undefined);
  assert.equal(bsdEventToCanonicalMatch(event).momentum, undefined);
});
