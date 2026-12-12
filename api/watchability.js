"use strict";

const MODEL_VERSION = "v10";
const config = require("./watchability_config.json");
const domesticLeagues = new Set(config.domestic_leagues.map(name => name.toLowerCase()));
const europeanCups = new Set(["champions league", "europa league", "conference league", "europa conference league"]);
const rivalryFloors = { iconic: 85, major: 70, significant: 55 };

function addFixtureAppeal(components, input, competition, stakes) {
  const total = () => components.reduce((sum, c) => sum + c.contribution, 0);
  const add = (key, label, contribution, detail) => {
    components.push({ key, label, score: 100, weight: 0, contribution, detail });
  };
  const home = Object.hasOwn(config.featured_clubs, input.homeClubId);
  const away = Object.hasOwn(config.featured_clubs, input.awayClubId);
  const bothRanked = limit => [input.homeGlobalRank, input.awayGlobalRank]
    .every(rank => Number.isInteger(rank) && rank > 0 && rank <= limit);
  const european = europeanCups.has(competition.replace(/^uefa /, ""));
  if (european && (home || away) && bothRanked(100)) {
    add("european_appeal", "European appeal", 4,
      "A featured club meets another top-100 side in Europe.");
  }

  // Apply the highest minimum once, with rivalry taking precedence on a tie.
  const domestic = domesticLeagues.has(competition) && home && away
    ? (bothRanked(50) ? 70 : 55) : 0;
  const tier = input.rivalryTier || "iconic";
  const rivalry = input.rivalryName ? rivalryFloors[tier] : 0;
  const floor = Math.max(domestic, rivalry);
  if (!floor) return;
  const gap = Math.max(0, floor - total());
  if (rivalry >= domestic) {
    const bonus = tier === "iconic" ? Math.max(15 + clamp(stakes) * 0.07, gap) : gap;
    add("rivalry", "Rivalry", Math.round(bonus * 10) / 10,
      tier === "iconic" ? input.rivalryName + " guarantees five stars, with an extra boost for high stakes."
        : input.rivalryName + " guarantees at least " + starsForScore(floor) + " stars.");
  } else if (gap > 0) {
    add("historic_clubs", "Historic club appeal", Math.round(gap * 10) / 10,
      "Two featured clubs" + (floor === 70 ? " in the global top 50" : "") +
      " meet domestically, guaranteeing at least " + starsForScore(floor) + " stars.");
  }
}

// Editorial UK audience appeal, independent of current strength/form. These
// tiers are policy, not measured supporter counts; review them deliberately.
const CLUB_PROFILE_TIERS = [
  { score: 100, names: ["Arsenal", "Chelsea", "Liverpool", "Manchester City", "Man City", "Manchester United", "Man Utd", "Tottenham", "Tottenham Hotspur", "Spurs"] },
  { score: 75, names: ["Aston Villa", "Newcastle", "Newcastle United"] },
  { score: 50, names: ["Everton", "Leeds", "Leeds United", "West Ham", "West Ham United", "Nottingham Forest", "Nottm Forest", "Sunderland"] },
];
const clubProfileKey = (name) => String(name || "").toLowerCase().replace(/[^a-z0-9]/g, "");
const CLUB_PROFILES = new Map(CLUB_PROFILE_TIERS.flatMap(({ score, names }) => names.map(name => [clubProfileKey(name), score])));

function clubProfileAdjustment(input) {
  if (!["premier league", "english premier league"].includes(String(input.competitionName || "").trim().toLowerCase())) return null;
  if (!String(input.homeTeamName || "").trim() || !String(input.awayTeamName || "").trim()) return null;
  const home = CLUB_PROFILES.get(clubProfileKey(input.homeTeamName)) ?? 25;
  const away = CLUB_PROFILES.get(clubProfileKey(input.awayTeamName)) ?? 25;
  const score = (home + away) / 2;
  return { score, contribution: Math.round((-12 + 16 * score / 100) * 10) / 10 };
}

const FACTORS = Object.freeze({
  competition: { label: "Competition", weight: 0.5 },
  team_quality: { label: "Team quality", weight: 0.18 },
  competitive_balance: { label: "Competitive balance", weight: 0.12 },
  table_stakes: { label: "Table stakes", weight: 0.08 },
  form_and_attack: { label: "Form & attack", weight: 0.04 },
  stage: { label: "Match stage", weight: 0.08 },
});

function clamp(value, min = 0, max = 100) {
  const parsed = Number(value);
  if (!Number.isFinite(parsed)) return min;
  return Math.min(max, Math.max(min, parsed));
}

