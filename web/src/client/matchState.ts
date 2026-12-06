import { kickoffState } from "../../server-shared/kickoff.mjs";
import type { Match } from "./types";
import { displayTime } from "./timeFormatting";

// An omitted field can come from a partial refresh. An explicit null clears it.
export function retainKickoffUpdate(next: Match, previous?: Match): Match {
  if (next.kickoffUpdate !== undefined || !previous?.kickoffUpdate || previous.id !== next.id) return next;
  const state = kickoffState(next);
  if ((state !== "Delayed" && state !== "Postponed") || kickoffState(previous) !== state) return next;
  const revised = Date.parse(previous.kickoffUpdate.revised_kickoff_at || "");
  const before = Date.parse(previous.kickoffAt || "");
  const after = Date.parse(next.kickoffAt || "");
  const same = Number.isFinite(before) && Number.isFinite(after)
    ? before === after || revised === after
    : previous.date === next.date && previous.time === next.time;
  return same ? { ...next, kickoffUpdate: previous.kickoffUpdate } : next;
}

export function displayStatus(match: Match): string {
  const state = kickoffState(match);
  if (state) return state === "Scheduled" ? displayTime(match.time) : state;
  const rawStatus = (match.scoreStatus || "").trim();
  if (rawStatus) {
    const extraTimeMinute = rawStatus.match(/^ET\s+(\d{1,3}(?:\+\d{1,2})?)'?$/i);
    if (extraTimeMinute) {
      return `ET ${extraTimeMinute[1]}'`;
    }
    if (/^\d{1,3}(?:\+\d{1,2})?'?$/.test(rawStatus)) {
      return `${rawStatus.replace(/'/g, "")}'`;
    }
    return rawStatus.toUpperCase();
  }

  if (typeof match.homeScore === "number" && typeof match.awayScore === "number") {
    return "-";
  }

  return displayTime(match.time);
}

export function isMatchLive(match: Match): boolean {
  if (kickoffState(match)) return false;
  const status = (match.scoreStatus || "").trim().toUpperCase();
  if (!status) {
    return false;
  }
  if (/^(?:ET\s+)?\d{1,3}(?:\+\d{1,2})?'?$/.test(status)) {
    return true;
  }
  return ["HT", "ET", "LIVE"].includes(status);
}

export function isMatchFinished(match: Match): boolean {
  const status = (match.scoreStatus || "").trim().toUpperCase();
  return ["FT", "AET", "PENS"].includes(status);
}

export function isMatchAbandoned(match: Match): boolean {
  return (match.scoreStatus || "").trim().toUpperCase() === "ABANDONED";
}

export function aggregateSummary(match: Match): string | null {
  const firstLegHome = match.firstLegHomeScore;
  const firstLegAway = match.firstLegAwayScore;

  if (typeof firstLegHome === "number" && typeof firstLegAway === "number") {
    const homeScore = typeof match.homeScore === "number" ? match.homeScore : 0;
    const awayScore = typeof match.awayScore === "number" ? match.awayScore : 0;
    const aggHome = firstLegHome + homeScore;
    const aggAway = firstLegAway + awayScore;
    return `Agg: ${aggHome}-${aggAway}`;
  }

  return null;
}
