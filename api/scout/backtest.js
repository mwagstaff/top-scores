"use strict";
// Offline evaluation. Only score archived, timestamped forecasts. Never fill
// missing historical prices, injuries or forecasts with current information.
const { solve } = require("./planner");
const { settle } = require("./score");
const { round } = require("./projection");

function accuracy(rows) {
  if (!rows.length) return { n: 0 };
  const errors = rows.map((r) => r.projected - r.actual);
  const mean = (fn) => errors.reduce((s, x) => s + fn(x), 0) / errors.length;
  return {
    n: rows.length,
    mae: round(mean(Math.abs)),
    bias: round(mean((x) => x)),
    rmse: round(Math.sqrt(mean((x) => x * x))),
  };
}
async function evaluate(snapshot, result) {
  if (Date.parse(snapshot.updated) >= Date.parse(snapshot.deadline) || !result?.participated)
    throw Error("Missing pre-deadline or participation evidence.");
  const played = new Set(result.participated);
  const live = {
    elements: snapshot.players.map((p) => ({
      id: p.id,
      stats: { minutes: played.has(p.id) ? 1 : 0, total_points: result.actual[p.id] },
    })),
  };
  const comparisons = {};
  for (const model of ["scout", "official", "season", "form", "legacy"]) {
    const estimate = (p) => (model === "scout" ? p.weekly[0].points : p.baselines[model]);
    const sample = snapshot.players.filter((p) => Number.isFinite(estimate(p)));
    const rows = sample.map((p) => ({
      pos: p.pos,
      projected: estimate(p),
      actual: result.actual[p.id],
      minutes: p.details.filter((f) => f.gw === snapshot.weeks[0]).reduce((s, f) => s + f.minutes, 0),
    }));
    const grouped = (key) =>
      Object.fromEntries(
        [...new Set(rows.map(key))].map((k) => [k, accuracy(rows.filter((r) => key(r) === k))]),
      );
    let score = null;
    if (model === "scout") score = result.score;
    else if (sample.length) {
      // Same eligibility, budget and solver. Only the point forecasts change.
      const candidates = sample.map((p) => ({ ...p, weekly: [{ ...p.weekly[0], points: estimate(p) }] }));
      try {
        const [picks] = await solve(candidates);
        score = settle({ ...snapshot, picks }, live, result.average).score;
      } catch (e) {
        if (e.status !== 422) throw e;
      }
    }
    comparisons[model] = {
      ...accuracy(rows),
      partial: sample.length !== snapshot.players.length,
      score,
      position: grouped((r) => ["", "GK", "DEF", "MID", "FWD"][r.pos]),
      projected: grouped((r) => (r.projected < 2 ? "under2" : r.projected < 5 ? "2to5" : "5plus")),
      minutes: grouped((r) => (r.minutes < 30 ? "under30" : r.minutes < 60 ? "30to60" : "60plus")),
    };
  }
  return { season: snapshot.season, gw: snapshot.weeks[0], version: snapshot.version, comparisons };
}
async function main() {
  const mongo = require("../mongo_client");
  try {
    const db = await mongo.getDb();
    if (!db) throw Error("Scout backtesting requires the configured Mongo database.");
    const reports = [];
    for await (const result of db.collection("fantasy_scout_results").find({}).sort({ season: 1, gw: 1 })) {
      const snapshot = await db.collection("fantasy_scout_selections").findOne({ _id: result._id });
      if (!snapshot || !result.participated) {
        reports.push({ id: result._id, partial: true });
        continue;
      }
      reports.push(await evaluate(snapshot, result));
    }
    console.log(JSON.stringify(reports, null, 2));
  } finally {
    await mongo.closeMongoConnection();
  }
}
if (require.main === module)
  main().catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  });
module.exports = { accuracy, evaluate };
