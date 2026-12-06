import { Fragment, useLayoutEffect, useRef, useState } from 'react';
import { normalizeMatch } from '../api';
import { isMatchFinished, isMatchLive } from '../matchState';
import { pointsColour, type PlayerData } from '../fantasyData';
import type { LiveMatch } from './PlayerLiveMatch';
import { TeamCrest } from './FixtureRow';

type Played = PlayerData['history'][number] & { live?: string; beforeKickoff?: boolean; pending?: boolean; minutesPending?: boolean };
type Target = { fixtures: boolean; id: number };

export function playerMatches(data: PlayerData, live: LiveMatch | null) {
  // FPL can put an unplayed fixture in history with placeholder zeroes.
  const now = Date.now();
  const history: Played[] = data.history.map(h =>
    h.total_points === 0 && h.minutes === 0 && h.team_h_score == null && h.team_a_score == null &&
      Date.parse(h.kickoff_time || '') > now ? { ...h, beforeKickoff: true } : h
  ).sort(
    (a, b) => b.round - a.round || (b.kickoff_time || '').localeCompare(a.kickoff_time || ''),
  );
  const played = new Set(history.map((h) => h.fixture));
  const fixtures = data.fixtures
    .filter((f) => !f.finished && !played.has(f.id))
    .sort(
      (a, b) => (a.event || 99) - (b.event || 99) || (a.kickoff_time || '~').localeCompare(b.kickoff_time || '~'),
    );
  if (!live?.match) return { history, fixtures };
  const match = normalizeMatch(live.match);
  const finished = isMatchFinished(match);
  if (!finished && !isMatchLive(match)) return { history, fixtures };
  // Older servers only supply points and kickoff. Ignore unrelated cup appearances.
  const matches = (id: number, kickoff?: string) =>
    live.fpl_fixture_id != null
      ? id === live.fpl_fixture_id
      : live.fpl_points != null && !!kickoff && Date.parse(kickoff) === Date.parse(match.kickoffAt || '');
  const past = history.filter((h) => matches(h.fixture, h.kickoff_time));
  const next = fixtures.filter((f) => matches(f.id, f.kickoff_time));
  if (past.length + next.length !== 1) return { history, fixtures };
  const h = past[0],
    f = next[0];
  const row: Played = h
    ? { ...h }
    : {
        fixture: f.id,
        round: f.event,
        opponent_team: f.is_home ? f.team_a : f.team_h,
        was_home: !!f.is_home,
        kickoff_time: f.kickoff_time,
        total_points: 0,
        minutes: 0,
        goals_scored: 0,
        assists: 0,
        pending: live.fpl_points == null,
        minutesPending: live.stats?.minutes_played == null,
      };
  if (row.beforeKickoff) {
    row.beforeKickoff = false;
    row.pending = live.fpl_points == null;
    row.minutesPending = live.stats?.minutes_played == null;
  }
  row.live = finished ? undefined : match.scoreStatus === 'HT' ? 'HT' : 'Live';
  row.team_h_score = match.homeScore ?? row.team_h_score;
  row.team_a_score = match.awayScore ?? row.team_a_score;
  row.total_points = live.fpl_points ?? row.total_points;
  if (!finished || !h || (live.stats?.minutes_played ?? 0) > h.minutes) {
    row.minutes = live.stats?.minutes_played ?? row.minutes;
    row.goals_scored = live.stats?.goals ?? row.goals_scored;
    row.assists = live.stats?.goal_assist ?? row.assists;
  }
  if (h) history[history.indexOf(h)] = row;
  else {
    history.unshift(row);
    fixtures.splice(fixtures.indexOf(f), 1);
  }
  return { history, fixtures };
}

function PointsPill({ row, label }: { row: Played; label?: string }) {
  return (
    <b className="fpl-game-points" data-colour={row.beforeKickoff || row.pending ? 'grey' : pointsColour(row.total_points)}>
      {row.beforeKickoff ? 'TBC' : row.pending ? '—' : label ?? row.total_points}
    </b>
  );
}

