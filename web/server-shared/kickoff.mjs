// A bare LIVE flag can appear at scheduled kick-off even when neither side has a score.
export function delayAt(match) {
  if (!match || match.homeScore != null || match.awayScore != null ||
      !/^(?:NS|LIVE|INPLAY|0'?)?$/i.test((match.scoreStatus || "").trim())) return NaN;
  const details = match.matchDetails;
  if (/^(LIVE|INPLAY)$/i.test(match.scoreStatus || "") &&
      (details?.homeGoalScorers?.length || details?.awayGoalScorers?.length)) return NaN;
  const instant = Date.parse(match.kickoffAt || "");
  const kickoff = Number.isFinite(instant) ? instant : Date.parse(match.date + "T" + match.time);
  return kickoff + 15 * 60_000;
}

export function kickoffState(match, now = Date.now()) {
  const status = (match.scoreStatus || "").trim();
  if (/^(?:MATCH )?POSTPONED[.]?$/i.test(status)) return "Postponed";
  if (/^DELAYED$/i.test(status)) return "Delayed";
  const threshold = delayAt(match);
  if (!Number.isFinite(threshold)) return null;
  return now >= threshold ? "Delayed" : "Scheduled";
}

function attribution(raw) {
  if (!raw || typeof raw.source !== "string" || !raw.source.trim() ||
      !URL.canParse(raw.url) || new URL(raw.url).protocol !== "https:" ||
      !Number.isFinite(Date.parse(raw.published_at))) return null;
  return { source: raw.source, url: raw.url, published_at: raw.published_at, observed: raw.observed === true };
}

export function normalizeKickoffUpdate(raw) {
  const source = attribution(raw);
  if (!source) return null;
  const reason = typeof raw.reason === "string" ? raw.reason.trim() : null;
  const revised = Number.isFinite(Date.parse(raw.revised_kickoff_at)) ? raw.revised_kickoff_at : null;
  return reason || revised ? { ...source, reason, revised_kickoff_at: revised, time_source: attribution(raw.time_source) } : null;
}
