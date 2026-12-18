import { EscapeDetails, useEscapeDismiss } from "../escape";
import { liveClockClass } from "./FixtureRow";
import { KickoffPill, KickoffNotice, useKickoffState } from "./KickoffStatus";
import { checkFplNow, chipName, FantasyServiceError, pointsColour } from "../fantasyData";
import { MatchList, MatchSummary, playerMatches } from "./FantasyMatches";
import { PlayerLiveMatch, PlayerMatchPoints, type LiveMatch } from "./PlayerLiveMatch";
import { Fragment, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import { managerInitials, seasonTotal, sortSquads, visibleLeagues, fetchFantasy, money, parseFplID, playerImageCandidates, teamName, type LeagueData, type Player, type PlayerData, type Preferences, type Profile, type Squad, type SquadPlayer } from '../fantasyData';
import '../fantasy.css';
import { localDate, matchPath } from '../football';
import { displayStatus, isMatchFinished, isMatchLive } from '../matchState';
import { fetchTableMatches } from '../tableScores';
import { teamIdentityKeys, useTeamColorCatalog } from '../teamColors';
import { normalizeMatch, normalizeMatchDetails } from '../api';
import { buildPlayerNameLookup, matchPlayerNameLookup } from '../matchPlayerNames';
import type { Match, MatchDetails } from '../types';
import { useInitialSeed } from '../bootstrap';
import type { useFantasyPreferences } from '../fantasySync';
import { PageMeta } from './PageMeta';
import FantasyConnection from './FantasyConnection';

function useResource<T>(path: string | null, interval = 0, initial?: { path: string; data: T }, fetchData: (path: string, signal: AbortSignal) => Promise<T> = fetchFantasy) {
  const [state, setState] = useState<{ path: string | null; data?: T; error?: string; service?: FantasyServiceError['status']; loading: boolean }>({ path: initial?.path || null, data: initial?.data, loading: false });
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    if (!path) {
      setState(old => old.path ? { path: null, loading: false } : old);
      return;
    }
    let running = false, stopped = false;
    const controller = new AbortController();
    const load = async () => {
      if (running || stopped || document.visibilityState === 'hidden') return;
      running = true;
      setState(old => old.path === path && old.service ? { ...old, loading: true } : { path, data: old.path === path ? old.data : undefined, loading: true });
      try {
        const data = await fetchData(path, controller.signal);
        if (!stopped) setState({ path, data, loading: false });
      } catch (error) {
        if (!stopped) setState(old => ({ ...old, path, loading: false, service: error instanceof FantasyServiceError ? error.status : undefined, error: error instanceof Error ? error.message : 'Unable to load FPL data.' }));
      } finally { running = false; }
    };
    void load();
    const timer = interval ? window.setInterval(load, interval) : undefined;
    document.addEventListener('visibilitychange', load);
    return () => { stopped = true; controller.abort(); clearInterval(timer); document.removeEventListener('visibilitychange', load); };
  }, [path, interval, revision, fetchData]);
  return { service: state.path === path ? state.service : undefined, data: state.path === path ? state.data : undefined, error: state.path === path ? state.error : undefined, loading: state.path !== path || state.loading, retry: () => setRevision(value => value + 1) };
}

interface UpcomingPitch {
  manager: number; gw: number; updated: number; deadline: string; players: SquadPlayer[]; chip: string; value: number;
}