function MinutesPill({ row }: { row: Played }) {
  if (row.beforeKickoff || row.minutesPending) return <b className="fpl-game-points" data-colour="grey" title="Minutes pending">—</b>;
  const points = row.minutes >= 60 ? 2 : row.minutes > 0 ? 1 : 0;
  const label = points + (points === 1 ? ' appearance point' : ' appearance points');
  return (
    <b className="fpl-game-points" data-colour={['red', 'amber', 'green'][points]} title={label}>
      {row.minutes}
    </b>
  );
}

function result(h: Played) {
  const [us, them] = h.was_home ? [h.team_h_score, h.team_a_score] : [h.team_a_score, h.team_h_score];
  if (us == null || them == null) return h.live || '—';
  return (h.live || (us === them ? 'D' : us > them ? 'W' : 'L')) + ' ' + us + '–' + them;
}

type Props = ReturnType<typeof playerMatches> & { data: PlayerData };
function opponent(data: PlayerData, id: number, home: boolean) {
  const team = data.teams.find((t) => t.id === id);
  const name = team?.name || 'Unknown';
  const side = home ? ' (H)' : ' (A)';
  return {
    name: name + side,
    short: (team?.short_name || name.slice(0, 3)) + side,
    crest: <TeamCrest name={name} shortName={team?.short_name} />,
  };
}

export function MatchSummary({ data, history, fixtures, jump }: Props & { jump: (target: Target) => void }) {
  const recent = history.slice(0, 5).reverse();
  const total = recent.reduce((sum, h) => sum + h.total_points, 0);
  return (
    <section className="fpl-match-summary">
      <section>
        <h3>
          Form{' '}
          <small>
            {recent.length > 0 &&
              (recent.some((h) => h.pending)
                ? 'Points pending'
                : total + ' pts' + (recent.some((h) => h.live) ? ' · includes live match' : ''))}
          </small>
        </h3>
        {!recent.length && 'No match history yet'}
        <div>
          {recent.map((h) => {
            const team = opponent(data, h.opponent_team, h.was_home);
            const points = h.beforeKickoff ? 'TBC' : h.pending ? '—' : h.total_points + (h.total_points === 1 ? ' pt' : ' pts');
            return (
              <button
                key={h.fixture}
                onClick={() => jump({ fixtures: false, id: h.fixture })}
                aria-label={`GW${h.round} ${team.name}, ${points}${h.live ? ', live' : ''}, show match details`}
              >
                GW{h.round}
                {team.crest}
                <b>{team.short}</b>
                <PointsPill row={h} label={points} />
                {h.live && <span>LIVE</span>}
              </button>
            );
          })}
        </div>
      </section>
      <section>
        <h3>
          Fixtures <small>Difficulty · 1 easy to 5 hard</small>
        </h3>
        {!fixtures.length && 'No upcoming fixtures published'}
        <div>
          {fixtures.slice(0, 5).map((f) => {
            const team = opponent(data, f.is_home ? f.team_a : f.team_h, !!f.is_home);
            const week = f.event ? 'GW' + f.event : 'TBC';
            return (
              <button
                key={f.id}
                onClick={() => jump({ fixtures: true, id: f.id })}
                aria-label={`${week} ${team.name}, difficulty ${f.difficulty ?? 'unknown'}, show fixture details`}
              >
                {week}
                {team.crest}
                <b>{team.short}</b>
                <strong data-fdr={f.difficulty}>{f.difficulty ?? '—'}</strong>
              </button>
            );
          })}
        </div>
      </section>
    </section>
  );
}

function breakdown(h: Played) {
  const stats = [
    ['Starts', h.starts],
    ['Bonus', h.bonus],
    ['Clean sheets', h.clean_sheets],
    ['Conceded', h.goals_conceded],
    ['Saves', h.saves],
    ['Yellow cards', h.yellow_cards],
    ['Red cards', h.red_cards],
    ['Own goals', h.own_goals],
    ['xG', h.expected_goals],
    ['xA', h.expected_assists],
    ['Defensive contributions', h.defensive_contribution],
  ].filter(([, v]) => v != null);
  return stats.length
    ? stats.map(([label, value]) => (
        <span key={label}>
          {label} <b>{value}</b>
        </span>
      ))
    : 'Full statistics pending';
}

