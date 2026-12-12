"use strict";
const { gunzipSync } = require("node:zlib");
const { project } = require("../projection");
const { change, select } = require("./run");

function replay(s, doc) {
  if (!doc || doc.revision !== s.revision || doc.version !== s.version)
    throw Error("Missing matching archived forecast inputs");
  const raw = JSON.parse(gunzipSync(doc.compressed));
  const gw = s.weeks[0];
  if (raw.weeks[0] !== gw) throw Error("Archived gameweek mismatch");
  const input = { ...raw, weeks: [gw], matchTeam: (a, b) => a === b };
  const archivedDetails = new Map(s.players.map((p) => [p.id, p.details.filter((d) => d.gw === gw)]));
  const forecast = (options) => project(input, { archivedDetails, ...options });
  const published = new Map(s.players.map((p) => [p.id, p.weekly[0]]));
  const baseline = forecast();
  if (baseline.length !== published.size) throw Error("Archived player count mismatch");
  for (const p of baseline) {
    const expected = published.get(p.id);
    if (expected?.points !== p.weekly[0].points || expected.play !== p.weekly[0].play)
      throw Error("Cannot reproduce published forecast for player " + p.id);
  }
  return forecast;
}

function captaincy(standard, players) {
  // Preserve the replay's input-order tie break, including when the captain is certain to play.
  const xi = players.filter((p) => standard.ids.slice(0, 11).includes(p.id));
  let best = -Infinity,
    captain,
    vice;
  for (const c of xi)
    for (const v of xi) {
      if (c === v) continue;
      const bonus = c.weekly[0].points + (1 - c.weekly[0].play) * v.weekly[0].points;
      if (bonus > best) {
        best = bonus;
        captain = c.id;
        vice = v.id;
      }
    }
  if (xi.length !== 11 || !Number.isFinite(best)) throw Error("Incomplete captain pool");
  return {
    ids: standard.ids,
    cost: standard.cost,
    formation: standard.formation,
    captain,
    vice,
    captainPoints: best,
  };
}

const alternatives = {
  captaincy: async (s, load) =>
    captaincy(s.standard, (await load())({ window: 10, underlyingWeight: 0.45, recentPrior: 12 })),
  relativeFixtures: async (s, load) => select((await load())({ relativeAttack: true })),
  legacyBlend: async (s) => {
    if (!s.players.every((p) => Number.isFinite(p.baselines.legacy)))
      throw Error("Incomplete legacy forecasts");
    return select(change(s.players, (p) => (p.weekly[0].points + p.baselines.legacy) / 2));
  },
};
module.exports = { alternatives, replay, captaincy };
