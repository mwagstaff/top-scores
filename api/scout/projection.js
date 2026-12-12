"use strict";

// Prices are integer tenths of a million. Each week keeps its own probability
// of no appearance: a missed first match in a double does not trigger a sub.
const round = (n) => Math.round(n * 1000) / 1000;
const clamp = (n, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, n));
const sum = (xs, f) => xs.reduce((s, x) => s + f(x), 0);
const num = (x) => Number(x) || 0;
const version = "scout-1";
const positions = [0, 2, 5, 5, 3],
  minimum = [0, 1, 3, 2, 1];
const percent = (x) => Math.round(x * 100) + "%";

// Build separate fixture rows, including zero minutes. Never duplicate a
// gameweek total across two matches. Use event totals only for single fixtures.
function historyRows(live, fixtures, elements) {
  const out = {};
  for (const row of live.elements) {
    const club = elements.get(row.id)?.team;
    const played = row.explain || [];
    const scheduled = fixtures.filter((f) => [f.team_h, f.team_a].includes(club));
    const ids = new Set(played.map((e) => e.fixture));
    // A double can have just one explanation if the player missed a match.
    // Trust an explicit historical club when a player has since transferred.
    if (!ids.size || scheduled.some((f) => ids.has(f.id))) {
      for (const f of scheduled) ids.add(f.id);
    }
    for (const id of ids) {
      const fixture = fixtures.find((f) => f.id === id);
      if (!fixture?.finished) continue;
      const stats = played.find((e) => e.fixture === id)?.stats || [];
      const values = Object.fromEntries(stats.map((s) => [s.identifier, num(s.value)]));
      (out[row.id] ||= []).push({
        id,
        date: fixture.kickoff_time,
        ...(ids.size === 1 ? row.stats : values),
        minutes: ids.size === 1 ? num(row.stats.minutes) : num(values.minutes),
        total_points: ids.size === 1 ? num(row.stats.total_points) : sum(stats, (s) => num(s.points)),
      });
    }
  }
  return out;
}

function context({ teams, fixtures, events, predictions, lineups, matchTeam, now }, relativeAttack) {
  const aliases = require("../fantasy_team_short_name_mappings.json");
  const names = new Map(teams.map((t) => [t.id, t]));
  const matchCache = new Map();
  const matches = (id, name) => {
    const key = id + "|" + name;
    if (matchCache.has(key)) return matchCache.get(key);
    const t = names.get(id),
      clean = (s) => String(s || "").replace(/ FC$/i, "");
    const matched =
      !!t &&
      !!name &&
      (clean(t.name) === clean(name) ||
        aliases[t.short_name] === clean(name) ||
        matchTeam(t.name, name) ||
        (!!aliases[t.short_name] && matchTeam(aliases[t.short_name], clean(name))));
    matchCache.set(key, matched);
    return matched;
  };
  const results = events
    .filter(
      (e) =>
        e.status === "finished" &&
        e.home_score != null &&
        e.away_score != null &&
        Date.parse(e.event_date) < now,
    )
    .sort((a, b) => Date.parse(b.event_date) - Date.parse(a.event_date));
  const forms = new Map();
  function form(id, home) {
    const key = id + "-" + home;
    if (forms.has(key)) return forms.get(key);

    const rows = results.flatMap((e) => {
      const h = matches(id, e.home_team);
      if (!h && !matches(id, e.away_team)) return [];
      const blend = (side, goals) =>
        Number.isFinite(e.xg?.[side]) ? 0.55 * goals + 0.45 * e.xg[side] : goals;
      const home = blend("home", e.home_score),
        away = blend("away", e.away_score);
      return [
        {
          h,
          g: h ? home : away,
          a: h ? away : home,
          result: Math.sign((e.home_score - e.away_score) * (h ? 1 : -1)),
        },
      ];
    });
    const last = rows.slice(0, 10),
      venue = rows.filter((r) => r.h === home).slice(0, 5);
    const rate = (k) =>
      (sum(last, (r) => num(r[k])) +
        sum(last.slice(0, 5), (r) => num(r[k])) +
        sum(venue, (r) => num(r[k])) +
        7) /
      (last.length + Math.min(5, last.length) + venue.length + 5);
    const value = {
      normal: relativeAttack ? (sum(last, (r) => r.g) + 5 * 1.42) / (last.length + 5) : 1.42,
      attack: rate("g"),
      against: rate("a"),
      record: last
        .slice(0, 5)
        .map((r) => (r.result > 0 ? "W" : r.result < 0 ? "L" : "D"))
        .reverse()
        .join(""),
    };
    forms.set(key, value);
    return value;
  }
  const byTeam = new Map();
  for (const f of fixtures) {
    const same = (e) => matches(f.team_h, e.home_team) && matches(f.team_a, e.away_team);
    const match = events.find(
      (e) => same(e) && Math.abs(Date.parse(e.event_date) - Date.parse(f.kickoff_time)) < 36 * 3600000,
    );
    const pred = predictions.find(
      (p) =>
        same(p.event || {}) &&
        Math.abs(Date.parse(p.event.event_date) - Date.parse(f.kickoff_time)) < 36 * 3600000,
    );
    const markets = pred?.markets;
    for (const home of [true, false]) {
      const id = home ? f.team_h : f.team_a,
        opp = home ? f.team_a : f.team_h;
      const own = form(id, home),
        other = form(opp, !home);
      const side = home ? "home" : "away",
        oppSide = home ? "away" : "home";
      const win = markets?.match_result?.["prob_" + side];
      const fallback = (a, b, h) => clamp((a.attack + b.against) / 2 + (h ? 0.15 : -0.15), 0.25, 4);
      const goals = (a, b, h, key) => {
        const base = fallback(a, b, h),
          x = markets?.expected_goals?.[key];
        if (Number.isFinite(x)) {
          const strength = win == null ? 1 : 1 + (win / 100 - 0.4) * (key === side ? 0.2 : -0.2);
          return 0.85 * x + 0.15 * base * strength;
        }
        return base * (win == null ? 1 : 1 + (win / 100 - 0.4) * (key === side ? 0.42 : -0.42));
      };
      const lineup = lineups[String(match?.id)];
      const row = {
        id: f.id,
        gw: f.event,
        date: f.kickoff_time,
        difficulty: home ? f.team_h_difficulty : f.team_a_difficulty,
        opp: names.get(opp)?.short_name + " (" + (home ? "H" : "A") + ")",
        form: own.record,
        opponentForm: other.record,
        win: win == null ? null : win / 100,
        normal: own.normal,
        goals: goals(own, other, home, side),
        against: goals(other, own, !home, oppSide),
        forecast: Number.isFinite(markets?.expected_goals?.[side]),
        lineup: lineup?.lineups?.[side],
        confirmed: lineup?.lineup_status === "confirmed",
      };
      if (!byTeam.has(id)) byTeam.set(id, []);
      byTeam.get(id).push(row);
    }
  }
  return byTeam;
}

