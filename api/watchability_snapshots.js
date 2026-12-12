"use strict";

const collection = "bsd_watchability_snapshots";

// A rearranged fixture gets a new pre-match window. Display names may change.
function snapshotKey(match) {
  return match.match_details_id ? [match.match_details_id, match.date, match.time].join("|") : null;
}

function createSnapshots({ read, save, cache, score, kickoff, started }) {
  const persisted = new Map();
  let running = false;

  async function restore(matches) {
    const ids = matches.map(snapshotKey).filter(Boolean);
    if (!ids.length) return;
    for (const row of await read(collection, { _id: { $in: ids } })) {
      cache.set(row._id, row.payload);
      persisted.set(row._id, JSON.stringify(row.payload));
    }
  }

  async function refresh(matches, now = Date.now()) {
    if (running) return;
    running = true;
    try {
      const changes = [];
      for (const match of matches) {
        if (!match.tv_channels?.length) continue;
        const id = snapshotKey(match);
        const time = kickoff(match);
        if (!id || !Number.isFinite(time) || time <= now || time > now + 6 * 3600000 || started(match)) continue;
        const payload = score(match);
        if (payload && persisted.get(id) !== JSON.stringify(payload)) changes.push({ id, payload });
      }
      if (changes.length) {
        if (!await save(collection, changes)) throw new Error("Could not persist pre-match scores");
        for (const { id, payload } of changes) persisted.set(id, JSON.stringify(payload));
      }
    } finally {
      running = false;
    }
  }

  return { restore, refresh };
}

module.exports = { snapshotKey, createSnapshots };
