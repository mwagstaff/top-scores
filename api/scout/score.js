"use strict";
const { positions, minimum, sum, round } = require("./projection");
const permute = (xs) =>
  xs.length < 2
    ? [xs]
    : xs.flatMap((x, i) => permute(xs.filter((_, j) => i !== j)).map((rest) => [x, ...rest]));
const counts = (xs) => positions.map((_, i) => xs.filter((p) => p.pos === i).length);
const legal = (xs) =>
  xs.length === 11 && minimum.every((n, i) => counts(xs)[i] >= n && counts(xs)[i] <= positions[i]);
const shape = (xs) => counts(xs).slice(2).join("-");
const rules = new Map();
// For a given number of absences per position, find the highest-priority
// eligible subset of the playing substitutes. Non-playing unfilled slots
// retain their original positions for formation purposes.
function replacements(start, missing, bench, playing) {
  const key =
    (((((((start[2] * 6 + start[3]) * 6 + missing[2]) * 6 + missing[3]) * 4 + missing[4]) * 5 + bench[0]) *
      5 +
      bench[1]) *
      5 +
      bench[2]) *
      8 +
    playing;
  if (rules.has(key)) return rules.get(key);
  for (const mask of [7, 3, 5, 6, 1, 2, 4, 0]) {
    if ((mask & playing) !== mask) continue;
    const next = start.slice();
    bench.forEach((p, i) => {
      if (mask & (1 << i)) next[p]++;
    });
    const added = next.reduce((s, n, i) => s + n - start[i], 0);
    const canRemove = sum([2, 3, 4], (i) => Math.min(missing[i], next[i] - minimum[i]));
    const mustRemove = next.every((n, i) => n - missing[i] <= positions[i]);
    if (canRemove >= added && mustRemove) {
      rules.set(key, mask);
      return mask;
    }
  }
  return 0;
}
function absenceCases(xi, w) {
  let cases = new Map([[0, 1]]);
  for (const p of xi.filter((p) => p.pos !== 1)) {
    const play = p.weekly[w].play,
      unit = 10 ** (p.pos - 2),
      next = new Map();
    for (const [key, prob] of cases) {
      if (play) next.set(key, (next.get(key) || 0) + prob * play);
      if (play < 1) next.set(key + unit, (next.get(key + unit) || 0) + prob * (1 - play));
    }
    cases = next;
  }
  return [...cases]
    .filter(([key, prob]) => key && prob > 1e-9)
    .map(([n, prob]) => [[0, 0, n % 10, Math.floor(n / 10) % 10, Math.floor(n / 100)], prob]);
}
function benchValue(xi, bench, w, cases = absenceCases(xi, w)) {
  const keeper = bench[0],
    out = bench.slice(1),
    start = counts(xi),
    pos = out.map((p) => p.pos);
  let value = (1 - xi.find((p) => p.pos === 1).weekly[w].play) * keeper.weekly[w].points;
  for (let mask = 1; mask < 8; mask++) {
    let prob = 1;
    out.forEach((p, i) => {
      const q = p.weekly[w].play;
      prob *= mask & (1 << i) ? q : 1 - q;
    });
    if (!prob) continue;
    for (const [missing, weight] of cases) {
      const used = replacements(start, missing, pos, mask);
      for (let i = 0; i < 3; i++)
        if (used & (1 << i)) {
          const v = out[i].weekly[w];
          value += (weight * prob * v.points) / v.play;
        }
    }
  }
  return value;
}
function lineup(xi, bench, w = 0, chip = "", captain, vice, fixed = false) {
  const pts = (p) => p.weekly[w].points;
  const ranked = xi.slice().sort((a, b) => pts(b) - pts(a) || a.id - b.id);
  let best = -Infinity,
    c,
    v;
  for (const a of ranked)
    for (const b of ranked) {
      if (a === b || (captain && a.id !== captain) || (vice && b.id !== vice)) continue;
      const gain = pts(a) + (1 - a.weekly[w].play) * pts(b);
      if (gain > best) {
        best = gain;
        c = a.id;
        v = b.id;
      }
    }
  if (!c) throw new Error("Choose two different starters as captain and vice-captain.");
  let extra = 0,
    order = bench;
  if (chip === "bboost") extra = sum(bench, pts);
  else if (fixed) extra = benchValue(xi, bench, w);
  else {
    const cases = absenceCases(xi, w);
    extra = -Infinity;
    for (const sequence of permute(bench.slice(1))) {
      const candidate = [bench[0], ...sequence],
        value = benchValue(xi, candidate, w, cases);
      if (value > extra) {
        extra = value;
        order = candidate;
      }
    }
  }
  const bonus = best * (chip === "3xc" ? 2 : 1);
  return {
    ids: [...xi, ...order].map((p) => p.id),
    captain: c,
    vice: v,
    formation: shape(xi),
    chip,
    cost: sum([...xi, ...bench], (p) => p.price),
    points: round(sum(xi, pts) + bonus + extra),
    benchPoints: round(extra),
    captainPoints: round(bonus),
  };
}
// Re-evaluate legal XIs of the selected 15 with the full probabilistic score.
// The solver uses a linear bench approximation to choose the squad itself.
function bestXI(squad, w = 0, chip = "", starts = [], captain) {
  const players = squad.slice().sort((a, b) => a.pos - b.pos || a.id - b.id);
  const options = [];
  for (const g of players.filter((p) => p.pos === 1))
    for (let a = 2; a < 13; a++)
      for (let b = a + 1; b < 14; b++)
        for (let d = b + 1; d < 15; d++) {
          const bench = [g, players[a], players[b], players[d]];
          if (bench.some((p) => starts.includes(p.id) || p.id === captain)) continue;
          const xi = players.filter((p) => !bench.includes(p));
          if (!legal(xi)) continue;
          const score = (p) => p.weekly[w].points;
          const raw =
            sum(xi, score) +
            (chip === "bboost" ? sum(bench, score) : 0) +
            Math.max(...xi.filter((p) => !captain || p.id === captain).map(score)) * (chip === "3xc" ? 2 : 1);
          options.push({ xi, bench, raw });
        }
  options.sort((a, b) => b.raw - a.raw);
  let best;
  for (const { xi, bench } of options) {
    if (best) {
      const possible =
        chip === "bboost"
          ? 0
          : (1 - xi[0].weekly[w].play) * Math.max(0, bench[0].weekly[w].points) +
            sum(xi.slice(1), (p) => 1 - p.weekly[w].play) *
              Math.max(0, ...bench.slice(1).map((p) => p.weekly[w].points / (p.weekly[w].play || 1)));
      const bonus = Math.max(
        ...xi
          .filter((p) => !captain || p.id === captain)
          .map(
            (p) =>
              p.weekly[w].points +
              (1 - p.weekly[w].play) * Math.max(...xi.filter((q) => q !== p).map((q) => q.weekly[w].points)),
          ),
      );
      if (
        sum(chip === "bboost" ? squad : xi, (p) => p.weekly[w].points) +
          bonus * (chip === "3xc" ? 2 : 1) +
          possible <
        best.points - 0.001
      )
        continue;
    }
    const pick = lineup(xi, bench, w, chip, captain);
    if (!best || pick.points > best.points) best = pick;
  }
  if (!best) throw new Error("These starting locks cannot form a valid XI.");
  return best;
}
function settle(snapshot, live, average) {
  const stats = new Map(live.elements.map((e) => [e.id, e.stats]));
  const byID = new Map(snapshot.players.map((p) => [p.id, p]));
  const s = snapshot.picks,
    squad = s.ids.map((id) => byID.get(id)),
    xi = squad.slice(0, 11),
    bench = squad.slice(11);
  const played = (p) => {
    const t = stats.get(p.id);
    return !!(t?.minutes || t?.yellow_cards || t?.red_cards);
  };
  const missing = counts(xi.filter((p) => !played(p)));
  missing[1] = 0;
  const mask = replacements(
    counts(xi),
    missing,
    bench.slice(1).map((p) => p.pos),
    bench.slice(1).reduce((m, p, i) => m | (played(p) ? 1 << i : 0), 0),
  );
  const used = [
    ...xi.filter(played),
    ...bench.filter((p, i) => (i ? mask & (1 << (i - 1)) : missingKeeper(p))),
  ];
  function missingKeeper(p) {
    return played(p) && !played(xi.find((x) => x.pos === 1));
  }
  const captain = played(byID.get(s.captain)) ? s.captain : s.vice;
  const actual = Object.fromEntries(snapshot.players.map((p) => [p.id, stats.get(p.id)?.total_points || 0]));
  const score = sum(used, (p) => actual[p.id] * (p.id === captain ? 2 : 1));
  const errors = {};
  for (const key of ["scout", "official", "season", "form", "legacy"]) {
    const sample = snapshot.players.filter(
      (p) => stats.has(p.id) && (key === "scout" || Number.isFinite(p.baselines[key])),
    );
    const delta = (p) => (key === "scout" ? p.weekly[0].points : p.baselines[key]) - actual[p.id];
    errors[key] = {
      n: sample.length,
      mae: sample.length ? round(sum(sample, (p) => Math.abs(delta(p))) / sample.length) : null,
      bias: sample.length ? round(sum(sample, delta) / sample.length) : null,
    };
  }
  return {
    score,
    average,
    actual,
    participated: snapshot.players.filter(played).map((p) => p.id),
    used: used.map((p) => p.id),
    captain,
    captainScore: used.some((p) => p.id === captain) ? 2 * actual[captain] : 0,
    errors,
  };
}
module.exports = { bestXI, lineup, legal, settle, counts, replacements };