// Offline experiments override one assumption at a time. Published forecasts use these defaults.
function project(
  input,
  {
    window = 5,
    underlyingWeight = 0.25,
    decay = false,
    recentPrior = 4,
    realisedWeight = 0.12,
    bonusScale = 1,
    defenceScale = 1,
    dcScale = 1,
    congestion = 1,
    relativeAttack = false,
    archivedDetails,
  } = {},
) {
  const { bootstrap, fixtures, history, weeks, nameScore, legacy = {} } = input;
  const teams = new Map(bootstrap.teams.map((t) => [t.id, t.short_name]));
  const schedule = context(
    {
      ...input,
      teams: bootstrap.teams,
      fixtures: fixtures.filter((f) => weeks.includes(f.event)),
    },
    relativeAttack,
  );
  // A predicted name is only evidence if it identifies one player in this club.
  for (const [team, fixtures] of schedule) {
    const squad = bootstrap.elements.filter((e) => e.team === team);
    for (const f of fixtures) {
      f.roles = new Map();
      // Offline replay uses the exact player matches resolved by the publisher.
      if (archivedDetails) {
        for (const e of squad) {
          const detail = archivedDetails.get(e.id)?.[fixtures.indexOf(f)];
          if (detail?.gw !== f.gw || detail.opponent !== f.opp)
            throw Error("Archived fixture mismatch for player " + e.id);
          if (detail.role) f.roles.set(e.id, detail.role.endsWith("starter"));
        }
        continue;
      }
      for (const [group, starting] of [
        [f.lineup?.players, true],
        [f.lineup?.substitutes, false],
      ]) {
        for (const p of group || []) {
          const candidates = squad
            .map((e) => ({ id: e.id, score: nameScore(p.name, e) }))
            .filter((x) => x.score >= 3)
            .sort((a, b) => b.score - a.score);
          if (candidates.length && candidates[0].score !== candidates[1]?.score)
            f.roles.set(candidates[0].id, starting);
        }
      }
    }
  }
  const players = bootstrap.elements
    .filter((e) => positions[e.element_type] && e.now_cost > 0)
    .map((e) => {
      const pos = e.element_type,
        rows = (history[e.id] || [])
          .slice()
          .sort((a, b) => Date.parse(b.date) - Date.parse(a.date))
          .slice(0, window);
      const weight = (i) => (decay ? window * 0.7 ** i : window - i),
        weights = rows.reduce((n, _, i) => n + weight(i), 0);
      const recent = (k) => rows.reduce((s, r, i) => s + num(r[k]) * weight(i), 0);
      const minutes = num(e.minutes),
        sample = minutes / (minutes + 270),
        recentMins = recent("minutes");
      const rate = (k, expected, prior) => {
        const long = (90 * num(e[k]) + 270 * prior) / (minutes + 270);
        const short = (90 * recent(k) + 540 * long) / (recentMins + 540);
        const underlying =
          e[expected] == null ? long : (90 * num(e[expected]) + 270 * prior) / (minutes + 270);
        const base = 0.35 * long + 0.3 * short + 0.25 * underlying + 0.1 * prior;
        return base + (underlyingWeight - 0.25) * (underlying - long);
      };
      const goals = rate("goals_scored", "expected_goals", [0, 0, 0.055, 0.18, 0.33][pos]);
      const assists = rate("assists", "expected_assists", [0, 0.005, 0.08, 0.16, 0.13][pos]);
      const games = Math.max(1, input.playedByTeam?.[e.team] || rows.length || num(e.starts));
      const startRate = clamp((num(e.starts) + 1) / (games + 2));
      const played = rows.reduce((s, r, i) => s + weight(i) * (r.minutes > 0), 0);
      const sixty = rows.reduce((s, r, i) => s + weight(i) * (r.minutes >= 60), 0);
      const role =
        e.penalties_order === 1
          ? "First-choice penalties"
          : e.direct_freekicks_order === 1
            ? "First-choice free kicks"
            : e.corners_and_indirect_freekicks_order === 1
              ? "First-choice corners / indirect free kicks"
              : null;
      const unavailable =
        (["i", "s", "u", "n"].includes(e.status) && !(e.chance_of_playing_next_round > 0)) ||
        e.chance_of_playing_next_round === 0;
      const chance = unavailable
        ? 0
        : clamp((e.chance_of_playing_next_round ?? (e.status === "d" ? 65 : 100)) / 100);
      const recentPoints = sum(rows, (r) => num(r.total_points));
      const details = [];
      const weekly = weeks.map((gw, index) => {
        let absent = 1,
          points = 0;
        const matches = (schedule.get(e.team) || []).filter((f) => f.gw === gw);
        for (const f of matches) {
          let play = (played + recentPrior * clamp(startRate + 0.16)) / (weights + recentPrior);
          let long = (sixty + recentPrior * startRate) / (weights + recentPrior);
          let roleHint = "";
          if (f.roles.has(e.id)) {
            const starting = f.roles.get(e.id),
              blend = f.confirmed ? 0.95 : 0.55;
            play = play * (1 - blend) + (starting ? 1 : 0.36) * blend;
            long = long * (1 - blend) + (starting ? 0.85 : 0.04) * blend;
            roleHint = (f.confirmed ? "Confirmed" : "Predicted") + (starting ? " starter" : " substitute");
          }
          const rest = fixtures.some(
            (g) =>
              [g.team_h, g.team_a].includes(e.team) &&
              Date.parse(f.date) > Date.parse(g.kickoff_time) &&
              Date.parse(f.date) - Date.parse(g.kickoff_time) < 72 * 3600000,
          );
          const expectedReturn = e.news?.match(
            /(?:until|return|expected back)\s+(\d{1,2} [A-Za-z]{3})\b/i,
          )?.[1];
          const year = Number(String(f.date).slice(0, 4));
          const returnDate = expectedReturn
            ? [year - 1, year, year + 1]
                .map((y) => Date.parse(expectedReturn + " " + y + " UTC"))
                .sort((a, b) => Math.abs(a - Date.parse(f.date)) - Math.abs(b - Date.parse(f.date)))[0]
            : NaN;
          const fitness =
            Number.isFinite(returnDate) && Math.abs(returnDate - Date.parse(f.date)) < 150 * 86400000
              ? Date.parse(f.date) < returnDate
                ? 0
                : Math.max(chance, 0.6)
              : index && e.status === "s"
                ? Math.max(chance, 0.65)
                : chance;
          play *= fitness * (rest ? 0.95 * congestion : 1);
          long = Math.min(play, long * fitness * (rest ? 0.91 * congestion : 1));
          const mins = 84 * long + 24 * (play - long),
            share = mins / 90;
          const cs = Math.exp(-f.against);
          const attack =
            ((goals * [0, 10, 6, 5, 4][pos] +
              assists * 3 +
              (e.penalties_order === 1 ? 0.12 : role ? 0.04 : 0)) *
              f.goals) /
            f.normal;
          const conceded = pos <= 2 ? f.against / 2 - (1 - Math.exp(-2 * f.against)) / 4 : 0;
          const saves =
            pos === 1
              ? (rate("saves", "saves", 2.8) * clamp(f.against / 1.4, 0.7, 1.4)) / 4.1 +
                rate("penalties_saved", "penalties_saved", 0.01) * 5
              : 0;
          const threshold = pos === 2 ? 10 : 12;
          const dc =
            pos === 1
              ? 0
              : (2 *
                  (rows.filter((r) => num(r.defensive_contribution) >= threshold).length +
                    2 *
                      clamp(
                        (num(e.defensive_contribution) * 90) / Math.max(90, minutes) / threshold - 0.43,
                        0,
                        0.8,
                      ))) /
                (rows.length + 2);
          const deductions =
            rate("yellow_cards", "yellow_cards", 0.13) +
            3 * rate("red_cards", "red_cards", 0.005) +
            2 * (rate("own_goals", "own_goals", 0) + rate("penalties_missed", "penalties_missed", 0));
          const bps = rate("bps", "bps", 12);
          const bonus = 0.9 * rate("bonus", "bonus", 0.22) + 0.1 * clamp((bps - 10) / 24, 0, 1.5);
          const appearance = play + long,
            defence =
              defenceScale * long * cs * [0, 4, 4, 1, 0][pos] + share * (saves + dcScale * dc - conceded);
          const model = appearance + defence + share * (attack + bonusScale * bonus - deductions);
          // A modest blend with realised returns picks up effects the component
          // model misses. Scale by expected minutes and shrink small samples.
          const realised = rate("total_points", "total_points", 3) * share;
          const estimate = model + realisedWeight * sample * (realised - model);
          const official = Number(
            index === 0
              ? bootstrap.events.find((w) => w.id === gw)?.is_current
                ? e.ep_this
                : e.ep_next
              : NaN,
          );
          const fallback =
            !rows.length &&
            !minutes &&
            !f.forecast &&
            Number.isFinite(official) &&
            official > 0 &&
            fitness > 0;
          const score = fallback ? official / matches.length : estimate;
          points += score;
          absent *= 1 - play;
          details.push({
            gw,
            opponent: f.opp,
            difficulty: f.difficulty,
            points: round(score),
            minutes: Math.round(mins),
            win: f.win,
            clean: round(cs),
            role: roleHint,
            forecast: f.forecast,
            form: f.form,
            opposition: f.opponentForm,
            fallback,
          });
        }
        return { points: round(points), play: round(1 - absent), blank: matches.length === 0 };
      });
      const first = details.filter((f) => f.gw === weeks[0]);
      const official = bootstrap.events.find((w) => w.id === weeks[0])?.is_current ? e.ep_this : e.ep_next;
      return {
        id: e.id,
        name: e.web_name,
        full: [e.first_name, e.second_name].join(" ").trim() || e.web_name,
        code: e.code || 0,
        club: teams.get(e.team) || "?",
        team: e.team,
        pos,
        price: e.now_cost,
        unavailable,
        available:
          (weekly[0].play > 0 || (weekly[0].blank && !unavailable)) &&
          e.can_select !== false &&
          e.can_transact !== false &&
          !e.removed,
        selectable: e.can_select !== false && e.can_transact !== false && !e.removed,
        weekly,
        details,
        confidence:
          sample > 0.6 && first.length && first.every((f) => f.forecast) && chance === 1
            ? "High"
            : rows.length >= 3 && chance > 0
              ? "Medium"
              : "Low",
        reasons: [
          rows.length
            ? recentPoints +
              " points in last " +
              rows.length +
              " team matches · " +
              rows.filter((r) => r.minutes >= 60).length +
              " with 60+ minutes"
            : "Limited recent match history",
          num(e.total_points) + " season points · " + num(e.points_per_game) + " per appearance",
          num(e.goals_scored) +
            " goals · " +
            num(e.assists) +
            " assists · " +
            num(e.expected_goals).toFixed(1) +
            " xG · " +
            num(e.expected_assists).toFixed(1) +
            " xA",
          num(e.bonus) + " bonus points · " + num(e.defensive_contribution) + " defensive contributions",
          official != null && official !== ""
            ? "Official FPL projection · " + num(official).toFixed(1)
            : null,
          role,
          e.news,
          percent(chance) + " availability estimate",
          first.length ? null : "No scheduled fixture this gameweek",
        ].filter(Boolean),
        baselines: {
          official: official == null || official === "" ? null : num(official),
          season: num(e.points_per_game),
          form: rows.length ? recentPoints / rows.length : null,
          legacy: legacy[e.id] ?? null,
        },
      };
    });
  return players;
}
module.exports = { project, historyRows, version, positions, minimum, round, sum };