export default function FantasyScreen({ sync }: { sync: ReturnType<typeof useFantasyPreferences> }) {
  const [params, setParams] = useSearchParams();
  const seed = useInitialSeed();
  const { preferences, ready, persist } = sync;
  const [message, setMessage] = useState('');
  const route = useLocation();
  const navigate = useNavigate();
  const setup = route.pathname === '/fpl/settings';
  const [metric, setMetric] = useState('opponent');
  const [view, setView] = useState('pitch');
  const section = ['team', 'leagues'].includes(params.get('section') || '') ? params.get('section')! : 'team';
  const entry = parseFplID(params.get('entry') || '') || preferences.manager;
  const event = parseFplID(params.get('event') || '');
  const player = parseFplID(params.get('player') || '');
  const league = parseFplID(params.get('league') || '');
  const squad = useResource<Squad>(!setup && (ready || seed?.fantasy) && entry ? `/api/fpl/entry/${entry}` : null, 30_000, seed?.fantasy && seed.fantasyPath ? { path: seed.fantasyPath, data: seed.fantasy } : undefined);
  const seededHistory = event && seed?.fantasyPath === `/api/fpl/entry/${entry}?event=${event}` ? seed.fantasy : undefined;
  const latest = squad.data ?? seededHistory;
  const own = !!entry && entry === preferences.manager;
  const privatePitch = useResource<UpcomingPitch | null>(own && sync.connected && !setup && section === 'team'
    ? `/api/fpl-sync/pitch?manager=${entry}` : null, 30_000);
  const snapshot = privatePitch.error ? null : privatePitch.data;
  const upcoming = snapshot && latest && snapshot.manager === entry && snapshot.gw === latest.event.id + 1
    && snapshot.updated + 6 * 3600_000 > Date.now() && Date.parse(snapshot.deadline) > Date.now() ? snapshot : null;
  const [choice, setChoice] = useState<{ manager: number; latest: number; week: number }>();
  const selected = choice?.manager === entry && choice?.latest === latest?.event.id ? choice?.week : undefined;
  const nextPair = !!upcoming && (latest?.fixturesComplete || latest?.finalized || selected === upcoming.gw);
  const primary = nextPair ? upcoming!.gw : latest?.event.id;
  const secondary = nextPair ? latest?.event.id : latest?.events.at(-2)?.id;
  const week = event ?? (selected && (selected === upcoming?.gw || latest?.events.some(e => e.id === selected)) ? selected : undefined) ?? (latest?.preferUpcoming && upcoming ? upcoming.gw : latest?.event.id);
  const preview = week === upcoming?.gw ? upcoming : null;
  const pastID = latest && week && week < latest.event.id ? week : !nextPair ? secondary : undefined;
  const past = useResource<Squad>(entry && pastID ? `/api/fpl/entry/${entry}?event=${pastID}` : null, 60_000, seed?.fantasy && seed.fantasyPath ? { path: seed.fantasyPath, data: seed.fantasy } : undefined);
  const refreshSquad = () => { scoutPitch.retry(); checkFplNow(); squad.retry(); privatePitch.retry(); past.retry(); };
  const data = latest;
  const managerPitch = latest && week && week < latest.event.id ? past.data : latest;
  type ScoutPitch = Pick<Squad, 'players' | 'points' | 'grossPoints' | 'transferCost' | 'notes' | 'substitutions' | 'finalized' | 'chip'> & { gw: number; value: number };
  const scoutPitch = useResource<ScoutPitch | null>(
    !setup && section === 'team' && preferences.manager && !preview && managerPitch?.started && managerPitch.event.id === week
      ? `/api/fpl/scout/${week}` : null, 30_000);
  const scout = scoutPitch.data?.gw === week ? scoutPitch.data : null;
  const showingScout = !!scout && own && params.get('scout') === String(week);
  const shown = showingScout && scout && managerPitch
    ? { ...managerPitch, ...scout, history: { ...managerPitch.history, value: scout.value } } : managerPitch;
  const showFixtures = !!preview || shown?.started === false;
  const choose = (id: number) => {
    if (!entry || !latest) return;
    setChoice({ manager: entry, latest: latest.event.id, week: id });
    if (event || params.has('scout') || (id < latest.event.id && id !== secondary)) {
      change({ event: id < latest.event.id && id !== secondary ? id : null, scout: null });
    }
  };
  const [addingRival, setAddingRival] = useState(false);
  const addRivalForm = useRef<HTMLDivElement>(null);
  useEffect(() => { if (addingRival) { addRivalForm.current?.scrollIntoView({ block: 'nearest' }); addRivalForm.current?.querySelector('input')?.focus(); } }, [addingRival]);
  const rivalIDs = [...new Set([preferences.manager || entry, ...preferences.rivals].filter((id): id is number => !!id))];
  const rivals = useRivalSquads(setup ? [] : rivalIDs.filter(id => id !== entry), data?.event.id);
  const pool = rivalIDs.flatMap(id => { const value = data?.profile.id === id ? data : rivals[id]; return value ? [value] : []; });
  const trackedRivalIDs = rivalIDs.filter(id => id !== (preferences.manager || entry));
  const trackedSquads = pool.filter(team => trackedRivalIDs.includes(team.profile.id));
  const completeRanks = pool.length === rivalIDs.length && pool.every(team => team.previousTotal != null);
  const ownSquad = pool.find(s => s.profile.id === (preferences.manager || entry));
  const comparisonTeam = own ? managerPitch : ownSquad;
  const gap = scout && comparisonTeam?.event.id === scout.gw ? scout.points - comparisonTeam.points : null;
  const managerOrder = [...pool.filter(team => team.profile.id === preferences.manager), ...sortSquads(pool.filter(team => team.profile.id !== preferences.manager))];
  // Insert after equal-scoring rivals, keeping the user's own avatar pinned.
  const scoutAfter = scout && managerOrder.filter(team =>
    team.profile.id === preferences.manager || team.points >= scout.points).at(-1);
  const ownProfile = ownSquad?.profile;
  const historical = shown && shown.event.id !== data?.event.id;
  useTeamColorCatalog();
  const date = localDate();
  const games = useResource<Match[]>(data && section === 'team' && !setup ? date : null, 30_000, undefined, fetchGames);
  // Resolve each player once across all visible managers, including rivals outside the selected pitch.
  const tracked = new Map<number, SquadPlayer>();
  if (!preview) {
    const squads = scout && scout.gw === data?.event.id ? [...pool, scout] : pool;
    for (const team of squads) {
      for (const player of team.players) if (player.inPlay) tracked.set(player.id, player);
    }
    if (!historical && view === 'pitch') {
      for (const player of shown?.players ?? []) tracked.set(player.id, player);
    }
  }
  const trackedSquad = data && tracked.size ? { teams: data.teams, players: [...tracked.values()] } : undefined;
  const details = usePitchMatchDetails(games.data, trackedSquad);
  const statuses = playerStatuses(trackedSquad, games.data, details);
  const hasLivePlayer = (players: SquadPlayer[]) => players.some(p => playerActivity(p, statuses.get(p.id)).live);
  const scoutLive = !!scout && scout.gw === data?.event.id && hasLivePlayer(scout.players);
  const leagues = visibleLeagues(ownProfile, preferences.leagues, preferences.leagueOrder);
  const deadline = data?.nextDeadline ? new Date(data.nextDeadline) : null;
  const deadlineClose = !!deadline && deadline.getTime() - Date.now() < 24 * 60 * 60 * 1000 && deadline.getTime() > Date.now();
  const change = (values: Record<string, string | number | null>, leagueReturn = route.state?.leagueReturn) => {
    const next = new URLSearchParams(params);
    for (const [key, value] of Object.entries(values)) value === null ? next.delete(key) : next.set(key, String(value));
    setParams(next, { state: { leagueReturn } });
  };
  const addTrigger = useRef<HTMLButtonElement | null>(null);
  const toggleAdd = (event: React.MouseEvent<HTMLButtonElement>) => {
    addTrigger.current = event.currentTarget;
    setAddingRival(value => !value);
  };
  const leaveSettings = () => route.state?.fromFpl ? navigate(-1) : navigate('/fpl');
  const leaveLeagues = () => change({ section: 'team', league: null }, null);
  useEscapeDismiss(!setup && section === 'team' && !!route.state?.leagueReturn,
    () => setParams(route.state.leagueReturn), 'section');
  useEscapeDismiss(!setup && section === 'leagues', leaveLeagues, 'section');
  useEscapeDismiss(!setup && section === 'team' && addingRival && !!data, () => {
    setAddingRival(false);
    addTrigger.current?.focus();
  });
  const selectManager = (id: number) => change({ entry: id === preferences.manager ? null : id, player: null, scout: null });
  const openPlayer = (id: number) => change({ player: id });
  const saveManager = async (id: number) => {
    await fetchFantasy<Profile>(`/api/fpl/profile/${id}`);
    persist({ ...preferences, manager: id });
    navigate('/fpl?entry=' + id);
  };
  const addRival = async (id: number) => {
    if (preferences.rivals.length >= 100) throw new Error('You can follow up to 100 rivals. Remove one first.');
    await fetchFantasy<Profile>(`/api/fpl/profile/${id}`);
    persist({ ...preferences, rivals: [...new Set([...preferences.rivals, id])].filter(value => value !== preferences.manager) });
  };
  return <div className="fpl-page">
    <PageMeta title={setup ? 'FPL team settings' : 'Fantasy Premier League'} description={setup ? 'Connect your Top Scores app or choose your FPL team.' : 'Follow your FPL squad, live points, rivals and leagues.'} />
    <header className="fpl-heading"><div><h1>{setup ? 'FPL team settings' : showingScout ? 'Scout' : data ? data.profile.name : 'Fantasy Premier League'}</h1>{!setup && deadline && <p className={`fpl-deadline${deadlineClose ? ' is-close' : ''}`}>Next transfer deadline · <time dateTime={deadline.toISOString()}>{deadline.toLocaleString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</time>{deadlineClose && <strong> · Less than 24 hours</strong>}</p>}</div>{!setup && <Link className="fpl-scout-link" to="/fpl/scout">Scout</Link>}{entry && !setup && (!squad.service || data) && <div className="fpl-toolbar">{data && <label><select aria-label="Gameweek" value={week} onChange={e => choose(Number(e.target.value))}>{upcoming && <option value={upcoming.gw}>Gameweek {upcoming.gw}</option>}{[...data.events].reverse().map(gw => <option key={gw.id} value={gw.id}>{gw.name}</option>)}</select></label>}
        {!squad.service && <button onClick={refreshSquad} disabled={squad.loading}> {squad.loading ? 'Refreshing…' : 'Refresh'}</button>}
        <button onClick={async () => { try { const url = new URL(location.href); url.searchParams.set('entry', String(entry)); if (historical && shown) url.searchParams.set('event', String(shown.event.id)); await navigator.clipboard.writeText(url.href); setMessage('Link copied. It shares public FPL data only.'); } catch { setMessage('Copy the page address to share this team.'); } }}>Share</button>
</div>}</header>
    {!entry || setup ? <>
      <p><Link to="/account">Top Scores account</Link> · Sync competitions and FPL with Google or Apple.</p>
      <FantasyConnection sync={sync} onImport={id => navigate(id ? '/fpl?entry=' + id : '/fpl')} />
      <section className="fpl-setup">
      <h2>{sync.connected ? 'Change your FPL team' : 'Or add your FPL team manually'}</h2>
      <p>Follow your published squad, live points and rivals with your FPL manager ID. No password needed.</p>
      <IDForm label="Manager ID or FPL team link" onSubmit={saveManager} button="Follow my team" />
      <p className="fpl-muted">Find your ID in the address of your Points page on the official FPL website, for example /entry/123456/event/12.</p>
      <p className="fpl-muted">{sync.connected ? 'Changing your team here also updates it in the app.' : 'Saved on this browser.'} The pitch and Scout can use private squad details if you enable sharing for this browser in the app.</p>
      <a href="https://fantasy.premierleague.com/" target="_blank" rel="noreferrer">Open Fantasy Premier League ↗</a>
      {setup && <button onClick={leaveSettings}>Back to FPL</button>}
    </section></> : <>
      {message && <p role="status">{message}</p>}
      {data?.awaitingPublication && <p role="status">The deadline has passed. Showing the last published team until FPL releases the new picks.</p>}
      {squad.service ? (
        <section className={data ? 'fpl-update is-cached' : 'fpl-update'}>
          <span className="fpl-server-ball" aria-hidden="true" />
          <div role="status">
            <h2>{squad.error}</h2>
            <p>{squad.service === 'waiting' && 'FPL may be updating. '}
              {data ? 'Showing your last saved team. Scores may be out of date. We’ll keep checking.' : 'We’ll keep checking and show your team as soon as it’s ready.'}</p>
          </div>
          <button onClick={refreshSquad} disabled={squad.loading}>{squad.loading ? 'Checking…' : 'Check now'}</button>
        </section>
      ) : squad.error && <p className="fpl-error" role="alert">{squad.error} {data && 'Showing the last successful update.'} <button onClick={refreshSquad}>Retry</button></p>}
      {!data && !squad.error && <div className="fpl-loading" role="status">Loading published squad…</div>}
      {data && <>
        {section === 'team' && <>
          <div className="fpl-manager-strip" aria-label="Your team and rivals by gameweek score">
            {managerOrder.map(team => {
              const mine = team.profile.id === preferences.manager;
              const scoredTeam = mine && gap !== null && comparisonTeam ? comparisonTeam : team;
              const points = scoredTeam.points;
              const live = !preview && scoredTeam.event.id === data.event.id && hasLivePlayer(scoredTeam.players);
              return <Fragment key={team.profile.id}>
                <button className={`fpl-manager-pill${mine ? ' is-you has-rival-separator' : ''}`}
                  aria-pressed={!showingScout && team.profile.id === entry}
                  aria-label={`${team.profile.name}${mine ? ', your team' : ''}, ${points} points${!preview && scoredTeam.chip ? ', ' + chipName(scoredTeam.chip) : ''}${live ? ', live' : ''}`}
                  onClick={() => selectManager(team.profile.id)}>
                  <span className="fpl-manager-circle"><ManagerBadge profile={team.profile} />{!preview && <b className={live ? "live-pulse-border" : undefined}>{points}</b>}</span>
                  <span>{!preview && <ChipBadge chip={scoredTeam.chip} />}{managerInitials(team.profile)}{mine && scout && <span className={live ? "fpl-compact-score live-pulse-border" : "fpl-compact-score"}> {points}</span>}</span>
                </button>
                {team === scoutAfter && scout && <button className="fpl-manager-pill fpl-scout-pill"
                  aria-pressed={showingScout} aria-label={`Scout, ${scout.points} points, gameweek ${scout.gw}${scoutLive ? ', live' : ''}`}
                  onClick={() => change({ entry: null, scout: scout.gw, event: scout.gw, player: null })}>
                  <span className="fpl-manager-circle"><span className="fpl-manager-badge" aria-hidden="true">
                    <svg width="65%" viewBox="0 0 32 32" fill="currentColor"><path d="M2 21 7 6h7v6h4V6h7l5 15H20l-2-5h-4l-2 5Z"/><g fill="#61d6c3" stroke="currentColor" strokeWidth="3"><circle cx="8" cy="22" r="6"/><circle cx="24" cy="22" r="6"/></g></svg>
                  </span><b className={scoutLive ? "live-pulse-border" : undefined}>{scout.points}</b></span><span>Scout<span className={scoutLive ? "fpl-compact-score live-pulse-border" : "fpl-compact-score"}> {scout.points}</span></span>
                </button>}
              </Fragment>;
            })}
            <button className="fpl-manager-add" onClick={toggleAdd} aria-expanded={addingRival}><span>＋</span>Add</button></div>
          {addingRival && <div ref={addRivalForm}><IDForm label="Rival manager ID or team link" button="Add rival" onSubmit={async id => { await addRival(id); setAddingRival(false); }} /></div>}
          <div className="fpl-dashboard"><section aria-label="Squad"><div className="fpl-week-row">
            <div className="fpl-view-switch" role="group" aria-label="Pitch gameweek">
              {[primary, secondary].map(id => id && <button key={id} aria-pressed={week === id} onClick={() => choose(id)}>
                GW{id} {id === upcoming?.gw || (id === latest?.event.id && latest.started === false) ? 'team' : id === latest?.event.id && !latest.finalized && !latest.fixturesComplete ? 'live' : 'points'}
              </button>)}
            </div>
            {gap !== null && <strong className="fpl-scout-gap" role="status">{gap === 0 ? 'You and the Scout are level' : `${gap > 0 ? 'The Scout leads you' : 'You lead the Scout'} by ${Math.abs(gap)} point${Math.abs(gap) === 1 ? '' : 's'}`}</strong>}
            {preview ? <small>iPhone · {Math.max(0, Math.floor((Date.now()-preview.updated)/60000))}m ago{preview.chip && ' · ' + ({'3xc':'Triple Captain',bboost:'Bench Boost',freehit:'Free Hit',wildcard:'Wildcard'}[preview.chip] ?? preview.chip)}</small>
              : own && data.preferUpcoming && data.nextDeadline && !upcoming ? <Link to="/fpl/settings" state={{ fromFpl: true }}>Show next team · Sync iPhone</Link> : null}
          </div>
          <div className="fpl-pitch-controls"><div className="fpl-view-switch"><button aria-pressed={view === 'pitch'} onClick={() => setView('pitch')}>Pitch</button><button aria-pressed={view === 'table'} onClick={() => setView('table')}>Table</button></div>
            <div className="fpl-metric-select"><label>Player detail <select value={metric} onChange={e => setMetric(e.target.value)}>{[['opponent', 'Opposition'], ['now_cost', 'Price'], ['difficulty', 'Difficulty'], ['selected_by_percent', 'Ownership %'], ['ownership_count', 'Ownership count'], ['form', 'Form'], ['points_per_game', 'Points / match'], ['total_points', 'Total points'], ['minutes', 'Minutes / start'], ['ep_next', 'Next GW expected points']].map(([key, name]) => <option key={key} value={key}>{name}</option>)}</select></label></div></div>
            {!shown ? <p role="status">{past.error || 'Loading gameweek…'}</p> : <>
            {view === 'pitch' ? <SquadPitch chip={preview ? preview.chip : shown.chip} pointsLabel={showFixtures ? '' : shown.finalized ? 'Final points' : shown.fixturesComplete ? 'Provisional points' : 'Live points'} points={showFixtures ? null : shown.points} average={showFixtures ? null : shown.event.average_entry_score} value={money(preview?.value ?? shown.history.value)}
              rows={[1, 2, 3, 4, 5].map(position => (preview?.players ?? shown.players).filter(p => position === 5 ? p.pickPosition > 11 : p.pickPosition <= 11 && p.element_type === position).map(p => <PlayerCard key={p.id} pitchStatus={historical ? undefined : statuses.get(p.id)} player={p} data={shown} preview={showFixtures} metric={metric} onClick={() => openPlayer(p.id)} />))} /> : <div className="fpl-table-scroll"><table className="fpl-table"><thead><tr><th>Player</th><th>Role</th><th>{showFixtures ? 'Opponent' : 'Points'}</th><th>Price</th><th>Form</th><th>Owned</th></tr></thead><tbody>{(preview?.players ?? shown.players).map(p => <tr key={p.id}><th><button onClick={() => openPlayer(p.id)}>{p.web_name}</button></th><td>{p.isCaptain ? 'Captain' : p.isViceCaptain ? 'Vice captain' : p.pickPosition > 11 ? 'Bench' : 'Starter'}</td><td>{showFixtures ? opposition(p,shown) : `${p.rawPoints} × ${p.multiplier}`}</td><td>{money(p.now_cost)}</td><td>{p.form}</td><td>{p.selected_by_percent}%</td></tr>)}</tbody></table></div>}
            {!showFixtures && <EscapeDetails className="fpl-breakdown" open={shown.notes.length > 0}><summary>How {showingScout ? 'the Scout’s' : 'your'} score is calculated · {shown.points} pts</summary><p>{shown.grossPoints} squad points − {shown.transferCost} transfer cost = <strong>{shown.points} net points</strong>.</p>{shown.notes.map(note => <p key={note}>{note}</p>)}<p className="fpl-muted">{showingScout ? 'The Scout uses the £100m squad locked at the deadline. Captaincy and substitutions are calculated from player results.' : shown.finalized ? 'Official FPL multipliers and substitutions are applied.' : 'Points may change. Substitutions are projected after all of a player’s fixtures finish; official confirmation follows.'}</p></EscapeDetails>}
            </>}
          </section><aside className="fpl-rivals"><TodaysGames date={date} games={games} squad={showingScout && !historical ? shown : ownSquad} /><div className="fpl-section-heading"><h2>Rivals</h2><span>GW {data.event.id}</span></div><div className="fpl-rivals-labels"><span>Team</span><span>GW</span><span>Total</span></div>
            {sortSquads(pool, true).map(team => <Rival key={team.profile.id} data={team}
              rank={1 + pool.filter(other => seasonTotal(other) > seasonTotal(team)).length}
              previous={completeRanks ? 1 + pool.filter(other => other.previousTotal! > team.previousTotal!).length : 0}
              selected={!showingScout && team.profile.id === entry} own={team.profile.id === preferences.manager} onSelect={() => selectManager(team.profile.id)} onRemove={() => persist({ ...preferences, rivals: preferences.rivals.filter(value => value !== team.profile.id) })} />)}
            {pool.length < rivalIDs.length && <p className="fpl-muted">Some teams are still loading. Retrying automatically.</p>}
            <button className="fpl-add-rival" aria-expanded={addingRival} onClick={toggleAdd}>＋ Add rival</button>
            <div className="fpl-section-heading"><h3>Your leagues</h3><button className="fpl-league-manage" onClick={() => change({ section: 'leagues' })}>Manage</button></div>{leagues.map(l => <button className="fpl-league-link" key={l.id} onClick={() => change({ section: 'leagues', league: l.id })}><span className="fpl-league-initial">{l.name[0]}</span><span>{l.name}</span><strong>{l.entry_rank ? `#${l.entry_rank.toLocaleString()}` : '›'}</strong><LeagueTrend rank={l.entry_rank} previous={l.entry_last_rank} /></button>)}{!leagues.length && <p className="fpl-muted">No private leagues yet.</p>}
          </aside></div>
        </>}
        {section === 'leagues' && <><button className="fpl-back-to-pitch" onClick={leaveLeagues}>← Back to pitch</button><Leagues key={preferences.manager} data={data} profile={ownProfile} selected={league} preferences={preferences} persist={persist} select={id => change({ league: id })} selectManager={id => change({ entry: id, section: 'team', player: null }, route.search)} /></>}

      </>}
    </>}
    {entry && !setup && <footer className="fpl-settings"><Link to="/fpl/settings" state={{ fromFpl: true }}>{sync.conflict ? 'Resolve sync in FPL team settings' : 'FPL team settings'}</Link></footer>}
    {!setup && player && <PlayerPanel key={player} id={player} ownSquad={preferences.manager ? ownSquad : undefined} rivals={trackedSquads} picksComplete={ready && (!preferences.manager || !!ownSquad) && trackedSquads.length === trackedRivalIDs.length} onClose={() => change({ player: null })} />}
  </div>;
}
function Metric({ label, value }: { label: string; value: string | number | undefined }) { return <div><span>{label}</span><strong>{value ?? '—'}</strong></div>; }
function IDForm({ label, onSubmit, button, kind = 'entry' }: { label: string; onSubmit: (id: number) => Promise<void>; button: string; kind?: 'entry' | 'league' }) {
  const [input, setInput] = useState(''), [error, setError] = useState(''), [busy, setBusy] = useState(false);
  const submit = async (e: FormEvent) => { e.preventDefault(); const id = parseFplID(input, kind); if (!id) { setError(`Enter a valid ${kind === 'entry' ? 'manager' : 'league'} ID or official FPL link.`); return; } setBusy(true); setError(''); try { await onSubmit(id); setInput(''); } catch (error) { setError(error instanceof Error ? error.message : 'Unable to save.'); } finally { setBusy(false); } };
  return <form className="fpl-id-form" onSubmit={submit}><label>{label}<input value={input} onChange={e => setInput(e.target.value)} placeholder="e.g. 123456" required maxLength={300} /></label><button disabled={busy} type="submit">{busy ? 'Checking…' : button}</button>{error && <p className="fpl-error" role="alert">{error}</p>}</form>;
}
type PitchStatus = 'sent off' | 'substituted off' | 'playing' | 'inactive';
function opposition(p: SquadPlayer, data: Squad) { return p.fixtures.map(f => `${teamName(data.teams, f.team_h === p.team ? f.team_a : f.team_h, true)} (${f.team_h === p.team ? 'H' : 'A'})`).join(' · ') || 'No fixture'; }

function playerActivity(p: SquadPlayer, pitchStatus?: PitchStatus) {
  const sentOff = pitchStatus === 'sent off' || (p.fixtures.length === 1 ? p.stats.red_cards > 0 :
    p.fixtures.some(f => f.started && !f.finished && !f.finished_provisional && p.redCardFixtures?.includes(f.id)));
  const live = p.inPlay && !sentOff && (pitchStatus ? pitchStatus === 'playing' : p.stats.minutes > 0);
  return { sentOff, live };
}

function PlayerCard({ player: p, data, metric, onClick, pitchStatus, preview }: { preview?: boolean; pitchStatus?: PitchStatus; player: SquadPlayer; data: Squad; metric: string; onClick: () => void }) {
  const incoming = !preview && data.substitutions.some(s => s.incoming === p.id), outgoing = !preview && data.substitutions.some(s => s.outgoing === p.id);
  const { sentOff, live: playing } = playerActivity(p, pitchStatus);
  const live = !preview && playing;
  const displayPoints = p.pickPosition <= 11 ? p.rawPoints * p.multiplier : p.rawPoints;
  let detail: string;
  if (metric === 'opponent') detail = opposition(p,data);
  else if (metric === 'difficulty') detail = p.fixtures.map(f => `FDR ${f.team_h === p.team ? f.team_h_difficulty : f.team_a_difficulty}/5`).join(' · ') || 'No fixture';
  else if (metric === 'now_cost') detail = money(p.now_cost);
  else if (metric === 'ownership_count') detail = `≈ ${Math.round(data.totalPlayers * Number(p.selected_by_percent) / 100).toLocaleString()}`;
  else if (metric === 'minutes') detail = `${Math.round(p.minutes / Math.max(p.starts, 1))} mins / start`;
  else detail = String(p[metric as keyof Player] ?? '—') + (metric === 'selected_by_percent' ? '%' : metric === 'ep_next' ? ' xP' : '');
  const first = p.fixtures[0];
  const difficulty = first ? (first.team_h === p.team ? first.team_h_difficulty : first.team_a_difficulty) : 0;
  return <PitchCard player={p} onClick={onClick} label={`${p.first_name} ${p.second_name}, ${preview ? opposition(p,data) : displayPoints + ' points'}${sentOff ? ', sent off' : pitchStatus === 'substituted off' ? ', substituted off' : live ? ', live' : ''}${p.isCaptain ? ', captain' : ''}${incoming ? ', included substitute' : ''}${outgoing ? ', replaced starter' : ''}`}
    className={`${live ? 'is-live live-pulse-border ' : ''}${incoming ? 'is-incoming ' : ''}${outgoing ? 'is-outgoing' : ''}`}
    role={p.isCaptain ? 'C' : p.isViceCaptain ? 'V' : undefined}
    warning={p.status !== 'a' ? p.news || 'Availability concern' : undefined}
    detail={preview && metric === 'opponent' ? '' : detail} difficulty={difficulty}
    score={preview ? <span className={`fpl-opposition difficulty-${difficulty}`}>{opposition(p,data)}</span> : <>{p.started || p.stats.minutes ? displayPoints : '—'}{live && <small> LIVE</small>}</>}
    events={<>{p.stats.goals_scored > 0 && <span title="Goals">⚽{p.stats.goals_scored}</span>}{p.stats.assists > 0 && <span title="Assists" aria-label={`${p.stats.assists} assists`}><b className="fpl-assist-icon">A</b>{p.stats.assists}</span>}{p.stats.yellow_cards > 0 && <span title="Yellow card">🟨</span>}{(sentOff || p.stats.red_cards > 0) && <span title="Sent off">🟥</span>}{pitchStatus === 'substituted off' && !sentOff && <span className="fpl-sub-off" title="Substituted off">↓</span>}</>}
    footer={<>{incoming && <small>↑ Included</small>}{outgoing && <small>↓ Replaced</small>}</>} />;
}

const chipDetails: Record<string, {asset: string; explanation: string}> = {
  wildcard: { asset: 'FPLWildcardBadge', explanation: 'Make unlimited transfers to rebuild your entire squad.' },
  freehit: { asset: 'FPLFreeHitBadge', explanation: 'Change your squad for one Gameweek only, then return to your previous squad.' },
  bboost: { asset: 'FPLBenchBoostBadge', explanation: 'Score points from all 15 players in your squad for one Gameweek.' },
  '3xc': { asset: 'FPLTripleCaptainBadge', explanation: 'Your captain scores triple points instead of double.' },
};

function ChipBadge({chip, onPitch = false}: {chip?: string | null; onPitch?: boolean}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const code = chip?.trim().toLowerCase();
  const key = code?.startsWith('wildcard') ? 'wildcard' : code;
  if (!key || !Object.hasOwn(chipDetails, key)) return null;
  const {asset, explanation} = chipDetails[key];
  const name = chipName(key);
  const src = `/generated-assets/${asset}.png`;
  if (!onPitch) return <img className="fpl-inline-chip" src={src} alt={`${name} active this gameweek`} />;
  return <>
    <button type="button" className="fpl-pitch-chip" aria-label={`About ${name}`} aria-haspopup="dialog" onClick={() => dialog.current?.showModal()}>
      <img src={src} alt={`${name} active this gameweek`} />
    </button>
    <dialog ref={dialog} className="fpl-chip-dialog" aria-label={name}>
      <img src={src} alt="" />
      <h2>{name}</h2><p>{explanation}</p>
      <button type="button" onClick={() => dialog.current?.close()}>Close</button>
    </dialog>
  </>;
}

export function SquadPitch({rows, pointsLabel, points, average, value, chip}: {
  chip?: string | null;
  rows: ReactNode[][]; pointsLabel: string; points: ReactNode; average?: number | null; value: string;
}) {
  const pitch = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const element = pitch.current;
    if (!element) return;
    const fit = () => {
      const nav = document.querySelector('.main-nav');
      const inset = nav && getComputedStyle(nav).position === 'fixed' ? nav.getBoundingClientRect().height : 0;
      const height = Math.max(228, (window.visualViewport?.height ?? window.innerHeight) - inset - (element.getBoundingClientRect().top + window.scrollY) - 8);
      element.style.setProperty('--pitch-available-height', `${height}px`);
    };
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(element.closest('.fpl-page')!);
    element.closest('.fpl-page')?.querySelectorAll('.fpl-heading,.fpl-manager-strip,.fpl-week-row,.fpl-pitch-controls').forEach(node => observer.observe(node));
    const header = document.querySelector('.site-header');
    if (header) observer.observe(header);
    const nav = document.querySelector('.main-nav');
    if (nav) observer.observe(nav);
    window.visualViewport?.addEventListener('resize', fit);
    window.addEventListener('resize', fit);
    return () => { observer.disconnect(); window.visualViewport?.removeEventListener('resize', fit); window.removeEventListener('resize', fit); };
  }, []);
  return <>
    <div className="fpl-pitch" ref={pitch}>
      <PitchMarkings />
      {points != null && <div className="fpl-pitch-stat fpl-points-stat"><span>{pointsLabel}</span><strong>{points}</strong>{average != null && <small>GW average: {average}</small>}</div>}
      <div className="fpl-pitch-stat fpl-value-stat"><span>Team value</span><strong>{value}</strong></div>
      {rows.slice(0,4).map((row,i)=><div className="fpl-position" key={i}>{row}{i === 3 && <ChipBadge chip={chip} onPitch />}</div>)}
    </div>
    <div className="fpl-bench"><h3>Bench <span>In substitution order</span></h3><div className="fpl-position">{rows[4]}</div></div>
  </>;
}

