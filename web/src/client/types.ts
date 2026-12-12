export type MatchesMode = "fixtures" | "results";

export type MatchGroupSortOrder =
  | "alphabetical"
  | "teamScore"
  | "kickoffThenAlphabetical"
  | "kickoffThenTeamScore";

export interface Preferences {
  selectedLeagues: string[];
  selectedChannels: string[];
  competitionFilterEnabled: boolean;
  channelFilterEnabled: boolean;
  englishPremierLeagueTeamsOnly: boolean;
  majorUEFAClubGamesEnabled: boolean;
  homeNationsFilterEnabled: boolean;
  majorTournamentsFilterEnabled: boolean;
  refreshIntervalMinutes: number;
  matchGroupSortOrder: MatchGroupSortOrder;
}

export interface TvChannel {
  name: string;
  country: string | null;
  countryCode: string | null;
  logo: string | null;
}

export interface MatchWatchabilityIndex {
  score: number;
  stars: number;
  tier: string;
}

export interface Match {
  watchabilityIndex?: MatchWatchabilityIndex | null;
  competitionWeight?: number | null;
  id: string;
  date: string;
  time: string;
  homeTeam: string;
  awayTeam: string;
  homeTeamId?: string | null;
  awayTeamId?: string | null;
  homeShortName?: string | null;
  awayShortName?: string | null;
  league: string;
  leagueId?: string | null;
  leagueSubcategory?: string | null;
  tvChannels: TvChannel[];
  homeScore?: number | null;
  awayScore?: number | null;
  aggregateHomeScore?: number | null;
  aggregateAwayScore?: number | null;
  firstLegHomeScore?: number | null;
  firstLegAwayScore?: number | null;
  kickoffAt?: string | null;
  kickoffUpdate?: (KickoffSource & {
    reason: string | null;
    revised_kickoff_at: string | null;
    time_source?: KickoffSource | null;
  }) | null;
  scoreStatus?: string | null;
  penaltyResult?: string | null;
  detailsUrl?: string | null;
  matchDetailsId?: string | null;
  matchDetails?: MatchDetails | null;
}

export interface MatchGoalScorer {
  player: string;
  goalTimes: string[];
  ownGoalTimes: string[];
  disallowedGoalTimes: string[];
}

export interface MatchAssistProvider {
  player: string;
  assistTimes: string[];
}

export interface MatchRedCardEvent {
  player: string;
  redCardTimes: string[];
}

export interface MatchYellowCardEvent {
  player: string;
  yellowCardTimes: string[];
}

export interface MatchVarEvent {
  player: string | null;
  minute: string | null;
  detail: string;
  cutoutUrl?: string | null;
  idPlayer?: string | null;
}

export interface MatchLineupPlayer {
  number: number;
  name: string;
  idPlayer?: string | null;
  positionCategory?: string | null;
  position?: string | null;
  positionShort?: string | null;
  cutoutUrl?: string | null;
  formationRowIndex?: number | null;
  formationSlotIndex?: number | null;
  formationRowSize?: number | null;
}

export interface PlayerDetails {
  id: string;
  name: string;
  team?: string | null;
  born?: string | null;
  description?: string | null;
  side?: string | null;
  position?: string | null;
  birthLocation?: string | null;
  cutoutUrl?: string | null;
  thumbUrl?: string | null;
  renderUrl?: string | null;
}

export interface MatchSocialItem {
  id: string;
  type?: string | null;
  url: string;
  title: string;
  text?: string | null;
  thumbnail?: string | null;
  publishedAt?: string | null;
  account?: {
    handle?: string | null;
    name?: string | null;
  } | null;
}

export interface MatchLineupSubstitution {
  minute: string;
  playerOff: MatchLineupPlayer;
  playerOn: MatchLineupPlayer;
}

export interface MatchTeamLineup {
  team?: string | null;
  manager?: string | null;
  formation?: string | null;
  startingLineup: MatchLineupPlayer[];
  substitutes: MatchLineupPlayer[];
  substitutions: MatchLineupSubstitution[];
}

export interface MatchTeamLineups {
  home?: MatchTeamLineup | null;
  away?: MatchTeamLineup | null;
}

export interface MatchDetails {
  matchContext?: import("./matchContext").MatchContext | null;
  nextGoal?: import("./nextGoal").NextGoal | null;
  momentum?: import("./momentum").MatchMomentum | null;
  matchStats?: import("./matchStats").MatchStats | null;
  id: string;
  detailsUrl?: string | null;
  date?: string | null;
  time?: string | null;
  league?: string | null;
  homeTeam?: string | null;
  awayTeam?: string | null;
  homeShortName?: string | null;
  awayShortName?: string | null;
  homeScore?: number | null;
  awayScore?: number | null;
  aggregateHomeScore?: number | null;
  aggregateAwayScore?: number | null;
  scoreStatus?: string | null;
  homeGoalScorers: MatchGoalScorer[];
  awayGoalScorers: MatchGoalScorer[];
  homeAssists: MatchAssistProvider[];
  awayAssists: MatchAssistProvider[];
  homeYellowCards: MatchYellowCardEvent[];
  awayYellowCards: MatchYellowCardEvent[];
  homeRedCards: MatchRedCardEvent[];
  awayRedCards: MatchRedCardEvent[];
  homeVarEvents: MatchVarEvent[];
  awayVarEvents: MatchVarEvent[];
  teamLineups?: MatchTeamLineups | null;
  penaltyResult?: string | null;
  inProgress?: boolean | null;
  updatedAt?: string | null;
}