function rounded(value) {
  return Math.round(clamp(value));
}

function tierForScore(score) {
  const value = rounded(score);
  if (value >= 85) return "must_watch";
  if (value >= 70) return "highly_watchable";
  if (value >= 55) return "good_watch";
  if (value >= 30) return "moderate";
  return "for_the_diehards";
}

function starsForScore(score) {
  return { for_the_diehards: 1, moderate: 2, good_watch: 3, highly_watchable: 4, must_watch: 5 }[tierForScore(score)];
}

function ratingValue(value) {
  if (value == null || String(value).trim() === "") return null;
  const rating = Number(value);
  return Number.isFinite(rating) && rating > 0 ? rating : null;
}

function qualityScore(homeElo, awayElo) {
  const ratings = [homeElo, awayElo].map(ratingValue).filter((rating) => rating != null);
  if (ratings.length === 0) return 45;
  const average = ratings.reduce((total, rating) => total + rating, 0) / ratings.length;
  return clamp((average - 1400) / 6);
}

function balanceScore(homeElo, awayElo) {
  const home = ratingValue(homeElo);
  const away = ratingValue(awayElo);
  if (home == null || away == null) return 55;
  return clamp(100 - Math.abs(home - away) / 4);
}

function tableStakesScore(homeStanding, awayStanding) {
  if (!homeStanding || !awayStanding) return 45;

  const homePosition = Number(homeStanding.position);
  const awayPosition = Number(awayStanding.position);
  const homePoints = Number(homeStanding.points);
  const awayPoints = Number(awayStanding.points);
  const teamCount = Math.max(
    Number(homeStanding.team_count) || 0,
    Number(awayStanding.team_count) || 0,
    homePosition,
    awayPosition
  );
  if (![homePosition, awayPosition, homePoints, awayPoints].every(Number.isFinite)) return 45;

  const pointsCloseness = clamp(100 - Math.abs(homePoints - awayPoints) * 8);
  const positionCloseness = clamp(100 - Math.abs(homePosition - awayPosition) * 12);
  let significance = 35;
  if (homePosition <= 2 && awayPosition <= 2) significance = 100;
  else if (homePosition <= 4 && awayPosition <= 4) significance = 88;
  else if (homePosition <= 6 && awayPosition <= 6) significance = 72;
  else if (
    teamCount >= 8 &&
    homePosition > teamCount - 3 &&
    awayPosition > teamCount - 3
  ) significance = 82;
  else if (homePosition <= 4 || awayPosition <= 4) significance = 62;
  else if (
    teamCount >= 8 &&
    (homePosition > teamCount - 3 || awayPosition > teamCount - 3)
  ) significance = 58;

  return clamp(significance * 0.55 + pointsCloseness * 0.25 + positionCloseness * 0.2);
}

function formAndAttackScore(homeStanding, awayStanding) {
  const rows = [homeStanding, awayStanding].filter(Boolean);
  if (rows.length === 0) return 50;

  const scores = rows.map((row) => {
    const form = Array.isArray(row.form) ? row.form.slice(-5) : [];
    const formScore = form.length > 0
      ? form.reduce((total, result) => total + (result === "W" ? 3 : result === "D" ? 1 : 0), 0) /
        (form.length * 3) * 100
      : 50;
    const played = Number(row.played);
    const goalsFor = Number(row.goals_for);
    const attackScore = Number.isFinite(played) && played > 0 && Number.isFinite(goalsFor)
      ? clamp((goalsFor / played) * 40)
      : 50;
    return formScore * 0.7 + attackScore * 0.3;
  });

  return clamp(scores.reduce((total, score) => total + score, 0) / scores.length);
}

function stageScore(stage) {
  const value = String(stage || "").toLowerCase();
  if (/\bfinal\b/.test(value) && !/semi|quarter|round/.test(value)) return 100;
  if (/semi[- ]?final/.test(value)) return 90;
  if (/quarter[- ]?final/.test(value)) return 78;
  if (/round of 16|last 16|knockout/.test(value)) return 66;
  if (/play[- ]?off|group/.test(value)) return 42;
  return 30;
}

function eplClubDrawAdjustment(input) {
  const competition = String(input.competitionName || "").trim().toLowerCase();
  if (competition !== "premier league" && competition !== "english premier league") {
    return null;
  }

  const ratings = [input.homeElo, input.awayElo].map(ratingValue).filter((rating) => rating != null);
  const drawScore = ratings.length > 0
    ? clamp((Math.max(...ratings) - 1822) * 2)
    : 50;
  return {
    score: rounded(drawScore),
    contribution: Math.round((-9 * (1 - drawScore / 100)) * 10) / 10,
  };
}