type PortraitPlayer = Pick<Player,'code' | 'web_name'>;
export function PitchCard({player, onClick, label, className, role, warning, detail, difficulty, score, events, footer}: {
  player: PortraitPlayer; onClick: () => void; label: string; className: string; role?: string; warning?: string;
  detail: string; difficulty?: number | null; score: ReactNode; events?: ReactNode; footer?: ReactNode;
}) {
  return <button className={('fpl-player '+className).trim()} onClick={onClick} aria-label={label} title={label}>
    <span className={`fpl-player-detail difficulty-${difficulty ?? 0}`}>{detail}</span>
    <span className="fpl-player-photo" data-initials={player.web_name.slice(0,2).toUpperCase()}>
      <PlayerPortrait key={player.code} player={player} />
      {role && <b>{role}</b>}
      {warning && <span title={warning} aria-label={warning}>!</span>}
    </span>
    <strong>{player.web_name}</strong><span className="fpl-player-score">{score}</span>
    <span className="fpl-player-events">{events}</span>{footer}
  </button>;
}
export function PlayerPortrait({ player }: { player: PortraitPlayer }) {
  const [source, setSource] = useState(0);
  const candidates = playerImageCandidates(player);
  return source < candidates.length ? <img src={candidates[source]} width="110" height="140" alt="" loading="lazy" onError={() => setSource(value => value + 1)} /> : <span className="fpl-portrait-fallback" aria-label="Portrait unavailable">{player.web_name.slice(0, 2).toUpperCase()}</span>;
}
function ManagerBadge({ profile }: { profile: Pick<Profile, 'id' | 'club_badge_src' | 'player_first_name' | 'player_last_name'> }) {
  const [failed, setFailed] = useState(false);
  return <span className={`fpl-manager-badge colour-${profile.id % 6}`}>{profile.club_badge_src && !failed ? <img src={profile.club_badge_src} alt="" width="64" height="64" loading="lazy" onError={() => setFailed(true)} /> : <span>{managerInitials(profile)}</span>}</span>;
}
function LeagueTrend({ rank, previous }: { rank: number; previous: number }) {
  const direction = !rank || !previous ? 'new' : rank < previous ? 'up' : rank > previous ? 'down' : 'same';
  const label = direction === 'new' ? 'No previous rank' : direction === 'same' ? 'Rank unchanged' : `${direction === 'up' ? 'Up' : 'Down'} ${Math.abs(previous - rank)} places`;
  return <span className={`fpl-league-trend trend-${direction}`} aria-label={label} title={label}>{direction === 'up' ? '↑' : direction === 'down' ? '↓' : direction === 'same' ? '=' : '—'}</span>;
}
const fetchGames = (date: string, signal: AbortSignal) => fetchTableMatches(['Premier League'], date, signal);

