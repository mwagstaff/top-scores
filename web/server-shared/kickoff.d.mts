import type { Match } from "../src/client/types";
export function delayAt(match?: Match | null): number;
export function kickoffState(match: Match, now?: number): "Scheduled" | "Delayed" | "Postponed" | null;
export function normalizeKickoffUpdate(raw: unknown): Match["kickoffUpdate"];
