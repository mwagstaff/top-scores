"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const { bsdEventToCanonicalMatch } = require("./bsd_adapter");
const { bsdTeamLogoAsset } = require("./bsd_team_logo_assets");
const { ratingIndex } = require("./bsd_ratings");
const { calculateWatchability } = require("./watchability");

const lookup = ratingIndex([
  { Name: "Real Betis", BsdId: "56", Elo: 1785.61 },
  { Name: "Betis CF", BsdId: "1527", Elo: 1007.28 },
]);

function fixture(awayID, awayName) {
  return bsdEventToCanonicalMatch({
    id: 601070, league_id: 7, home_team_id: 92, away_team_id: awayID,
    home_team: "Borussia Dortmund", away_team: awayName,
    event_date: "2026-11-04T20:00:00Z", status: "notstarted",
  });
}

test("Dortmund's BSD opponent resolves to Real Betis and retains its crest and four-star rating", () => {
  const match = fixture(56, "Real Betis");
  assert.equal(match.away_team, "Real Betis");
  assert.equal(match.away_team_id, "56");
  const opponent = lookup(match.away_team, match.away_team_id);
  assert.equal(opponent.BsdId, "56");
  assert.equal(bsdTeamLogoAsset(match.away_team_id), "Betis");
  const rating = calculateWatchability({
    competitionName: match.league, competitionWeight: 90,
    homeElo: 1854.76, awayElo: opponent.Elo,
  });
  assert.equal(rating.stars, 4);
  assert.ok(rating.components.find(c => c.key === "competitive_balance").score > 80);
});

test("the separate regional Betis club retains its own BSD identity, strength and crest", () => {
  const match = fixture(1527, "Betis C.F.");
  assert.equal(match.away_team, "Betis C.F.");
  assert.equal(lookup(match.away_team, match.away_team_id).BsdId, "1527");
  assert.equal(bsdTeamLogoAsset(match.away_team_id), "Betis C.F.");
  assert.equal(lookup("Betis"), null);
});