type MatchSquad = Pick<Squad, 'teams' | 'players'>;

function matchPlayers(match: Match, squad: MatchSquad) {
  const clubIDs = (name: string, short?: string | null) => {
    const keys = [...teamIdentityKeys(name), ...teamIdentityKeys(short || name)];
    return squad.teams.filter(team => [team.name, team.short_name].some(alias =>
      teamIdentityKeys(alias).some(key => keys.includes(key)))).map(team => team.id);
  };
  const home = clubIDs(match.homeTeam, match.homeShortName);
  const away = clubIDs(match.awayTeam, match.awayShortName);
  return squad.players.flatMap(player => {
    const fixture = player.fixtures.find(f => (home.includes(f.team_h) || away.includes(f.team_a))
      && f.kickoff_time && localDate(new Date(f.kickoff_time)) === match.date);
    return fixture ? [{ player, fixture, isHome: fixture.team_h === player.team }] : [];
  });
}

function usePitchMatchDetails(matches: Match[] | undefined, squad: MatchSquad | undefined) {
  const [details, setDetails] = useState<Record<string, MatchDetails>>({});
  const ids = squad ? (matches || []).filter(m => m.matchDetailsId && (isMatchLive(m) || isMatchFinished(m))
    && matchPlayers(m, squad).length).map(m => m.matchDetailsId!).join(',') : '';
  useEffect(() => {
    if (!ids) return;
    const controller = new AbortController();
    void Promise.all(ids.split(',').map(async id => {
      try {
        const raw = await fetchFantasy<Record<string, unknown>>(`/api/v1/matches/${encodeURIComponent(id)}`, controller.signal);
        const detail = normalizeMatchDetails(raw);
        if (!controller.signal.aborted) setDetails(old => ({ ...old, [id]: detail }));
      } catch { /* Retain the last incidents until the next scores refresh. */ }
    }));
    return () => controller.abort();
  }, [ids, matches]);
  return details;
}

