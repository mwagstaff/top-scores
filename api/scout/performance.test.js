"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { scoutPerformance } = require("./performance");
const ids = Array.from({ length: 22 }, (_, i) => i + 1);
const selection = (gw) => ({
  season: "2026",
  weeks: [gw],
  revision: "locked",
  deadline: "deadline",
  standard: { ids: ids.slice(0, 15), points: 63 },
});
const result = { score: 60, actual: Object.fromEntries(ids.map((id) => [id, id <= 11 ? 3 : 0])) };
const ff = { selection: { ids: ids.slice(11), preDeadline: false } };
const pl = { selection: { ids: ids.slice(0, 11), preDeadline: true } };
function reports(entries) {
  return new Map(
    entries.map(([gw, experts]) => ["2026-" + gw + "-locked", { deadline: "deadline", experts }]),
  );
}
test("weekly and cumulative comparisons use raw starting XIs and each expert's matched weeks", () => {
  const { rows, expertTotals } = scoutPerformance(
    [3, 2, 1].map(selection),
    new Map([
      [1, result],
      [2, result],
    ]),
    reports([
      [1, { FFScout: ff, PL: pl }],
      [2, { FFScout: ff }],
      [3, { PL: pl }],
    ]),
  );
  assert.deepEqual(rows[0].experts.PL, { retrospective: false });
  assert.equal(rows[1].experts.PL, undefined);
  assert.equal(rows[2].score, 60);
  assert.deepEqual(rows[2].experts.FFScout, { scout: 33, expert: 0, retrospective: true });
  assert.deepEqual(expertTotals, {
    FFScout: { scout: 66, expert: 0, weeks: 2, retrospective: 2 },
    PL: { scout: 33, expert: 33, weeks: 1, retrospective: 0 },
  });
});
test("wrong revisions, duplicates and missing outcomes cannot affect totals or hide normal history", () => {
  const data = reports([
    [1, { PL: pl }],
    [2, { PL: { selection: { ids: Array(11).fill(1) } } }],
    [3, { FFScout: ff }],
  ]);
  const weeks = [selection(1), selection(2), selection(3)];
  weeks[0].revision = "changed";
  const partial = { ...result, actual: { ...result.actual, 22: undefined } };
  const { rows, expertTotals } = scoutPerformance(
    weeks,
    new Map([
      [1, result],
      [2, result],
      [3, partial],
    ]),
    data,
  );
  assert.deepEqual(expertTotals, {});
  assert.deepEqual(
    rows.map((r) => r.score),
    [60, 60, 60],
  );
});
