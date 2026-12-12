"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const { calculateWatchability, tierForScore, starsForScore } = require("./watchability");

test("club profiles correct the November 8 ordering independently of current form", () => {
  // Public API snapshot captured on 3 November 2026.
  const fixtures = require("./test/fixtures/watchability-2026-11-08.json");
  const expected = [78, 77, 73, 80, 84];
  fixtures.forEach(({ input, previousScore }, index) => {
    assert.equal(calculateWatchability({ ...input, homeTeamName: null, awayTeamName: null }).score, previousScore);
    const result = calculateWatchability(input);
    assert.equal(result.score, expected[index]);
    assert.equal(result.stars, 4);
    const reversed = { ...input, homeTeamName: input.awayTeamName, awayTeamName: input.homeTeamName, homeElo: input.awayElo, awayElo: input.homeElo, homeStanding: input.awayStanding, awayStanding: input.homeStanding };
    assert.equal(calculateWatchability(reversed).score, result.score);
  });
  assert.ok(expected[4] > expected[0]);
});

test("club appeal is bounded, alias-aware and independent of strength", () => {
  const component = input => calculateWatchability({ competitionName: "Premier League", ...input }).components.find(c => c.key === "club_profile");
  assert.equal(component({ homeTeamName: "Man Utd", awayTeamName: "Aston Villa" }).contribution, 2);
  assert.equal(component({ homeTeamName: "Manchester United", awayTeamName: "Aston Villa", homeElo: 1500, awayElo: 1600 }).contribution, 2);
  assert.equal(component({ homeTeamName: "Liverpool", awayTeamName: "Arsenal" }).contribution, 4);
  assert.equal(component({ homeTeamName: "Brighton & Hove Albion", awayTeamName: "Brentford", homeElo: 2000, awayElo: 2000 }).contribution, -8);
  assert.equal(component({ homeTeamName: "Liverpool" }), undefined);
  for (const competitionName of ["Championship", "FA Cup", "UEFA Champions League", "International Friendly"]) {
    assert.equal(component({ competitionName, homeTeamName: "Liverpool", awayTeamName: "Arsenal" }), undefined);
  }
});

function standing(position, points, overrides = {}) {
  return {
    position,
    points,
    team_count: 20,
    played: 20,
    goals_for: 32,
    form: ["W", "D", "W", "L", "W"],
    ...overrides,
  };
}

test("tier thresholds and stars have a one-to-one mapping", () => {
  assert.equal(tierForScore(84), "highly_watchable");
  assert.equal(tierForScore(85), "must_watch");
  const result = calculateWatchability({ competitionWeight: 0 });
  assert.equal(result.stars, 1);
  for (const [score, stars, tier] of [
    [0, 1, "for_the_diehards"], [29, 1, "for_the_diehards"],
    [30, 2, "moderate"], [54, 2, "moderate"],
    [55, 3, "good_watch"], [69, 3, "good_watch"],
    [70, 4, "highly_watchable"], [84, 4, "highly_watchable"],
    [85, 5, "must_watch"], [100, 5, "must_watch"],
  ]) {
    assert.equal(starsForScore(score), stars);
    assert.equal(tierForScore(score), tier);
  }
});

test("Leeds against Brentford calibrates to a lower highly-watchable score", () => {
  const result = calculateWatchability({
    competitionName: "Premier League",
    competitionWeight: 100,
    homeElo: 1759.66040039,
    awayElo: 1828.95019531,
    stage: "League",
  });

  assert.equal(result.tier, "highly_watchable");
  assert.equal(result.score, 72);
});

test("Sunderland against Fulham is a good watch rather than highly watchable", () => {
  const result = calculateWatchability({
    competitionName: "Premier League",
    competitionWeight: 100,
    homeElo: 1686.75891113,
    awayElo: 1790.57385254,
    stage: "League",
  });

  assert.equal(result.tier, "good_watch");
  assert.equal(result.score, 68);
});

test("Premier League fixtures featuring a high-draw club retain their calibration", () => {
  const chelseaBrighton = calculateWatchability({
    competitionName: "Premier League",
    competitionWeight: 100,
    homeElo: 1880.36804199,
    awayElo: 1829.68884277,
    stage: "League",
  });
  const manchesterUnitedIpswich = calculateWatchability({
    competitionName: "Premier League",
    competitionWeight: 100,
    homeElo: 1876.9630127,
    awayElo: 1624.99560547,
    stage: "League",
  });

  assert.equal(chelseaBrighton.score, 82);
  assert.equal(manchesterUnitedIpswich.score, 73);
});

