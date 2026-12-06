"use strict";
const fs = require("node:fs/promises");
const path = require("node:path");
const os = require("node:os");

// The evaluator atomically replaces this report. Expose only settled, matching
// public XIs, never internal model results, player IDs or collection errors.
async function readEvaluations() {
  const dir =
    process.env.SCOUT_EVALUATION_DIR ||
    path.join(os.homedir(), ".local/share/top-scores-scout-evaluation/data");
  try {
    const reports = JSON.parse(await fs.readFile(path.join(dir, "results.json"), "utf8"));
    return new Map(reports.filter((r) => r?.key).map((r) => [r.key, r]));
  } catch (error) {
    if (error.code !== "ENOENT") console.warn("[Scout] Expert comparisons unavailable", error.message);
    return new Map();
  }
}

function summary(s, r) {
  return {
    season: s.season,
    gw: s.weeks[0],
    deadline: s.deadline,
    projected: s.standard.points,
    score: r?.score ?? null,
    average: r?.average ?? null,
    captainScore: r?.captainScore ?? null,
    errors: r?.errors || null,
    version: s.version,
  };
}

function scoutPerformance(selections, results, evaluations) {
  const expertTotals = {};
  const rows = selections.map((s) => {
    const gw = s.weeks[0],
      result = results.get(gw);
    const row = summary(s, result);
    const report = evaluations.get([s.season, gw, s.revision].join("-"));
    if (!report || report.deadline !== s.deadline) return row;
    row.experts = {};
    for (const source of ["FFScout", "PL"]) {
      const pick = report.experts?.[source]?.selection;
      if (!Array.isArray(pick?.ids) || pick.ids.length !== 11 || new Set(pick.ids).size !== 11) continue;
      const retrospective = pick.preDeadline !== true;
      if (row.score == null) {
        row.experts[source] = { retrospective };
        continue;
      }
      // Score both sides from the same final outcome, including later corrections.
      const ours = s.standard.ids.slice(0, 11);
      if (ours.length !== 11 || ![...ours, ...pick.ids].every((id) => Number.isFinite(result.actual?.[id])))
        continue;
      const points = (ids) => ids.reduce((n, id) => n + result.actual[id], 0);
      const scout = points(ours),
        expert = points(pick.ids);
      row.experts[source] = { scout, expert, retrospective };
      const total = (expertTotals[source] ??= { scout: 0, expert: 0, weeks: 0, retrospective: 0 });
      total.scout += scout;
      total.expert += expert;
      total.weeks++;
      if (retrospective) total.retrospective++;
    }
    return row;
  });
  return { rows, expertTotals };
}
module.exports = { readEvaluations, scoutPerformance, summary };