export function MatchList({ data, history, fixtures, target }: Props & { target: Target | null }) {
  const [future, setFuture] = useState(target?.fixtures ?? false);
  const [expanded, setExpanded] = useState<number | undefined>(target?.id);
  const [all, setAll] = useState(false);
  const root = useRef<HTMLElement>(null);
  useLayoutEffect(() => {
    if (!target) return;
    setFuture(target.fixtures);
    setExpanded(target.id);
  }, [target]);
  useLayoutEffect(() => {
    if (!target || future !== target.fixtures || expanded !== target.id) return;
    const row = root.current?.querySelector<HTMLElement>(`[data-match="${target.id}"]`);
    row?.focus({ preventScroll: true });
    row?.scrollIntoView({ block: 'center' });
  }, [target, future, expanded]);
  return (
    <section ref={root} className="fpl-match-list">
      <h3>This season</h3>
      <div className="fpl-view-switch">
        {['History', 'Fixtures'].map((name, i) => (
          <button key={name} aria-pressed={future === !!i} onClick={() => setFuture(!!i)}>
            {name}
          </button>
        ))}
      </div>
      {future ? (
        fixtures.length ? (
          <table className="fpl-table">
            <thead>
              <tr>
                <th>GW</th>
                <th>Opponent</th>
                <th>Difficulty</th>
                <th>xP</th>
              </tr>
            </thead>
            <tbody>
              {fixtures.map((f, index) => {
                const team = opponent(data, f.is_home ? f.team_a : f.team_h, !!f.is_home);
                const previous = fixtures[index - 1]?.event ?? history[0]?.round;
                const blanks = previous && f.event > previous + 1 ? f.event - previous - 1 : 0;
                return (
                  <Fragment key={f.id}>
                    {blanks > 0 && (
                      <tr>
                        <td>
                          {previous + 1}
                          {blanks > 1 ? '–' + (f.event - 1) : ''}
                        </td>
                        <td colSpan={3}>No fixture scheduled</td>
                      </tr>
                    )}
                    <tr tabIndex={-1} data-match={f.id} className={expanded === f.id ? 'is-you' : ''}>
                      <td>{f.event || 'TBC'}</td>
                      <td>
                        {team.crest}
                        {team.name}
                      </td>
                      <td>
                        <b data-fdr={f.difficulty}>{f.difficulty ?? '—'}</b>
                      </td>
                      <td>{f.xp?.toFixed(1) ?? '—'}</td>
                    </tr>
                  </Fragment>
                );
              })}
            </tbody>
          </table>
        ) : (
          <p>No upcoming fixtures published.</p>
        )
      ) : history.length ? (
        <>
          <table className="fpl-table">
            <thead>
              <tr>
                <th>GW</th>
                <th>Opponent</th>
                <th>Result</th>
                <th>Pts</th>
                <th>Min</th>
                <th title="Goals">G</th>
                <th title="Assists">A</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {history.slice(0, all ? undefined : 5).map((h) => {
                const team = opponent(data, h.opponent_team, h.was_home);
                const open = expanded === h.fixture;
                return (
                  <Fragment key={h.fixture}>
                    <tr onClick={() => setExpanded(open ? undefined : h.fixture)}>
                      <td>{h.round}</td>
                      <td>
                        <button
                          data-match={h.fixture}
                          aria-expanded={open}
                          aria-label={`GW${h.round} ${team.name} statistics`}
                        >
                          {team.crest}
                          {team.short}
                        </button>
                      </td>
                      <td>{result(h)}</td>
                      <td>
                        <PointsPill row={h} />
                      </td>
                      <td><MinutesPill row={h} /></td>
                      <td>{h.goals_scored}</td>
                      <td>{h.assists}</td>
                      <td aria-hidden>{open ? '⌄' : '›'}</td>
                    </tr>
                    {open && (
                      <tr>
                        <td colSpan={8} className="fpl-match-breakdown">
                          {breakdown(h)}
                        </td>
                      </tr>
                    )}
                  </Fragment>
                );
              })}
            </tbody>
          </table>
          <p className="fpl-muted">Scores show the player’s team first.</p>
          {history.length > 5 && (
            <button onClick={() => setAll(!all)}>{all ? 'Show fewer matches' : 'Show earlier matches'}</button>
          )}
        </>
      ) : (
        <p>No match history yet.</p>
      )}
    </section>
  );
}