test("a high-profile Championship fixture receives a bounded club-stature boost", () => {
  const westHamWolves = calculateWatchability({
    competitionName: "Championship",
    competitionWeight: 40,
    homeElo: 1741.88684082,
    awayElo: 1697.10461426,
    stage: "League",
  });
  const swanseaWatford = calculateWatchability({
    competitionName: "Championship",
    competitionWeight: 40,
    homeElo: 1508.37060547,
    awayElo: 1508.77441406,
    stage: "League",
  });

  assert.equal(westHamWolves.score, 62);
  assert.equal(westHamWolves.stars, 3);
  assert.equal(westHamWolves.tier, "good_watch");
  assert.equal(swanseaWatford.score, 43);
  assert.equal(swanseaWatford.stars, 2);
});

test("Real Madrid against a much weaker La Liga opponent remains moderate", () => {
  const result = calculateWatchability({
    competitionName: "La Liga",
    competitionWeight: 50,
    homeElo: 1950,
    awayElo: 1500,
    homeStanding: standing(1, 52),
    awayStanding: standing(16, 19),
    stage: "League",
  });

  assert.equal(result.tier, "moderate");
  assert.ok(result.score < 55);
});

test("a crunch El Clasico reaches must-watch without making every La Liga game must-watch", () => {
  const result = calculateWatchability({
    competitionName: "La Liga",
    competitionWeight: 50,
    homeElo: 1970,
    awayElo: 1950,
    homeStanding: standing(1, 58),
    awayStanding: standing(2, 56),
    stage: "League",
    rivalryName: "El Clasico",
  });

  assert.equal(result.tier, "must_watch");
  assert.ok(result.components.some((component) => component.key === "rivalry"));
});

test("a curated marquee derby remains must-watch when its domestic table is unavailable", () => {
  const result = calculateWatchability({
    competitionName: "Bundesliga",
    competitionWeight: 48,
    homeElo: 1990,
    awayElo: 1810,
    stage: "League",
    rivalryName: "Der Klassiker",
  });

  assert.equal(result.tier, "must_watch");
  assert.equal(result.score, 85);
});

// Production fixture and pre-kickoff component scores, 24 November 2026.
test("Bodø/Glimt vs LASK earns three stars in the Champions League league phase", () => {
  const input = {
    competitionName: "UEFA Champions League", competitionWeight: 90, stage: "League",
    homeElo: 1810.75, awayElo: 1697.44,
    homeStanding: standing(25, 4, { team_count: 36, played: 4, goals_for: 4, form: ["W", "L", "W", "L", "D"] }),
    awayStanding: standing(16, 6, { team_count: 36, played: 4, goals_for: 10, form: ["W", "L", "L", "W", "W"] }),
  };
  const result = calculateWatchability(input);
  assert.deepEqual(result.components.filter(c => c.key !== "competition").map(c => c.contribution),
    [10.6, 8.6, 3.2, 2.3, 2.4]);
  assert.equal(result.stars, 3);
  assert.equal(result.score, 63);
  for (const stage of ["League phase", "Group Stage"]) {
    const reversed = calculateWatchability({ ...input, stage, homeElo: input.awayElo, awayElo: input.homeElo });
    assert.equal(reversed.components[0].score, result.components[0].score);
  }
});

test("Champions League competition weighting stays full for marquee clubs, knockouts and incomplete ratings", () => {
  const input = { competitionName: "Champions League", competitionWeight: 90, stage: "League", homeElo: 1700, awayElo: 1750 };
  for (const overrides of [{ homeElo: 2015 }, { stage: "Quarter-final" }, { homeElo: null }, { competitionName: "Europa League" }]) {
    assert.equal(calculateWatchability({ ...input, ...overrides }).components[0].score, 90);
  }
  assert.equal(calculateWatchability(input).components[0].score, 60);
});

