export interface Team { id: number; name: string; short_name: string }
export interface Fixture { xp?: number | null; id: number; event: number; team_h: number; team_a: number; team_h_difficulty: number; team_a_difficulty: number; started: boolean; finished: boolean; finished_provisional: boolean; kickoff_time: string; is_home?: boolean; difficulty?: number }
export interface Player {
  id: number; web_name: string; first_name: string; second_name: string; team: number; element_type: number;
  code: number; now_cost: number; form: string; selected_by_percent: string; points_per_game: string; total_points: number;
  minutes: number; starts: number; ep_next: string | null; news: string; status: string; ict_index: string;
  goals_scored: number; assists: number; clean_sheets: number; bonus: number; expected_goals: string; expected_assists: string;
}
export interface SquadPlayer extends Player { redCardFixtures?: number[]; fixturePoints?: Record<number, number>; pickPosition: number; isCaptain: boolean; isViceCaptain: boolean; stats: Record<string, number>; rawPoints: number; multiplier: number; fixtures: Fixture[]; started: boolean; inPlay: boolean }
export interface League { id: number; name: string; entry_rank: number; entry_last_rank: number; league_type?: string }
export interface Profile { club_badge_src?: string; id: number; name: string; player_first_name: string; player_last_name: string; summary_overall_points: number; summary_overall_rank: number; leagues: { classic: League[] } }
export interface Event { id: number; name: string; deadline_time: string; data_checked: boolean; average_entry_score: number; highest_score: number }
export interface Squad {
  started?: boolean; awaitingPublication?: boolean; fixturesComplete?: boolean; preferUpcoming?: boolean;
  previousTotal: number | null; nextDeadline?: string | null; totalPlayers: number; profile: Profile; event: Event; events: Event[]; teams: Team[]; players: SquadPlayer[];
  substitutions: { incoming: number; outgoing: number; confirmed: boolean }[]; notes: string[];
  nextExpectedPoints: number | null; grossPoints: number; transferCost: number; points: number; finalized: boolean; chip: string | null;
  history: { total_points: number; overall_rank: number; bank: number; value: number; points: number }; updatedAt: string;
}
export interface Standing { club_badge_src?: string | null; id: number; entry: number; entry_name: string; player_name: string; rank: number; last_rank: number; event_total: number; total: number }
export interface LeagueData { league: { id: number; name: string }; standings: { has_next: boolean; page: number; results: Standing[] } }
export interface PlayerHistory {
  fixture: number; round: number; opponent_team: number; was_home: boolean; kickoff_time?: string;
  team_h_score?: number | null; team_a_score?: number | null;
  total_points: number; minutes: number; goals_scored: number; assists: number;
  bonus?: number; starts?: number; clean_sheets?: number; goals_conceded?: number; saves?: number;
  yellow_cards?: number; red_cards?: number; own_goals?: number; expected_goals?: string;
  expected_assists?: string; defensive_contribution?: number;
}
export interface PlayerData { player: Player; teams: Team[]; alternatives: Player[]; fixtures: Fixture[]; history: PlayerHistory[] }
export interface Preferences { leagueOrder?: number[]; manager: number | null; rivals: number[]; leagues: { id: number; name: string }[] }
const key = 'top-scores.web.fpl.v1';
export function parseFplID(raw: string, kind: 'entry' | 'league' = 'entry'): number | null {
  const text = raw.trim();
  if (/^\d{1,9}$/.test(text) && Number(text) > 0) return Number(text);
  try {
    const url = new URL(text);
    if (url.hostname !== 'fantasy.premierleague.com' || url.protocol !== 'https:') return null;
    const match = (kind === 'entry' ? /^\/entry\/(\d+)\// : /^\/leagues\/(\d+)\//).exec(url.pathname);
    return match && /^\d{1,9}$/.test(match[1]) && Number(match[1]) > 0 ? Number(match[1]) : null;
  } catch { return null; }
}
export function readPreferences(): Preferences {
  try {
    const value = JSON.parse(localStorage.getItem(key) || '{}');
    const valid = (id: unknown): id is number => typeof id === 'number' && Number.isSafeInteger(id) && id > 0 && id < 1e9;
    return { manager: valid(value.manager) ? value.manager : null,
      rivals: Array.isArray(value.rivals) ? [...new Set<number>(value.rivals.filter(valid))].slice(0, 100) : [],
      leagues: Array.isArray(value.leagues) ? value.leagues.filter((l: { id: number; name: string }) => l && valid(l.id) && typeof l.name === 'string').slice(0, 100) : [],
      ...(Array.isArray(value.leagueOrder) ? { leagueOrder: [...new Set<number>(value.leagueOrder.filter(valid))].slice(0, 100) } : {}),
    };
  } catch { return { manager: null, rivals: [], leagues: [] }; }
}
export function savePreferences(value: Preferences): boolean {
  try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { return false; }
}
export class FantasyServiceError extends Error {
  readonly status: 'updating' | 'waiting';
  constructor(status: 'updating' | 'waiting') {
    super(status === 'updating' ? 'The game is updating' : 'Waiting for FPL');
    this.status = status;
  }
}
let resumePublicFplAt = 0;
export function checkFplNow() { resumePublicFplAt = 0; }
export async function fetchFantasy<T>(path: string, signal?: AbortSignal): Promise<T> {
  const publicFpl = path.startsWith('/api/fpl/');
  if (publicFpl && Date.now() < resumePublicFplAt) throw new FantasyServiceError('updating');
  let response, data;
  try {
    response = await fetch(path, { signal });
    data = await response.json();
  } catch (error) {
    if (signal?.aborted) throw error;
    throw new FantasyServiceError('waiting');
  }
  if (data?.code === 'fantasy_game_updating') {
    if (publicFpl) resumePublicFplAt = Date.now() + 90_000;
    throw new FantasyServiceError('updating');
  }
  if (response.status >= 500 || [408, 425, 429].includes(response.status)) throw new FantasyServiceError('waiting');
  if (!response.ok) throw new Error(data?.error || 'FPL is temporarily unavailable.');
  return data;
}
export const money = (value: number) => `£${(value / 10).toFixed(1)}m`;
export const teamName = (teams: Team[], id: number, short = false) => { const team = teams.find(t => t.id === id); return (short ? team?.short_name : team?.name) || 'Unknown'; };
export const playerImage = (player: Pick<Player, 'code'>) => `https://resources.premierleague.com/premierleague25/photos/players/110x140/${player.code}.png`;
export const chipName = (chip: string) => ({ bboost: 'Bench Boost', '3xc': 'Triple Captain', wildcard: 'Wildcard', freehit: 'Free Hit' }[chip] || chip);

export function visibleLeagues(profile: Profile | undefined, saved: Preferences['leagues'], order: number[] = []): League[] {
  const all = profile?.leagues.classic || [];
  const owned = all.filter(l => l.league_type === 'x');
  const automatic = new Set(all.filter(l => l.league_type && l.league_type !== 'x').map(l => l.id));
  const byID = new Map([...saved.filter(l => !automatic.has(l.id)).map(l => ({ ...l, entry_rank: 0, entry_last_rank: 0 })), ...owned].map(l => [l.id, l]));
  return [...new Set([...order, ...byID.keys()])].flatMap(id => { const league = byID.get(id); return league ? [league] : []; });
}
export function managerInitials(profile?: Pick<Profile, 'player_first_name' | 'player_last_name'>): string {
  return profile ? [profile.player_first_name, ...profile.player_last_name.split(/[\s-]+/)].filter(Boolean).map(n => n[0]).join('').slice(0, 3).toUpperCase() : '…';
}
export function seasonTotal(team: Squad): number {
  if (team.finalized || team.previousTotal == null) return team.history.total_points;
  return team.previousTotal + team.points;
}

export function sortSquads(squads: Squad[], total = false): Squad[] {
  return [...squads].sort((a, b) => (total ? seasonTotal(b) - seasonTotal(a) : b.points - a.points) || a.profile.id - b.profile.id);
}

export const playerImageCandidates = (player: Pick<Player, 'code'>) => [playerImage(player), `https://resources.premierleague.com/premierleague/photos/players/110x140/p${player.code}.png`];

export function pointsColour(points: number) {
  if (points < 1) return 'red';
  if (points <= 2) return 'orange';
  if (points <= 4) return 'amber';
  if (points <= 7) return 'light-green';
  return 'green';
}
