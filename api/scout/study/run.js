"use strict";
const fs = require("node:fs");
const { project, round } = require("../projection");
const { solve } = require("../planner");
const { settle, legal, counts } = require("../score");
const { accuracy } = require("../backtest");
const variants = {
  short: { window: 3 },
  eight: { window: 8 },
  ten: { window: 10 },
  decay: { decay: true },
  underlying: { underlyingWeight: 0.6 },
  noExpected: { underlyingWeight: 0 },
  minutes: { recentPrior: 1 },
  stable: { recentPrior: 12 },
  noRealised: { realisedWeight: 0 },
  moreRealised: { realisedWeight: 0.35 },
  noBonus: { bonusScale: 0 },
  clean: { defenceScale: 1.3 },
  noDC: { dcScale: 0 },
  rotation: { congestion: 0.85 },
};
const points = (p) => p.weekly[0].points;
function change(players, fn) {
  return players.map((p) => ({ ...p, weekly: [{ ...p.weekly[0], points: fn(p) }] }));
}
async function select(players, options = {}) {
  const t = performance.now();
  const [pick] = await solve(players, options);
  const squad = pick.ids.map((id) => players.find((p) => p.id === id));
  if (
    new Set(pick.ids).size !== 15 ||
    counts(squad).join() !== "0,2,5,5,3" ||
    !legal(squad.slice(0, 11)) ||
    squad.reduce((n, p) => n + p.price, 0) > 1000 ||
    squad.some((p) => squad.filter((q) => q.team === p.team).length > 3) ||
    pick.captain === pick.vice ||
    ![pick.captain, pick.vice].every((id) => pick.ids.slice(0, 11).includes(id))
  )
    throw Error("Invalid public squad");
  return { ...pick, ms: Math.round(performance.now() - t) };
}
async function searches(players) {
  const base = await select(players);
  const xi = base.ids.slice(0, 11).map((id) => players.find((p) => p.id === id));
  const risk = xi.map((p) => 1 - p.weekly[0].play);
  const light = await select(players, { benchWeights: [0, 0] });
  const deep = await select(players, { benchWeights: [0.1, 0.2] });
  const adaptive = await select(players, {
    benchWeights: [risk[0], Math.min(0.5, risk.slice(1).reduce((a, b) => a + b, 0) / 3)],
  });
  const best = (xs) => xs.reduce((a, b) => (a.points >= b.points ? a : b));
  const rerank = best([base, light, deep, adaptive]);
  const grid = await Promise.all(
    [
      [0.01, 0.04],
      [0.05, 0.13],
      [0.15, 0.3],
    ].map((benchWeights) => select(players, { benchWeights, searchSeconds: 10 })),
  );
  return { base, light, deep, adaptive, rerank, reference: best([rerank, ...grid]) };
}
function score(players, pick, actual) {
  if (players.some((p) => !Number.isFinite(actual[p.id]?.total_points))) throw Error("Incomplete outcomes");
  const live = { elements: players.map((p) => ({ id: p.id, stats: actual[p.id] })) };
  const r = settle({ players, picks: pick }, live);
  const xi = pick.ids.slice(0, 11);
  const total = (ids) => ids.reduce((n, id) => n + actual[id].total_points, 0);
  const errors = players.map((p) => ({
    pos: p.pos,
    projected: points(p),
    actual: actual[p.id].total_points,
  }));
  return {
    score: r.score,
    xi: total(xi),
    subs: total(r.used.filter((i) => !xi.includes(i))),
    missed: xi.filter((i) => !r.participated.includes(i)).length,
    captain: r.captainScore,
    projected: pick.points,
    proven: pick.proven,
    ms: pick.ms,
    ids: pick.ids,
    c: pick.captain,
    v: pick.vice,
    cost: pick.cost,
    accuracy: accuracy(errors),
    position: [1, 2, 3, 4].map((pos) => accuracy(errors.filter((e) => e.pos === pos))),
    minutesMAE: round(
      players.reduce(
        (s, p) => s + Math.abs(p.details.reduce((a, f) => a + f.minutes, 0) - actual[p.id].minutes),
        0,
      ) / players.length,
    ),
  };
}
async function run({ input, actual, ...meta }) {
  input.matchTeam = (a, b) => a === b;
  const players = project(input),
    raw = new Map(input.bootstrap.elements.map((p) => [p.id, p]));
  const models = {};
  const add = async (name, p, opts) => (models[name] = score(p, await select(p, opts), actual));
  for (const [name, pick] of Object.entries(await searches(players)))
    models[name] = score(players, pick, actual);
  for (const [name, options] of Object.entries(variants)) await add(name, project(input, options));
  for (const key of ["season", "form"])
    await add(
      key,
      change(players, (p) => (p.baselines[key] || 0) * p.details.length),
    );
  await add(
    "ownership",
    change(players, (p) => raw.get(p.id).owned / 1e6),
  );
  // Isolate hindsight from every predictive run. All scheduled players may start.
  const oracle = change(players, (p) => actual[p.id].total_points);
  for (const p of oracle) p.weekly[0].play = 1;
  await add("hindsight", oracle, { benchWeights: [0, 0], searchSeconds: 10 });
  return { ...meta, n: players.length, models };
}
if (require.main === module)
  (async () => {
    for (const file of process.argv.slice(2)) {
      const report = await run(JSON.parse(fs.readFileSync(file)));
      fs.writeFileSync(file + ".result", JSON.stringify(report));
      console.log(file);
    }
  })().catch((e) => {
    console.error(e);
    process.exitCode = 1;
  });
module.exports = { run, score, searches, variants, change, select };