test("a Champions League final can be must-watch without a rivalry modifier", () => {
  const result = calculateWatchability({
    competitionName: "UEFA Champions League",
    competitionWeight: 90,
    homeElo: 1950,
    awayElo: 1920,
    stage: "Final",
  });

  assert.equal(result.tier, "must_watch");
});

// Captured from the public matches, teams and tables APIs on 27 October 2026.
test("UK cup Premier League appeal corrects the reported TV ordering", () => {
  const cases = require("./test/fixtures/watchability-2026-10-27.json");
  for (const fixture of cases) {
    const withoutBonus = calculateWatchability({ ...fixture.input, awayIsPremierLeague: false });
    assert.equal(withoutBonus.score, fixture.previousScore, fixture.match);
    const result = calculateWatchability(fixture.input);
    assert.equal(result.score, fixture.input.awayIsPremierLeague ? 62 : fixture.previousScore, fixture.match);
  }
});

test("cup appeal applies once for either side and all English cup aliases", () => {
  for (const competitionName of ["FA Cup", "English FA Cup", "EFL Cup", "English League Cup", "Carabao Cup"]) {
    const input = { competitionName, competitionWeight: 60, homeElo: 1700, awayElo: 1800 };
    const base = calculateWatchability(input);
    for (const flags of [{ homeIsPremierLeague: true }, { awayIsPremierLeague: true }, { homeIsPremierLeague: true, awayIsPremierLeague: true }]) {
      const result = calculateWatchability({ ...input, ...flags });
      assert.equal(result.score, base.score + 15);
      assert.equal(result.components.filter(c => c.key === "premier_league_cup_draw").length, 1);
    }
  }
});

test("cup appeal does not inflate leagues, European competitions or friendlies", () => {
  for (const competitionName of ["Premier League", "Serie A", "UEFA Champions League", "International Friendly", "Scottish Cup"]) {
    const input = { competitionName, competitionWeight: 60, homeElo: 1800, awayElo: 1900 };
    assert.deepEqual(calculateWatchability({ ...input, awayIsPremierLeague: true }), calculateWatchability(input));
  }
});

test("missing ratings use neutral balance and never become zero-strength clubs", () => {
  for (const missing of [null, undefined, "", 0, NaN]) {
    const result = calculateWatchability({ competitionName: "EFL Cup", competitionWeight: 60, homeElo: missing, awayElo: 2000 });
    assert.equal(result.components.find(c => c.key === "team_quality").score, 100);
    assert.equal(result.components.find(c => c.key === "competitive_balance").score, 55);
    assert.equal(result.confidence, 0.64);
  }
  const result = calculateWatchability({ homeElo: null, awayElo: null });
  assert.equal(result.components.find(c => c.key === "team_quality").score, 45);
  assert.equal(result.components.find(c => c.key === "competitive_balance").score, 55);
});

// Public /api/v1/teams ratings captured on 27 October 2026; neutral table/form.
test("elite marquee fixtures reach five stars without requiring a rivalry or final", () => {
  for (const [competitionName, competitionWeight, homeElo, awayElo, expectedScore] of [
    ["UEFA Champions League", 90, 1950.7, 1968.44, 87], // PSG / Barcelona
    ["Premier League", 100, 1925.65, 1984.55, 90], // Liverpool / Man City
    ["Premier League", 100, 2015, 1900.35, 87], // Arsenal / Chelsea
  ]) {
    const result = calculateWatchability({ competitionName, competitionWeight, homeElo, awayElo, stage: "League" });
    assert.equal(result.score, expectedScore);
    assert.equal(result.stars, 5);
    assert.equal(result.tier, "must_watch");
    assert.ok(result.components.find(c => c.key === "elite_matchup").contribution <= 7);
    assert.equal(calculateWatchability({ competitionName, competitionWeight, homeElo: awayElo, awayElo: homeElo, stage: "League" }).score, result.score);
  }
});

test("elite boost requires two strong rated clubs in an eligible competition", () => {
  for (const input of [
    { homeElo: 2015, awayElo: 1850 },
    { homeElo: 2015, awayElo: null },
    { homeElo: null, awayElo: 2015 },
    { homeElo: 2015, awayElo: 2000, competitionName: "International Friendly" },
  ]) {
    const result = calculateWatchability({ competitionName: "Premier League", competitionWeight: 100, ...input });
    assert.ok(!result.components.some(c => c.key === "elite_matchup"));
  }
});

