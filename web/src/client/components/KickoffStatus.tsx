import { Link } from "react-router-dom";
import { browserTimeZone, matchPath } from "../football";
import { useEffect, useState } from "react";
import { delayAt, kickoffState } from "../../../server-shared/kickoff.mjs";
import type { Match, KickoffSource } from "../types";

// Refresh an unchanged fixture once at the threshold, including memoised rows.
export function useKickoffState(match?: Match | null) {
  const deadline = delayAt(match);
  const [tick, setTick] = useState(0);
  useEffect(() => {
    const wait = deadline - Date.now();
    if (!Number.isFinite(wait) || wait < 0) return;
    const timer = setTimeout(() => setTick(t => t + 1), Math.min(wait + 1, 2147483647));
    return () => clearTimeout(timer);
  }, [deadline, tick]);
  return match && kickoffState(match);
}

export function KickoffPill({ state, full = false }: { state: "Delayed" | "Postponed"; full?: boolean }) {
  return <span className="kickoff-pill" title={state}>
    <span aria-hidden="true">{!full && state === "Postponed" ? "Postp" : state}</span>
    <span className="sr-only">{state}</span>
  </span>;
}

export function visibleUpdate(match: Match) {
  if (!match.kickoffUpdate) return null;
  const state = kickoffState(match);
  return state === "Delayed" || state === "Postponed" ? match.kickoffUpdate : null;
}

export function KickoffNotice({ match, summary = false }: { match: Match; summary?: boolean }) {
  const update = visibleUpdate(match);
  if (!update) return null;
  // Server fixtures use London time. ICU can spell the same zone GMT, GMT+0 or UTC,
  // which makes React replace the server markup during hydration.
  const timeZone = typeof window === "undefined" ? "Europe/London" : browserTimeZone();
  const uk = timeZone === "Europe/London";
  const format = (value: string) => new Date(value).toLocaleString(undefined, {
    day: "numeric", month: "short", hour: "numeric", minute: "2-digit",
    timeZone, timeZoneName: uk ? undefined : "short",
  }) + (uk ? " UK" : "");
  const revised = update.revised_kickoff_at && <>Revised kick-off · <time dateTime={update.revised_kickoff_at}>{format(update.revised_kickoff_at)}</time></>;
  if (summary) return <Link className="kickoff-summary" to={matchPath(match)} state={{ match }}>
    <span>{revised || (kickoffState(match) === "Postponed" ? "Postponement details" : "Delay details")}</span>
    <span aria-hidden="true">›</span>
    <span className="sr-only">Match details for {match.homeTeam} v {match.awayTeam}</span>
  </Link>;
  const link = (item: KickoffSource) => <div className="kickoff-source">
    <a href={item.url} target="_blank" rel="noopener noreferrer">{item.source} ↗</a>
    {" · "}{item.observed && "Checked "}<time dateTime={item.published_at}>{format(item.published_at)}</time>
  </div>;
  return <div className="kickoff-notice">
    {revised && <strong>{revised}</strong>}
    {update.time_source && link(update.time_source)}
    {update.reason && <div>{update.reason}</div>}
    {link(update)}
  </div>;
}