function playerStatuses(squad: MatchSquad | undefined, matches: Match[] | undefined, details: Record<string, MatchDetails>) {
  const pitchStatuses = new Map<number, PitchStatus>();
  if (!squad) return pitchStatuses;
  for (const match of matches || []) {
    const detail = details[match.matchDetailsId || ''];
    if (!detail) continue;
    for (const { player, fixture, isHome } of matchPlayers(match, squad)) {
      if (player.inPlay && (fixture.finished || fixture.finished_provisional)) continue;
      const full = buildPlayerNameLookup([player.first_name, player.second_name].filter(Boolean).join(' '));
      const short = buildPlayerNameLookup(player.web_name);
      const samePlayer = (name: string) => {
        const candidate = buildPlayerNameLookup(name);
        return candidate.full === short.full || matchPlayerNameLookup(candidate, full) >= 2
          || (!candidate.full.includes(' ') && candidate.full === full.last);
      };
      const lineup = isHome ? detail.teamLineups?.home : detail.teamLineups?.away;
      if ((isHome ? detail.homeRedCards : detail.awayRedCards).some(card => samePlayer(card.player))) pitchStatuses.set(player.id, 'sent off');
      else if (lineup?.substitutions.some(sub => samePlayer(sub.playerOff.name))) pitchStatuses.set(player.id, 'substituted off');
      else if (lineup?.startingLineup.some(p => samePlayer(p.name)) ||
        lineup?.substitutions.some(sub => samePlayer(sub.playerOn.name))) pitchStatuses.set(player.id, 'playing');
      else if (lineup?.substitutes.some(p => samePlayer(p.name))) pitchStatuses.set(player.id, 'inactive');
    }
  }
  return pitchStatuses;
}

