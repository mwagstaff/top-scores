"use strict";

const SOURCE = "BSD Global Ratings";
const MAX_RANKED_AGE_MS = 24 * 60 * 60 * 1000;
const WRITE_GRACE_MS = 1000;
const HOME = {
  England: "ENG", Scotland: "SCO", Wales: "WAL", "Northern Ireland": "NIR",
  Ireland: "IRL", "Republic of Ireland": "IRL",
};
const key = name => String(name || "").trim().toLowerCase();

function buildRatings(rows, catalogue, now = Date.now()) {
  // A club may retain its previous rating across refreshes. Only ranked
  // rows determine the publication timestamp and the snapshot date.
  let anchor;
  let time;
  for (const row of rows) {
    if (row?.global_rating_status !== "ok") continue;
    const stamp = Date.parse(row.updated_at);
    if (!anchor || stamp > time) {
      anchor = row;
      time = stamp;
    }
  }
  if (!anchor) throw new Error("No globally ranked BSD teams");
  const updated = anchor.updated_at;
  const staleUnranked = [];
  const olderRanked = [];
  const countries = new Map(catalogue.map(t => [String(t._id), t.country || t.payload?.country]));
  const seen = new Set();
  const ranked = [];
  for (const row of rows) {
    const id = row?.team?.id;
    const name = row?.team?.name;
    const label = `BSD team ${id ?? "(missing ID)"} (${name || "unnamed"})`;
    if (!Number.isSafeInteger(id) || id <= 0) throw new Error(label + ": invalid team.id");
    if (typeof name !== "string" || !name.trim()) throw new Error(label + ": invalid team.name");
    if (seen.has(id)) throw new Error(label + ": duplicate team.id");
    seen.add(id);
    const status = row.global_rating_status;
    if (!["ok", "not_linked", "too_few_matches", "national_or_women"].includes(status)) {
      throw new Error(`${label}: unknown global_rating_status ${status}`);
    }
    const eligible = status === "ok";
    const stamp = Date.parse(row.updated_at);
    if (typeof row.updated_at !== "string" || !Number.isFinite(stamp) || stamp > now + 300000 ||
        (eligible && now - stamp > MAX_RANKED_AGE_MS)) {
      throw new Error(`${label}: invalid, future or stale updated_at ${row.updated_at}`);
    }
    if (eligible ? time - stamp > MAX_RANKED_AGE_MS : stamp - time > WRITE_GRACE_MS) {
      throw new Error(`${label}: updated_at ${row.updated_at} conflicts with ranked snapshot ${updated} (BSD team ${anchor.team?.id}, ${anchor.team?.name})`);
    }
    // A carried rating can cross one publication date within the 24-hour limit.
    // Rows written a second apart can belong to the same BSD refresh.
    const older = eligible && time - stamp > WRITE_GRACE_MS;
    const date = Date.parse(row.as_of);
    const previousDay = older && Date.parse(anchor.as_of) - date === 86400000;
    const olderUnranked = !eligible && stamp < time && row.as_of < anchor.as_of;
    if (!Number.isFinite(date) || new Date(date).toISOString().slice(0, 10) !== row.as_of ||
        (row.as_of !== anchor.as_of && !previousDay && !olderUnranked)) {
      throw new Error(`${label}: invalid as_of ${row.as_of} for ranked snapshot ${anchor.as_of}`);
    }
    if (eligible ? !Number.isFinite(row.global_rating) || row.global_rating <= 0 : row.global_rating !== null) {
      throw new Error(`${label}: invalid global_rating ${row.global_rating} for ${status}`);
    }
    const validRank = Number.isSafeInteger(row.global_rank) && row.global_rank > 0;
    if (eligible ? row.global_rank != null && !validRank : row.global_rank !== null) {
      throw new Error(`${label}: invalid global_rank ${row.global_rank} for ${status}`);
    }
    if (older) olderRanked.push({ id, name, updated_at: row.updated_at, global_rank: row.global_rank ?? null });
    if (!eligible && stamp < time) staleUnranked.push({ id, name, status, updated_at: row.updated_at });
    const country = countries.get(String(id));
    // Keep association eligibility independent of whether a club has enough matches.
    if (!eligible && (!HOME[country] || row.global_rating_status === "national_or_women")) continue;
    ranked.push({
      BsdId: String(id), Name: row.team.name, Club: row.team.name,
      Country: HOME[country] || country || null, Rank: null, BsdRank: row.global_rank ?? null, Elo: row.global_rating,
      From: row.updated_at.slice(0, 10), To: row.updated_at.slice(0, 10),
      Source: SOURCE, RatingModel: "bsd-global", GlobalMatches: row.global_matches,
      RatingStatus: row.global_rating_status,
    });
  }
  // Preserve BsdRank for provenance. Positions from different refreshes are
  // incomparable, even when their numeric ratings are still usable.
  const carried = new Set(olderRanked.map(row => String(row.id)));
  const currentRank = team => carried.has(team.BsdId) ? null : team.BsdRank;
  ranked.sort((a, b) => {
    if (a.Elo !== b.Elo) return (b.Elo ?? 0) - (a.Elo ?? 0);
    if (a.Elo === null) return 0;
    const left = currentRank(a), right = currentRank(b);
    if (left !== right) return (left ?? Infinity) - (right ?? Infinity);
    return Number(a.BsdId) - Number(b.BsdId);
  });
  let previous;
  for (const [i, team] of ranked.entries()) {
    if (team.Elo === null) break;
    if (currentRank(team) !== null) {
      if (previous && team.BsdRank < previous.BsdRank) {
        throw new Error(`BSD team ${team.BsdId} (${team.Name}): global_rank ${team.BsdRank} at ${team.Elo} conflicts with BSD team ${previous.BsdId} (${previous.Name}), rank ${previous.BsdRank} at ${previous.Elo}`);
      }
      previous = team;
    }
    team.Rank = i + 1;
  }
  return { teams: ranked, updated, staleUnranked, olderRanked };
}

function ratingIndex(teams) {
  const byId = new Map();
  const byName = new Map();
  for (const team of teams) {
    byId.set(String(team.BsdId), team);
    const name = key(team.Name);
    byName.set(name, byName.has(name) ? null : team);
  }
  // An explicit unknown ID must never inherit another club's rating by name.
  return (name, id) => (id ? byId.get(String(id)) : byName.get(key(name))) || null;
}

module.exports = { SOURCE, buildRatings, ratingIndex };