const eliteEnglandInternational = {
  competitionName: "UEFA Nations League", competitionWeight: 69,
  isNationalTeamMatch: true, homeTeamName: "Spain", awayTeamName: "England",
  homeElo: 2290, awayElo: 2150, stage: "League",
};

test("international appeal preserves competition importance and stronger opposition", () => {
  const rate = (overrides) => calculateWatchability({ ...eliteEnglandInternational, ...overrides });
  assert.equal(rate({}).score, 82);
  assert.equal(rate({ competitionName: "International Friendly", competitionWeight: 10 }).stars, 2);
  assert.equal(rate({ competitionName: "FIFA World Cup", competitionWeight: 100 }).stars, 5);
  assert.ok(rate({ homeElo: 1500 }).score < rate({}).score);
  assert.equal(rate({ homeTeamName: "France" }).score, rate({}).score);
  assert.equal(rate({ homeTeamName: "England", awayTeamName: "Spain", homeElo: 2150, awayElo: 2290 }).score, rate({}).score);
});

test("national audience and elite appeal are bounded and excluded from club fixtures", () => {
  const rate = (overrides) => calculateWatchability({ ...eliteEnglandInternational, ...overrides });
  const bonuses = (result) => result.components.filter(c => ["england_audience", "elite_international"].includes(c.key));
  assert.equal(bonuses(rate({ isNationalTeamMatch: false })).length, 0);
  assert.equal(bonuses(rate({ isNationalTeamMatch: undefined })).length, 0);
  assert.equal(bonuses(rate({ awayTeamName: "France" })).some(c => c.key === "england_audience"), false);
  assert.equal(bonuses(rate({ homeElo: null })).some(c => c.key === "elite_international"), false);
  assert.equal(bonuses(rate({ homeElo: 2000 })).some(c => c.key === "elite_international"), false);
  assert.equal(bonuses(rate({ homeElo: 2050 })).find(c => c.key === "elite_international").contribution, 3);
  assert.equal(bonuses(rate({ homeElo: 2500, awayElo: 2500 })).reduce((sum, c) => sum + c.contribution, 0), 14);
});

test("European appeal needs a featured ID and two valid global top-100 ranks", () => {
  const base = { competitionName: "UEFA Europa League", homeClubId: "63", awayClubId: "999",
    homeGlobalRank: 18, awayGlobalRank: 100 };
  const bonus = overrides => calculateWatchability({ ...base, ...overrides }).components
    .find(c => c.key === "european_appeal")?.contribution;
  assert.equal(bonus({}), 4);
  assert.equal(bonus({ competitionName: "UEFA Conference League", homeClubId: 999, awayClubId: 63 }), 4);
  for (const rank of [101, null, 0, undefined]) assert.equal(bonus({ awayGlobalRank: rank }), undefined);
  assert.equal(bonus({ homeClubId: 8624 }), undefined);
  assert.equal(bonus({ competitionName: "Premier League" }), undefined);
  assert.equal(bonus({ isNationalTeamMatch: true }), undefined);
});

test("domestic and rivalry floors never stack or reduce stronger fixtures", () => {
  const base = { competitionName: "Serie A", homeClubId: 70, awayClubId: 65,
    homeGlobalRank: 50, awayGlobalRank: 9, competitionWeight: 20 };
  const rate = overrides => calculateWatchability({ ...base, ...overrides });
  assert.equal(rate({}).score, 70);
  assert.equal(rate({ homeGlobalRank: 51 }).score, 55);
  assert.equal(rate({ homeGlobalRank: null }).score, 55);
  assert.ok(rate({ awayClubId: 999 }).score < 55);
  const derby = { rivalryName: "Rome derby", rivalryTier: "major" };
  assert.equal(rate(derby).score, 70);
  assert.equal(rate(derby).components.filter(c => ["historic_clubs", "rivalry"].includes(c.key)).length, 1);
  assert.equal(rate({ ...derby, awayClubId: 999, rivalryTier: "significant" }).score, 55);
  const strong = { competitionWeight: 100, homeElo: 2050, awayElo: 2050 };
  assert.ok(rate(strong).score > 70);
  assert.equal(rate({ ...strong, ...derby }).score, rate(strong).score);
});