function matchContribution(match: Match, squad?: Squad) {
  if (!squad) return null;
  let points = 0;
  const names: string[] = [];
  for (const { player, fixture } of matchPlayers(match, squad)) {
    if (player.multiplier <= 0) continue;
    names.push(player.web_name);
    points += player.multiplier * (player.fixtures.length === 1 ? player.rawPoints : player.fixturePoints?.[fixture.id] ?? 0);
  }
  return names.length ? { names, points } : null;
}



function GameStatus({ match }: { match: Match }) {
  const state = useKickoffState(match);
  const live = isMatchLive(match);
  return <small className={live ? liveClockClass(match) : undefined}>
    {live && <><span className="live-dot" aria-hidden="true" /><span className="sr-only">Live </span></>}
    {state && state !== "Scheduled" ? <KickoffPill state={state} /> : displayStatus(match)}
  </small>;
}

export function TodaysGames({ squad, date, games }: { squad?: Squad; date: string; games: { data?: Match[]; error?: string } }) {
  const matches = (games.data || []).filter(match => match.date === date && match.league === 'Premier League')
    .sort((a, b) => a.time.localeCompare(b.time));
  if (!matches.length && !games.error) return null;
  return <section className="fpl-games"><div className="fpl-section-heading"><h2>Today's games</h2></div>
    {games.error && <small>{matches.length ? 'Scores may be delayed.' : 'Scores temporarily unavailable.'}</small>}
    {matches.map(match => {
      const contribution = matchContribution(match, squad);
      const score = match.homeScore != null && match.awayScore != null ? `${match.homeScore}–${match.awayScore}` : 'v';
      return <Fragment key={match.id}><Link className="fpl-game" to={matchPath(match)} state={{ match }}>
        <GameStatus match={match} /><span>{match.homeShortName || match.homeTeam}</span>
        <strong>{score}</strong><span>{match.awayShortName || match.awayTeam}</span>
        {contribution ? <b className="fpl-game-points" data-colour={pointsColour(contribution.points)} title={contribution.names.join(', ')}
          aria-label={`${contribution.points} FPL points from ${contribution.names.join(', ')}`}>{contribution.points} {Math.abs(contribution.points) === 1 ? 'pt' : 'pts'}</b>
          : squad && <b className="fpl-game-points" data-colour="grey" title="No scoring FPL players">
            <span aria-hidden="true">-</span><span className="sr-only">No scoring FPL players</span>
          </b>}
      </Link><KickoffNotice match={match} /></Fragment>;
    })}
  </section>;
}

