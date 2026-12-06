import { useEffect, useState } from "react";
import { normalizeMatch } from "../api";
import { pointsColour } from "../fantasyData";
import { isMatchFinished } from "../matchState";
import { FixtureRow } from "./FixtureRow";

export type LiveMatch = {
  match: Record<string, unknown> | null;
  stats?: { minutes_played?: number; goals?: number; goal_assist?: number; saves?: number };
  fpl_fixture_id?: number;
  fpl_points?: number | null;
  substituted_off_at?: string | null;
  details_available?: boolean;
};

export function PlayerMatchPoints({ points }: { points: number }) {
  return <b className="fpl-game-points" data-colour={pointsColour(points)}>FPL points {points}</b>;
}

export function PlayerLiveMatch({ playerID, fantasy = false, onUpdate }: { onUpdate?: (live: LiveMatch | null) => void; playerID: string; fantasy?: boolean }) {
  const [live, setLive] = useState<LiveMatch | null>(null);
  useEffect(() => {
    const controller = new AbortController();
    let loading = false;
    const refresh = async () => {
      if (loading || document.hidden) return;
      loading = true;
      try {
        const response = await fetch(`/api/v1/players/${encodeURIComponent(playerID)}/live-match?previous=1${fantasy ? "&source=fpl" : ""}`, {
          cache: "no-store", signal: controller.signal,
        });
        if (!response.ok) throw new Error("Live match unavailable");
        const payload: LiveMatch = await response.json();
        if (!controller.signal.aborted) setLive(payload);
      } catch {
        if (!controller.signal.aborted) setLive(null);
      } finally {
        loading = false;
      }
    };
    void refresh();
    const timer = window.setInterval(refresh, 30_000);
    document.addEventListener("visibilitychange", refresh);
    return () => {
      controller.abort();
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", refresh);
    };
  }, [playerID, fantasy]);

  useEffect(() => { onUpdate?.(live); }, [live, onUpdate]);
  if (!live?.match) return null;
  const stats = live.stats;
  const metrics = [
    ["Minutes", stats?.minutes_played], ["Goals", stats?.goals], ["Assists", stats?.goal_assist],
    ["Saves", stats?.saves || undefined],
  ] as const;
  const match = normalizeMatch(live.match);
  const previous = isMatchFinished(match);
  const hasStats = metrics.some(([, value]) => typeof value === "number") || typeof live.fpl_points === "number";
  const heading = previous ? "Previous appearance" : "Live match";
  return <section className="player-live-match" aria-label={heading}>
    <h4>{heading}</h4>
    <FixtureRow match={match} compactTV showBroadcast={!previous} linkToMatch={live.details_available !== false} />
    <div className="player-live-stats">
      {!previous && live.substituted_off_at && <strong style={{width: "100%", textAlign: "center"}}>Substituted off at {live.substituted_off_at}</strong>}
      {metrics.map(([label, value]) =>
      typeof value === "number" && <span key={label}>{label} <strong>{value}</strong></span>
    )}
      {typeof live.fpl_points === "number" && <PlayerMatchPoints points={live.fpl_points} />}
      {!previous && !hasStats && <span>Waiting for player stats…</span>}
    </div>
  </section>;
}
