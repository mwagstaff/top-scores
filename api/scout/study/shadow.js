"use strict";
// Optional local evaluator. The database handle is only used for reads.
const fs = require("node:fs"),
  path = require("node:path");
const { searches, change, select } = require("./run");
const { alternatives, replay } = require("./alternatives");
const { settle } = require("../score");

function validate(s) {
  if (!(Date.parse(s.updated) < Date.parse(s.deadline)) || !s.revision || !s.standard)
    throw Error("Missing valid deadline evidence");
}
async function candidates(s) {
  validate(s);
  const picks = { published: s.standard, ...(await searches(s.players)) };
  const coverage = {};
  for (const key of ["official", "legacy", "season", "form"]) {
    const pool = s.players.filter((p) => Number.isFinite(p.baselines[key]));
    coverage[key] = [pool.length, s.players.length];
    if (!pool.length) continue;
    try {
      picks[key] = await select(change(pool, (p) => p.baselines[key]));
    } catch (e) {
      if (e.status !== 422) throw e;
    }
  }
  if (coverage.official[0] === s.players.length) {
    const blended = change(s.players, (p) => (p.weekly[0].points + p.baselines.official) / 2);
    picks.blend = await select(blended);
  }
  return {
    revision: s.revision,
    version: s.version,
    updated: s.updated,
    deadline: s.deadline,
    generated: new Date().toISOString(),
    coverage,
    picks,
  };
}
function sameTeam(a, b) {
  return a.captain === b.captain && a.vice === b.vice && a.ids.join() === b.ids.join();
}
function grade(s, frozen, r, experts = {}) {
  validate(s);
  if (
    frozen.revision !== s.revision ||
    frozen.deadline !== s.deadline ||
    !sameTeam(frozen.picks.published, s.standard) ||
    !Array.isArray(r.participated) ||
    s.players.some((p) => !Number.isFinite(r.actual?.[p.id]))
  )
    throw Error("Incomplete or mismatched result");
  const played = new Set(r.participated);
  const live = {
    elements: s.players.map((p) => ({
      id: p.id,
      stats: { minutes: played.has(p.id) ? 1 : 0, total_points: r.actual[p.id] },
    })),
  };
  const xi = (ids) => ids.slice(0, 11).reduce((sum, id) => sum + r.actual[id], 0);
  const scores = {};
  for (const [key, picks] of Object.entries(frozen.picks)) {
    const v = settle({ ...s, picks }, live, r.average);
    scores[key] = {
      score: v.score,
      xi: xi(picks.ids),
      captain: v.captainScore,
      subs: v.score - xi(picks.ids) - v.captainScore / 2,
    };
  }
  if (scores.published.score !== r.score) throw Error("Published settlement disagrees");
  const comparisons = [];
  for (const [source, entry] of Object.entries(experts)) {
    const latest = entry.history?.at(-1);
    if (
      !latest ||
      latest.ids.length !== 11 ||
      new Set(latest.ids).size !== 11 ||
      latest.ids.some((id) => !Number.isFinite(r.actual[id]))
    )
      continue;
    const points = xi(latest.ids);
    comparisons.push({
      source,
      ...latest,
      xi: points,
      publishedXI: scores.published.xi,
      vsPublishedXI: points - scores.published.xi,
    });
  }
  const errors = settle({ ...s, picks: s.standard }, live, r.average).errors;
  return {
    errors,
    revision: s.revision,
    preDeadline: Date.parse(frozen.generated) < Date.parse(s.deadline),
    average: r.average,
    scores,
    comparisons,
  };
}
function write(file, value, immutable = false) {
  const tmp = file + "." + process.pid + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(value, null, 2) + "\n", { mode: 0o600 });
  if (!immutable) return fs.renameSync(tmp, file);
  try {
    fs.linkSync(tmp, file);
  } catch (e) {
    if (e.code !== "EEXIST") throw e;
  } finally {
    fs.unlinkSync(tmp);
  }
}
// Independent immutable files allow adding experiments to an already frozen revision.
async function capture(dir, key, s, fetchInput) {
  const folder = path.join(dir, "alternatives");
  fs.mkdirSync(folder, { recursive: true });
  let forecast;
  const load = () => (forecast ??= fetchInput().then((doc) => replay(s, doc)));
  const picks = {},
    evidence = {};
  for (const [name, calculate] of Object.entries(alternatives)) {
    try {
      const file = path.join(folder, key + "-" + name + ".json");
      if (!fs.existsSync(file)) {
        const pick = await calculate(s, load);
        write(
          file,
          { key, deadline: s.deadline, published: s.standard, pick, generated: new Date().toISOString() },
          true,
        );
      }
      const saved = JSON.parse(fs.readFileSync(file));
      if (
        saved.key !== key ||
        saved.deadline !== s.deadline ||
        !sameTeam(saved.published, s.standard) ||
        !Number.isFinite(Date.parse(saved.generated))
      )
        throw Error("Alternative archive mismatch");
      picks[name] = saved.pick;
      evidence[name] = {
        generated: saved.generated,
        preDeadline: Date.parse(saved.generated) < Date.parse(s.deadline),
      };
    } catch (e) {
      evidence[name] = { error: e.message };
      console.error(key, name, e.message);
    }
  }
  return { picks, evidence };
}
async function record(dir, s, result, experts = {}, fetchInput) {
  validate(s);
  // The publisher refreshes updated even when the hashed inputs and picks are identical.
  const key = [s.season, s.weeks[0], s.revision].join("-");
  if (!/^[a-zA-Z0-9_-]+$/.test(key)) throw Error("Invalid archive key");
  fs.mkdirSync(dir, { recursive: true });
  const extra = fetchInput ? await capture(dir, key, s, fetchInput) : null;
  const file = path.join(dir, key + ".json");
  if (!fs.existsSync(file)) {
    // Preserve evidence from earlier versions that keyed by publication time.
    const prior = fs
      .readdirSync(dir)
      .filter((n) => n.startsWith(key + "-") && n.endsWith(".json"))
      .sort()[0];
    write(file, prior ? JSON.parse(fs.readFileSync(path.join(dir, prior))) : await candidates(s), true);
  }
  const frozen = JSON.parse(fs.readFileSync(file));
  if (
    frozen.revision !== s.revision ||
    frozen.deadline !== s.deadline ||
    !sameTeam(frozen.picks.published, s.standard)
  )
    throw Error("Archived picks disagree with publication");
  if (extra) Object.assign(frozen.picks, extra.picks);
  const info = {
    key,
    ...(extra && { alternatives: extra.evidence }),
    experts: Object.fromEntries(
      Object.entries(experts).map(([source, { history, ...status }]) => [
        source,
        { ...status, selection: history.at(-1) },
      ]),
    ),
    season: s.season,
    gw: s.weeks[0],
    deadline: s.deadline,
    updated: s.updated,
    generated: frozen.generated,
    preDeadline: Date.parse(frozen.generated) < Date.parse(s.deadline),
  };
  if (!result) return { ...info, status: "awaiting settlement" };
  return { ...info, status: "settled", ...grade(s, frozen, result, experts) };
}
function totals(reports) {
  const out = { prospective: {}, retrospective: {}, expertXI: { prospective: {}, retrospective: {} } };
  for (const r of reports) {
    if (!r.scores) continue;
    for (const expert of r.comparisons || []) {
      const group = expert.preDeadline ? out.expertXI.prospective : out.expertXI.retrospective;
      const row = (group[expert.source] ??= {
        weeks: 0,
        expertPoints: 0,
        publishedPoints: 0,
        vsPublishedXI: 0,
        wins: 0,
        ties: 0,
        losses: 0,
      });
      row.weeks++;
      row.expertPoints += expert.xi;
      row.publishedPoints += expert.publishedXI;
      row.vsPublishedXI += expert.vsPublishedXI;
      row[expert.vsPublishedXI > 0 ? "wins" : expert.vsPublishedXI < 0 ? "losses" : "ties"]++;
    }
    for (const [name, v] of Object.entries(r.scores)) {
      const early = r.alternatives?.[name]?.preDeadline ?? r.preDeadline;
      const group = early ? out.prospective : out.retrospective;
      const row = (group[name] ??= { weeks: 0, points: 0, vsPublished: 0, wins: 0, ties: 0, losses: 0 });
      const delta = v.score - r.scores.published.score;
      row.weeks++;
      row.points += v.score;
      row.vsPublished += delta;
      row[delta > 0 ? "wins" : delta < 0 ? "losses" : "ties"]++;
    }
  }
  return out;
}
async function refresh(db, dir, cache) {
  const selections = db.collection("fantasy_scout_selections"),
    results = db.collection("fantasy_scout_results");
  const reports = [];
  let delay = 60000;
  const stamps = new Map(
    (await results.find({}, { projection: { updated_at: 1 } }).toArray()).map((r) => [r._id, r.updated_at]),
  );
  for await (const meta of selections
    .find({}, { projection: { updated: 1, revision: 1, deadline: 1 } })
    .sort({ deadline: -1 })) {
    const id = meta._id,
      remaining = Date.parse(meta.deadline) - Date.now();
    if (remaining > 0 && remaining < 15 * 60000) delay = 2000;
    try {
      const file = path.join(dir, "experts-" + id + ".json");
      const modified = fs.existsSync(file) ? fs.statSync(file).mtimeMs : null;
      const token = JSON.stringify([meta.updated, meta.revision, stamps.has(id), stamps.get(id), modified]);
      if (cache.get(id)?.token !== token) {
        const s = await selections.findOne({ _id: id });
        const r = await results.findOne({ _id: id });
        let experts = {};
        if (modified)
          try {
            experts = JSON.parse(fs.readFileSync(file));
          } catch (e) {
            console.error(id, "Expert file unavailable", e.message);
          }
        const report = await record(dir, s, r, experts, () =>
          db
            .collection("fantasy_scout_projections")
            .findOne({ _id: id + "-" + s.revision }, { promoteBuffers: true }),
        );
        const incomplete = Object.values(report.alternatives).some((v) => v.error);
        cache.set(id, { token: incomplete ? null : token, report });
        console.log(id, report.status, report.key, report.preDeadline ? "pre-deadline" : "retrospective");
      }
      reports.push(cache.get(id).report);
    } catch (e) {
      console.error(id, e.message);
      reports.push({ id, status: "error", message: e.message });
    }
  }
  fs.mkdirSync(dir, { recursive: true });
  write(path.join(dir, "results.json"), reports);
  write(path.join(dir, "totals.json"), totals(reports));
  return delay;
}
async function main() {
  const [dir, mode, file] = process.argv.slice(2);
  if (!dir) throw Error("Supply a local output directory");
  if (mode === "--snapshot") {
    console.log(await record(dir, JSON.parse(fs.readFileSync(file))));
    return;
  }
  const { MongoClient } = require("mongodb");
  const client = new MongoClient(process.env.MONGODB_URI_TOP_SCORES);
  try {
    const db = client.db("top_scores");
    const cache = new Map();
    do {
      const delay = await refresh(db, dir, cache);
      if (mode === "--watch") await new Promise((resolve) => setTimeout(resolve, delay));
    } while (mode === "--watch");
  } finally {
    await client.close();
  }
}
if (require.main === module)
  main().catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  });
module.exports = { record, grade, candidates, refresh, totals };