function Rival({ rank, previous, data, selected, own, onSelect, onRemove }: { rank: number; previous: number; data: Squad; selected: boolean; own: boolean; onSelect: () => void; onRemove: () => void }) {
  return <div className={`fpl-rival${own ? ' is-you' : ''}${selected ? ' selected' : ''}`}><button onClick={onSelect}><ManagerBadge profile={data.profile} /><span><strong><ChipBadge chip={data.chip} />{data.profile.name}{own ? ' · You' : ''}</strong><small>{data.profile.player_first_name} {data.profile.player_last_name}</small></span><strong>{data.points}</strong><strong>{seasonTotal(data).toLocaleString()}</strong><LeagueTrend rank={rank} previous={previous} /></button>{own ? <span className="fpl-remove-space" aria-hidden="true" /> : <button className="fpl-remove" aria-label={`Remove rival ${data.profile.name}`} onClick={onRemove}>×</button>}</div>;
}
function useRivalSquads(ids: number[], event?: number) {
  const [squads, setSquads] = useState<Record<number, Squad>>({});
  const key = ids.join(',');
  useEffect(() => {
    if (!event) return;
    let stopped = false, running = false;
    const controller = new AbortController();
    const load = async () => {
      if (running || document.hidden) return;
      running = true;
      const queue = key.split(',').filter(Boolean).map(Number);
      await Promise.all(Array.from({ length: Math.min(6, queue.length) }, async () => {
        while (queue.length && !stopped) {
          const id = queue.shift()!;
          try { const value = await fetchFantasy<Squad>(`/api/fpl/entry/${id}?event=${event}`, controller.signal); if (!stopped) setSquads(previous => ({ ...previous, [id]: value })); } catch { /* Keep the last successful score and retry. */ }
        }
      }));
      running = false;
    };
    void load();
    const timer = setInterval(load, 30_000); document.addEventListener('visibilitychange', load);
    return () => { stopped = true; controller.abort(); clearInterval(timer); document.removeEventListener('visibilitychange', load); };
  }, [key, event]);
  return Object.fromEntries(Object.entries(squads).filter(([, value]) => value.event.id === event));
}
export function PitchMarkings() {
  return <svg className="fpl-pitch-markings" viewBox="0 0 600 800" preserveAspectRatio="none" aria-hidden="true"><rect x="12" y="12" width="576" height="776" rx="18" /><path d="M12 400H588M160 12V150H440V12M230 12V65H370V12M160 788V650H440V788M230 788V735H370V788" /><circle cx="300" cy="400" r="75" /><circle cx="300" cy="400" r="3" /><path d="M240 150Q300 205 360 150M240 650Q300 595 360 650" /></svg>;
}
function Leagues({ data, profile, selected, preferences, persist, select, selectManager }: { data: Squad; profile?: Profile; selected: number | null; preferences: Preferences; persist: (p: Preferences) => void; select: (id: number) => void; selectManager: (id: number) => void }) {
  const [page, setPage] = useState(1);
  const leagues = visibleLeagues(profile, preferences.leagues, preferences.leagueOrder);
  const id = selected || leagues[0]?.id;
  const result = useResource<LeagueData>(id ? `/api/fpl/league/${id}?page=${page}` : null, 60_000);
  const chips = useResource<Record<number, string>>(id && result.data
    ? `/api/fpl/league/${id}/chips/${data.event.id}?page=${page}` : null, 300_000);
  useEffect(() => setPage(1), [id]);
  return <div className="fpl-leagues"><aside><h2>Leagues</h2>{leagues.map((l, index) => <div className="fpl-league-choice" key={l.id}><button aria-pressed={id === l.id} onClick={() => { setPage(1); select(l.id); }}>{l.name}</button><button aria-label={`Move ${l.name} up`} disabled={index === 0} onClick={() => { const next = leagues.map(l => l.id); [next[index - 1], next[index]] = [next[index], next[index - 1]]; persist({ ...preferences, leagueOrder: next }); }}>↑</button>{preferences.leagues.some(saved => saved.id === l.id) && !profile?.leagues.classic.some(owned => owned.id === l.id && owned.league_type === 'x') && <button aria-label={`Unsave ${l.name}`} onClick={() => persist({ ...preferences, leagues: preferences.leagues.filter(saved => saved.id !== l.id) })}>×</button>}</div>)}<IDForm kind="league" label="League ID or link" button="Save league" onSubmit={async id => { const value = await fetchFantasy<LeagueData>(`/api/fpl/league/${id}`); persist({ ...preferences, leagues: [...preferences.leagues.filter(l => l.id !== id), value.league] }); select(id); }} /></aside><section>
    <h2>{result.data?.league.name || 'League standings'}</h2><p className="fpl-muted">Official FPL standings update independently of live squad scores. GW points use FPL’s current gameweek.</p>
    {result.error && <p role="alert">{result.error} <button onClick={result.retry}>Retry</button></p>}{!id && <p>Add a classic league to see its standings.</p>}{id && result.loading && <p role="status">Updating standings…</p>}
    {result.data && <><div className="fpl-table-scroll"><table className="fpl-table"><thead><tr><th>Rank</th><th>Change</th><th>Team / manager</th><th>GW</th><th>Overall</th></tr></thead><tbody>{result.data.standings.results.map(row => <tr key={row.entry} onClick={() => selectManager(row.entry)} className={row.entry === preferences.manager ? 'is-you' : ''}><td>{row.rank.toLocaleString()}</td><td>{row.last_rank ? row.last_rank - row.rank > 0 ? `↑ ${row.last_rank - row.rank}` : row.last_rank - row.rank < 0 ? `↓ ${row.rank - row.last_rank}` : '—' : 'New'}</td><th><button className="fpl-league-team"><ManagerBadge profile={{ id: row.entry, club_badge_src: row.club_badge_src || undefined, player_first_name: row.player_name.split(/\s+/)[0], player_last_name: row.player_name.split(/\s+/).slice(1).join(' ') }} /><span>{row.entry_name}{row.entry === preferences.manager ? ' · You' : ''}<small>{row.player_name}</small></span></button></th><td><ChipBadge chip={chips.data?.[row.entry]} />{row.event_total}</td><td>{row.total.toLocaleString()}</td></tr>)}</tbody></table></div><div className="fpl-pagination"><button disabled={page <= 1} onClick={() => setPage(p => p - 1)}>Previous</button><span>Page {page}</span><button disabled={!result.data.standings.has_next} onClick={() => setPage(p => p + 1)}>Next</button></div></>}
  </section></div>;
}
export function ScoutPlayerPanel({ manager, rivalIDs, event, ...props }: {
  manager?: number | null; rivalIDs: number[]; event?: number;
  id: number; onClose: () => void; children: ReactNode;
}) {
  const ids = [...new Set(rivalIDs.filter(id => id !== manager))];
  const first = manager || ids[0];
  const firstSquad = useResource<Squad>(first ? `/api/fpl/entry/${first}${event ? "?event=" + event : ""}` : null, 30_000).data;
  const otherSquads = useRivalSquads(ids.filter(id => id !== first), event ?? firstSquad?.event.id);
  const rivals = ids.flatMap(id => (id === first ? firstSquad : otherSquads[id]) ?? []);
  return <PlayerPanel {...props} ownSquad={manager ? firstSquad : undefined} rivals={rivals}
    picksComplete={(!manager || !!firstSquad) && rivals.length === ids.length} />;
}