function championshipClubStatureAdjustment(input) {
  const competition = String(input.competitionName || "").trim().toLowerCase();
  if (competition !== "championship" && competition !== "english championship") {
    return null;
  }

  const homeElo = ratingValue(input.homeElo);
  const awayElo = ratingValue(input.awayElo);
  if (homeElo == null || awayElo == null) return null;

  const statureScore = clamp((Math.min(homeElo, awayElo) - 1550) / 1.5);
  return {
    score: rounded(statureScore),
    contribution: Math.round((14 * statureScore / 100) * 10) / 10,
  };
}

function factorDetail(key, score, input) {
  switch (key) {
    case "competition":
      if (score < rounded(input.competitionWeight)) {
        return `The Champions League league-phase weighting is reduced from ${rounded(input.competitionWeight)} to ${score}/100 based on the stronger club’s pre-match rating.`;
      }
      return `${input.competitionName || "Competition"} carries a ${rounded(score)}/100 competition weighting.`;
    case "team_quality":
      return input.homeElo != null && input.awayElo != null
        ? "Based on both teams’ pre-match team-strength ratings."
        : "Uses the available team rating, or a neutral baseline when neither rating is available.";
    case "competitive_balance":
      return input.homeElo != null && input.awayElo != null
        ? "Closer team-strength ratings indicate a more evenly matched contest."
        : "Uses a neutral baseline where both ratings are not available.";
    case "table_stakes":
      return input.homeStanding && input.awayStanding
        ? "Reflects league position, points proximity and title or relegation pressure."
        : "Uses a neutral baseline where a current table is unavailable.";
    case "form_and_attack":
      return input.homeStanding && input.awayStanding
        ? "Uses recent form and goals scored per match."
        : "Uses a neutral baseline where recent form is unavailable.";
    case "stage":
      return "Later knockout rounds and finals receive a larger boost.";
    default:
      return "";
  }
}

// December 2026 comparison of 275 fixture clubs. Preserve the editorial
// scale around 1800, lift lower divisions by up to 75 and soften elite gaps.
// Raw BSD points remain authoritative for rankings and Top Teams.
function watchabilityRating(value, isBsd) {
  const rating = ratingValue(value);
  if (rating == null || !isBsd) return rating;
  return rating + clamp((1800 - rating) / 4, -75, 75);
}

