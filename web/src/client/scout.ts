export type Team = {
  ids: number[];
  captain: number;
  vice: number;
  bank?: number | null;
  free?: number | null;
  spent?: number | null;
  used?: number | null;
  sell: Record<number, number>;
  chips: string[];
  active?: string;
  previousFreeHit?: boolean;
};
export type Player = {
  id: number;
  name: string;
  full: string;
  club: string;
  pos: number;
  code: number;
  price: number;
  available: boolean;
  confidence: string;
  reasons: string[];
  weekly: { points: number; play: number }[];
  details: {
    gw: number;
    opponent: string;
    difficulty?: number | null;
    points: number;
    minutes: number;
    win: number | null;
    clean: number;
    form: string;
    opposition: string;
    role: string;
    forecast: boolean;
    fallback: boolean;
  }[];
};
export type Pick = {
  ids: number[];
  captain: number;
  vice: number;
  points: number;
  formation: string;
  cost: number;
  benchPoints: number;
  captainPoints: number;
  hit?: number;
  bank?: number;
  free?: number;
  proven?: boolean;
  moves?: { out: number; in: number; sale: number; buy: number; playerGain: number; starts: boolean }[];
};
export type Plan = {
  revision: string;
  picks: Pick;
  current?: Pick;
  best?: Pick;
  plans: Pick[];
  warnings: string[];
  total?: number;
  holdTotal?: number;
  chips: {
    chip: string;
    pick: Pick;
    gain: number;
    span: number;
    use: boolean;
    expiry: number;
    later?: { gw: number; gain: number };
  }[];
};
export type Snapshot = {
  hasForecast?: boolean; // Full-round coverage on the trimmed SSR seed.
  season: string;
  weeks: number[];
  deadline: string;
  updated: string;
  revision: string;
  players: Player[];
  warnings: string[];
  standard: Pick;
  unlimited: Pick;
  stale?: boolean;
  result?: { score: number; actual: Record<number, number>; used: number[]; captain: number };
};
type ExpertSource = "FFScout" | "PL";
export type ExpertTotals = Partial<
  Record<
    ExpertSource,
    {
      scout: number;
      expert: number;
      weeks: number;
      retrospective: number;
    }
  >
>;
export type History = {
  experts?: Partial<Record<ExpertSource, { scout?: number; expert?: number; retrospective: boolean }>>;
  season: string;
  gw: number;
  projected: number;
  score: number | null;
  average: number | null;
  captainScore: number | null;
  errors: Record<string, { mae: number | null; n: number }> | null;
};
export type Manager = { scores: Record<number, number>; team?: Team; gw?: number };
export type Share = {
  device?: string;
  allowed?: boolean;
  manager?: number;
  updated?: number;
  team?: Team;
  gw?: number;
};
export const allChips = ["3xc", "bboost", "wildcard", "freehit"];
export const positions = ["", "GK", "DEF", "MID", "FWD"];
export const signed = (n: number) => (n > 0 ? "+" : "") + n.toFixed(1);
export const toggle = <T>(list: T[], item: T) =>
  list.includes(item) ? list.filter((x) => x !== item) : [...list, item];
export const emptyLocks = {
  locked: [] as number[],
  start: [] as number[],
  exclude: [] as number[],
  captain: undefined as number | undefined,
};
export const base = "/api/v1/fantasy/scout";
export const date = (s: string | number) =>
  new Date(s).toLocaleString("en-GB", {
    timeZone: "Europe/London",
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
  });
export const pct = (n: number) => Math.round(n * 100) + "%";
export function replacePlayer(t: Team, i: number, id: number): Team {
  const old = t.ids[i],
    ids = t.ids.slice(),
    other = ids.indexOf(id),
    sell = { ...t.sell };
  if (other >= 0) ids[other] = old;
  else delete sell[old];
  ids[i] = id;
  return {
    ...t,
    ids,
    sell,
    captain: t.captain === old && i < 11 ? id : t.captain,
    vice: t.vice === old && i < 11 ? id : t.vice,
  };
}

export type AdviceRow = {
  id: string;
  label: string;
  pick: Pick;
  next: number;
  weekly: number[];
  total: number;
  gain: number;
  extra: number;
  allowed: boolean;
};
export type Advice = {
  pending?: boolean;
  summary?: string;
  revision: string;
  span: number;
  rows: AdviceRow[];
  current: Pick;
  best: Pick;
  suggested?: string;
  notes: string[];
  expiry?: number;
  deadline?: string;
  timing?: string;
  detail?: string;
  reason?: string;
};

// Rows are centred. Reserve the nearest available slot for each returning player,
// in their previous order, leaving enough room for the remaining returners.
export function alignScoutRow(ids: number[], previous: number[]) {
  const returning = previous.filter(id => ids.includes(id));
  const slots = new Map<number, number>();
  let next = 0;
  returning.forEach((id, i) => {
    const target = Math.round(previous.indexOf(id) + (ids.length - previous.length) / 2);
    const index = Math.min(ids.length - returning.length + i, Math.max(next, target));
    slots.set(index, id);
    next = index + 1;
  });
  const entering = ids.filter(id => !returning.includes(id));
  return ids.map((_, index) => slots.get(index) ?? entering.shift()!);
}