export function PlayerPanel({ id, ownSquad, rivals, picksComplete, onClose, children }: {
  id: number; ownSquad?: Squad; rivals: Squad[]; picksComplete: boolean; onClose: () => void; children?: ReactNode;
}) {
  const pickedPlayer = (team: Squad) => team.players.some(player => player.id === id);
  const owners = sortSquads(rivals.filter(pickedPlayer));
  if (ownSquad && pickedPlayer(ownSquad)) owners.unshift(ownSquad);
  const state = useResource<PlayerData>(`/api/fpl/player/${id}`);
  const [tab, setTab] = useState('overview');
  const [live, setLive] = useState<LiveMatch | null>(null);
  const [target, setTarget] = useState<{ fixtures: boolean; id: number } | null>(null);
  const [comparison, setComparison] = useState<number[]>([]);
  const [category, setCategory] = useState<'similar_value' | 'budget'>('similar_value');
  const recommendations = useResource<{ similar_value: { element_id: number }[]; budget: { element_id: number }[]; stale?: boolean }>(tab === 'comparison' ? `/api/v1/fantasy/transfers/recommendations/${id}` : null);
  const panel = useRef<HTMLDialogElement>(null);
  useEffect(() => { const previous = document.activeElement as HTMLElement; panel.current?.showModal(); return () => previous?.focus(); }, []);
  const data = state.data, p = data?.player;
  const matches = data ? playerMatches(data, live) : null;
  const alternatives = (recommendations.data?.[category] || []).flatMap(item => { const candidate = data?.alternatives.find(p => p.id === item.element_id); return candidate ? [candidate] : []; });
  const metrics: [string, (p: Player) => string | number][] = [['Price', p => money(p.now_cost)], ['Next GW xP', p => p.ep_next || '—'], ['Form', p => p.form], ['Points / match', p => p.points_per_game], ['Total points', p => p.total_points], ['Ownership', p => `${p.selected_by_percent}%`], ['Minutes', p => p.minutes], ['Goals', p => p.goals_scored], ['Assists', p => p.assists], ['Clean sheets', p => p.clean_sheets], ['Bonus', p => p.bonus], ['Expected goals', p => p.expected_goals], ['Expected assists', p => p.expected_assists], ['ICT index', p => p.ict_index]];
  return <dialog className={`fpl-player-panel${tab === 'comparison' ? ' fpl-panel-wide' : ''}`} ref={panel} aria-labelledby="fpl-player-title"
    onCancel={e => { e.preventDefault(); onClose(); }}><div className="fpl-panel-inner"><div className="fpl-section-heading"><h2 id="fpl-player-title">{p ? `${p.first_name} ${p.second_name}` : 'Player details'}</h2><button autoFocus onClick={onClose} aria-label="Close player details">×</button></div>
    {state.error && <p role="alert">{state.error} <button onClick={state.retry}>Retry</button></p>}{state.loading && <p role="status">Loading player analysis…</p>}
    {data && p && <><div className="fpl-player-hero"><PlayerPortrait key={p.code} player={p} /><div><p>{teamName(data.teams, p.team)}</p><strong>{money(p.now_cost)}</strong>
        {live?.match && !isMatchFinished(normalizeMatch(live.match)) && typeof live.fpl_points === 'number' &&
          <PlayerMatchPoints points={live.fpl_points} />}
      </div></div>
      <PlayerLiveMatch key={id} playerID={String(id)} fantasy onUpdate={setLive} />
      {p.news && <p className="fpl-availability">{p.news}</p>}
      {matches && <MatchSummary data={data} {...matches} jump={next => { setTarget(next); setTab('matches'); }} />}
      {owners.length > 0 && <section aria-label="Picked by"><h3>Picked by</h3>
        <ul className="fpl-manager-strip fpl-picked-by">{owners.map(({ profile }) => <li className={profile.id === ownSquad?.profile.id && owners.length > 1 ? "fpl-manager-pill has-rival-separator" : "fpl-manager-pill"} key={profile.id}>
          <ManagerBadge profile={profile} /><span>{profile.id === ownSquad?.profile.id ? 'You' : [profile.player_first_name, profile.player_last_name].filter(Boolean).join(' ') || profile.name}</span>
        </li>)}</ul>
      </section>}
      {(!picksComplete || owners.length === 0) && <p className="fpl-muted">{picksComplete ? 'None of your rivals have picked this player' : 'Some picks are unavailable for this gameweek'}</p>}
      <p className="fpl-xp">{p.ep_next ?? '—'} expected points next GW</p>
      <nav className="fpl-tabs" aria-label="Player analysis">{['overview', 'matches', 'stats', 'comparison'].map(name => <button key={name} aria-current={tab === name ? 'page' : undefined} onClick={() => { setTarget(null); setTab(name); }}>{name[0].toUpperCase() + name.slice(1)}</button>)}</nav>
      {tab === 'overview' && <div className="fpl-player-metrics">{metrics.slice(0, 6).map(([label, fn]) => <Metric key={label} label={label} value={fn(p)} />)}</div>}
      {tab === 'matches' && matches && <MatchList data={data} {...matches} target={target} />}
      {tab === 'stats' && <><div className="fpl-player-metrics">{metrics.map(([label, fn]) => <Metric key={label} label={label} value={fn(p)} />)}</div><p className="fpl-muted">ICT combines influence, creativity and threat. Expected points are forecasts, not earned points.</p></>}
      {tab === 'comparison' && <><h3>Compare replacements</h3><p className="fpl-muted">Ranked by the same Top Scores recommendations used in the app. Select up to three players to compare.</p><div className="fpl-view-switch"><button aria-pressed={category === 'similar_value'} onClick={() => setCategory('similar_value')}>Similar value</button><button aria-pressed={category === 'budget'} onClick={() => setCategory('budget')}>Budget</button></div>{recommendations.loading && <p role="status">Finding replacements…</p>}{recommendations.error && <p role="alert">{recommendations.error} <button onClick={recommendations.retry}>Retry</button></p>}{recommendations.data?.stale && <p className="fpl-muted">Showing cached recommendations while they refresh.</p>}{recommendations.data && !alternatives.length && <p>No recommendations in this category.</p>}<div className="fpl-comparison-picks">{alternatives.map(candidate => <label key={candidate.id}><input type="checkbox" checked={comparison.includes(candidate.id)} disabled={comparison.length >= 3 && !comparison.includes(candidate.id)} onChange={e => setComparison(ids => e.target.checked ? [...ids, candidate.id] : ids.filter(value => value !== candidate.id))} />{candidate.web_name} <small>{money(candidate.now_cost)}</small></label>)}</div><div className="fpl-table-scroll"><table className="fpl-table"><thead><tr><th>Metric</th>{[p, ...data.alternatives.filter(candidate => comparison.includes(candidate.id))].map(candidate => <th key={candidate.id}>{candidate.web_name}</th>)}</tr></thead><tbody>{metrics.map(([label, fn]) => <tr key={label}><th>{label}</th>{[p, ...data.alternatives.filter(candidate => comparison.includes(candidate.id))].map(candidate => <td key={candidate.id}>{fn(candidate)}</td>)}</tr>)}</tbody></table></div></>}
    </>}
    {children}
  </div></dialog>;
}