function calculateWatchability(input = {}) {
  input = {
    ...input,
    homeElo: watchabilityRating(input.homeElo, input.bsdRatings),
    awayElo: watchabilityRating(input.awayElo, input.bsdRatings),
  };
  const competition = String(input.competitionName || "").trim().toLowerCase();
  const isChampionsLeague = ["champions league", "uefa champions league"].includes(competition);
  let competitionScore = clamp(input.competitionWeight);
  const leaguePhase = /^(?:league(?: phase| stage)?|group(?: phase| stage| [a-h])?)$/i.test(String(input.stage || "").trim());
  if (isChampionsLeague && leaguePhase && input.homeElo != null && input.awayElo != null) {
    // At 1750 or below, discount the competition contribution by 15 points.
    // Taper the discount to zero when either club reaches 1900.
    const strongestClub = Math.max(input.homeElo, input.awayElo);
    competitionScore = clamp(competitionScore - 30 * clamp((1900 - strongestClub) / 150, 0, 1));
  }
  const factorScores = {
    competition: competitionScore,
    team_quality: qualityScore(input.homeElo, input.awayElo),
    competitive_balance: balanceScore(input.homeElo, input.awayElo),
    table_stakes: tableStakesScore(input.homeStanding, input.awayStanding),
    form_and_attack: formAndAttackScore(input.homeStanding, input.awayStanding),
    stage: stageScore(input.stage),
  };

  const components = Object.entries(FACTORS).map(([key, definition]) => {
    const score = rounded(factorScores[key]);
    const contribution = Math.round(score * definition.weight * 10) / 10;
    return {
      key,
      label: definition.label,
      score,
      weight: Math.round(definition.weight * 100),
      contribution,
      detail: factorDetail(key, score, input),
    };
  });

  const clubDrawAdjustment = eplClubDrawAdjustment(input);
  if (clubDrawAdjustment) {
    components.push({
      key: "club_draw",
      label: "Club draw",
      score: clubDrawAdjustment.score,
      weight: 0,
      contribution: clubDrawAdjustment.contribution,
      detail: "Adjusts the Premier League baseline using the highest pre-match club strength in the fixture.",
    });
  }

  const clubProfile = clubProfileAdjustment(input);
  if (clubProfile) {
    components.push({
      key: "club_profile",
      label: "Club profile",
      score: rounded(clubProfile.score),
      weight: 0,
      contribution: clubProfile.contribution,
      detail: "Editorial UK audience appeal based on both clubs’ established profiles, independently of current strength and form. Adjustment ranges from -8 to +4 points.",
    });
  }

  const clubStatureAdjustment = championshipClubStatureAdjustment(input);
  if (clubStatureAdjustment) {
    components.push({
      key: "club_stature",
      label: "Club stature",
      score: clubStatureAdjustment.score,
      weight: 0,
      contribution: clubStatureAdjustment.contribution,
      detail: "Recognises high-profile Championship fixtures where both clubs have strong pre-match team-strength ratings.",
    });
  }

  // UK cup appeal includes the draw of a Premier League participant, even
  // when the opponent makes the contest look one-sided on team strength.
  const isEnglishCup = ["fa cup", "english fa cup", "efl cup", "english league cup", "carabao cup"].includes(competition);
  if (isEnglishCup && (input.homeIsPremierLeague === true || input.awayIsPremierLeague === true)) {
    components.push({
      key: "premier_league_cup_draw",
      label: "Premier League cup appeal",
      score: 100,
      weight: 0,
      contribution: 15,
      detail: "A Premier League club in an English domestic cup adds appeal for a UK audience, including against lower-league opposition.",
    });
  }

  // Reward two elite clubs, not a single big name against weaker opposition.
  // Ramp in gradually and keep the existing competition calibration intact.
  const isPremierLeague = ["premier league", "english premier league"].includes(competition);
  if ((isPremierLeague || isChampionsLeague) && input.homeElo != null && input.awayElo != null) {
    const eliteStrength = clamp((Math.min(input.homeElo, input.awayElo) - 1850) / 100, 0, 1);
    if (eliteStrength > 0) {
      components.push({
        key: "elite_matchup",
        label: "Elite matchup",
        score: rounded(eliteStrength * 100),
        weight: 0,
        contribution: Math.round(eliteStrength * (isPremierLeague ? 7 : 6) * 10) / 10,
        detail: "Two elite clubs add marquee appeal, with a slightly larger Premier League boost for a UK audience.",
      });
    }
  }

  // National Elo has a different scale from club Elo. Require both teams
  // to exceed 2000, ramping to the full marquee bonus at 2100.
  if (input.isNationalTeamMatch === true) {
    if ([input.homeTeamName, input.awayTeamName].some(name => String(name || "").trim().toLowerCase() === "england")) {
      components.push({
        key: "england_audience",
        label: "England audience appeal",
        score: 100,
        weight: 0,
        contribution: 8,
        detail: "England's national team adds 8 points of editorial appeal for an English UK audience; competition importance still applies.",
      });
    }
    if (input.homeElo != null && input.awayElo != null) {
      const eliteStrength = clamp((Math.min(input.homeElo, input.awayElo) - 2000) / 100, 0, 1);
      if (eliteStrength > 0) {
        components.push({
          key: "elite_international",
          label: "Elite international matchup",
          score: rounded(eliteStrength * 100),
          weight: 0,
          contribution: Math.round(eliteStrength * 6 * 10) / 10,
          detail: "Two elite national teams add up to 6 points of marquee appeal, based on the weaker team's National Elo rating.",
        });
      }
    }
  }

  if (!input.isNationalTeamMatch) addFixtureAppeal(components, input, competition, factorScores.table_stakes);
  const score = rounded(components.reduce((sum, c) => sum + c.contribution, 0));
  const availableSignals = [
    input.homeElo != null && input.awayElo != null,
    input.homeStanding != null && input.awayStanding != null,
    Boolean(String(input.stage || "").trim()),
  ].filter(Boolean).length;
  const confidence = Math.round((0.64 + availableSignals * 0.1) * 100) / 100;

  return {
    score,
    tier: tierForScore(score),
    stars: starsForScore(score),
    confidence: Math.min(0.94, confidence),
    model_version: MODEL_VERSION,
    components,
  };
}

module.exports = {
  MODEL_VERSION,
  calculateWatchability,
  tierForScore,
  starsForScore,
  qualityScore,
  balanceScore,
  tableStakesScore,
  formAndAttackScore,
  stageScore,
  eplClubDrawAdjustment,
  championshipClubStatureAdjustment,
};