export interface MatchLeagueGroup {
  id: string;
  league: string;
  matches: Match[];
}

export interface MatchDayGroup {
  id: string;
  dateKey: string;
  displayDate: string;
  isToday: boolean;
  isTomorrow: boolean;
  leagues: MatchLeagueGroup[];
}

export interface MatchesPayload {
  matches: Match[];
  lastUpdated: string | null;
  totalCount: number;
  page: number;
  hasMore: boolean;
}

export interface LeagueTableRow {
  id: string;
  position: number;
  team: string;
  played: number;
  won: number;
  drawn: number;
  lost: number;
  goalsFor: number;
  goalsAgainst: number;
  goalDifference: number;
  points: number;
  form: string[];
  rankStatus?: string | null;
  /** True while this team is in an in-progress match (live overlay → pulse). */
  live?: boolean;
  /** Pre-overlay rank, present only on a live/realtime table (drives the trend arrow). */
  previousPosition?: number | null;
}

export interface LeagueTableGroup {
  name?: string | null;
  rows: LeagueTableRow[];
}

export interface LeagueTableZone {
  key: string;
  label: string;
  type: string;
  from: number;
  to: number;
}

export interface LeagueTable {
  id: string;
  leagueID: string;
  leagueName: string;
  stageName?: string | null;
  sourceUrl?: string | null;
  updatedAt?: string | null;
  /** True when live/just-finished results have been overlaid (positions are provisional). */
  realtime?: boolean;
  zones: LeagueTableZone[];
  groups: LeagueTableGroup[];
  rows: LeagueTableRow[];
}

export interface LeagueTablesPayload {
  leagues: LeagueTable[];
  lastUpdated: string | null;
}

export interface TeamRankingEntry {
  bsdId?: string;
  name: string;
  points: number | null;
  aliases: string[];
}

export interface CompetitionWeightEntry {
  name: string;
  weight: number;
}

export const defaultPreferences: Preferences = {
  selectedLeagues: [
    "Premier League",
    "FIFA World Cup 2026",
    "FIFA World Cup Qualifying - European",
    "UEFA Champions League",
    "UEFA Conference League",
    "UEFA Europa League",
    "UEFA Super Cup",
  ],
  selectedChannels: ["Amazon (all)", "BBC (all)", "ITV (all)", "Sky (all)", "TNT (all)"],
  competitionFilterEnabled: false,
  channelFilterEnabled: false,
  englishPremierLeagueTeamsOnly: false,
  majorUEFAClubGamesEnabled: true,
  homeNationsFilterEnabled: true,
  majorTournamentsFilterEnabled: true,
  refreshIntervalMinutes: 10,
  matchGroupSortOrder: "kickoffThenAlphabetical",
};

export const channelGroupOptions = ["Amazon (all)", "BBC (all)", "ITV (all)", "Sky (all)", "TNT (all)"];

const specialChannelKeywords: Record<string, string> = {
  "Amazon (all)": "amazon",
  "BBC (all)": "bbc",
  "ITV (all)": "itv",
  "Sky (all)": "sky",
  "TNT (all)": "tnt",
};

export function normalizeText(value: string): string {
  return value
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .trim();
}

export function canonicalChannelOption(selection: string): string | null {
  const normalizedSelection = normalizeText(selection);

  return (
    channelGroupOptions.find((option) => {
      const normalizedOption = normalizeText(option);
      const normalizedBase = normalizeText(option.replace("(all)", ""));
      return (
        normalizedSelection === normalizedOption ||
        normalizedSelection === normalizedBase
      );
    }) || null
  );
}

export function normalizeSelectedChannels(selections: string[]): string[] {
  const deduped = new Map<string, string>();

  for (const selection of selections) {
    const trimmed = selection.trim();
    if (!trimmed) {
      continue;
    }

    const canonical = canonicalChannelOption(trimmed) || trimmed;
    deduped.set(normalizeText(canonical), canonical);
  }

  return Array.from(deduped.values()).sort((left, right) =>
    left.localeCompare(right, undefined, { sensitivity: "base" })
  );
}

export function channelApiQueryValues(selections: string[]): string[] {
  return normalizeSelectedChannels(selections).map((selection) => {
    const canonical = canonicalChannelOption(selection);
    if (!canonical) {
      return selection;
    }

    return canonical.replace("(all)", "").trim();
  });
}

export interface CommentaryLine {
  id: string;
  period: number;
  minute: number;
  added_time: number | null;
  second: number | null;
  type: string;
  team: "home" | "away" | null;
  player: { id: number | null; name: string | null } | null;
  related_player: { id: number | null; name: string | null } | null;
  text: string;
  score: { home: number | null; away: number | null };
  important: boolean;
}

export interface MatchCommentary {
  event_id: number;
  status: string | null;
  has_play_by_play: boolean;
  commentary: CommentaryLine[];
  updated_at: string | null;
  stale: boolean;
  refresh_after_seconds: number | null;
}


export interface KickoffSource {
  source: string;
  url: string;
  published_at: string;
  observed?: boolean;
}
