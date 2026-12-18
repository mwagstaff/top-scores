import { projectedFixtures } from "./fixture-projections.mjs";
import maintenance from './server-shared/fpl_maintenance.cjs';
import { preferUpcoming } from './pitch-week.mjs';
import scoring from './server-shared/fantasy_public_score.cjs';

function addFixturePoints(score, live) {
  const livePlayers = new Map(live.elements.map(player => [player.id, player]));
  for (const player of score.players) {
    const explain = livePlayers.get(player.id)?.explain || [];
    player.redCardFixtures = explain.filter(({ stats }) => stats.some(stat => stat.identifier === 'red_cards' && stat.value > 0)).map(row => row.fixture);
    player.fixturePoints = Object.fromEntries(explain.map(({ fixture, stats }) =>
      [fixture, stats.reduce((sum, stat) => sum + stat.points, 0)]));
  }
}

export function createFantasyService(fetcher = fetch, apiBaseUrl) {
  const selections = new Map();
  const cache = new Map(), pending = new Map();
  const updates = maintenance.createMaintenance(() => cache.clear());
  // Bounded public cache. Never forward browser cookies or accept arbitrary URLs.
  async function get(path, ttl = 30_000) {
    const cached = cache.get(path);
    if (!updates.active() && cached && Date.now() - cached.time < ttl) return cached.value;
    if (pending.has(path)) return pending.get(path);
    const work = updates.run(async () => {
      let response, body;
      for (let attempt = 0; attempt < 3; attempt++) {
        response = await fetcher(`https://fantasy.premierleague.com/api/${path}`, { signal: AbortSignal.timeout(10_000), headers: { Accept: 'application/json' } });
        body = await response.text();
        if (maintenance.updating(body)) throw maintenance.maintenanceError();
        if (response.status !== 429 && response.status < 500) break;
        if (attempt < 2) {
          await new Promise(resolve => setTimeout(resolve, 500 * 2 ** attempt));
        }
      }
      if (!response.ok) {
        const error = new Error(response.status === 404 ? 'No published FPL data was found for this selection.' : 'FPL is temporarily unavailable. Please retry shortly.');
        error.status = response.status === 404 ? 404 : 503;
        throw error;
      }
      let value;
      try { value = JSON.parse(body); } catch { throw new Error('FPL is temporarily unavailable. Please retry shortly.'); }
      if (!value || typeof value !== 'object') throw new Error('FPL is temporarily unavailable. Please retry shortly.');
      cache.delete(path); cache.set(path, { value, time: Date.now() });
      while (cache.size > 160) cache.delete(cache.keys().next().value);
      return value;
    }).catch(error => {
      if (error.code === "FPL_GAME_UPDATING") throw Object.assign(new Error("The game is updating"), { status: 503, code: "fantasy_game_updating" });
      throw error;
    }).finally(() => pending.delete(path));
    pending.set(path, work);
    return work;
  }
  return {
    get,
    async upcoming({ manager, gw, updated, team }) {
      const bootstrap = await get('bootstrap-static/', 300_000);
      const next = bootstrap.events.find(e => Date.parse(e.deadline_time) > Date.now());
      if (next?.id !== gw || new Set(team.ids).size !== 15 ||
          ![team.captain, team.vice].every(id => team.ids.slice(0, 11).includes(id)) || team.captain === team.vice) return null;
      const fixtures = await get(`fixtures/?event=${gw}`, 60_000);
      const players = team.ids.map((id, index) => {
        const player = bootstrap.elements.find(p => p.id === id);
        if (!player) return null;
        return { ...scoring.publicPlayer(player), pickPosition: index + 1, isCaptain: id === team.captain,
          isViceCaptain: id === team.vice, fixtures: fixtures.filter(f => [f.team_h, f.team_a].includes(player.team)),
          stats: {}, rawPoints: 0, multiplier: 0, started: false, inPlay: false };
      });
      if (players.includes(null)) return null;
      return { manager, gw, updated, deadline: next.deadline_time, players, chip: team.active,
        value: players.reduce((sum,p) => sum + p.now_cost, 0) };
    },
    async scout(gw) {
      const bootstrap = await get('bootstrap-static/', 300_000);
      const event = bootstrap.events.find(e => e.id === gw);
      if (!event || !(Date.parse(event.deadline_time) <= Date.now())) return null;
      const key = event.deadline_time;
      let team = selections.get(key);
      if (!team) {
        const response = await fetcher(`${apiBaseUrl}/fantasy/scout/pitch/${gw}`, { signal: AbortSignal.timeout(5000) });
        if (!response.ok) throw new Error('Scout unavailable');
        team = await response.json();
        if (!team || team.gw !== gw || Date.parse(team.deadline) !== Date.parse(key)) return null;
        selections.set(key, team);
      }
      const [live, fixtures] = await Promise.all([get(`event/${gw}/live/`), get(`fixtures/?event=${gw}`)]);
      const picks = { picks: team.ids.map((element, i) => ({
        element, position: i + 1, is_captain: element === team.captain, is_vice_captain: element === team.vice,
      })) };
      // A virtual entry never receives official multipliers, even after settlement.
      const score = scoring.scorePublicSquad({ bootstrap, picks, live, fixtures, event, calculateWithoutEntry: true });
      addFixturePoints(score, live);
      return { ...score, gw, value: team.cost };
    },
    async squad(entry, requestedEvent) {
      const [bootstrap, profile] = await Promise.all([get('bootstrap-static/', 300_000), get(`entry/${entry}/`, 60_000)]);
      const published = bootstrap.events.filter(e => Date.parse(e.deadline_time) <= Date.now());
      const event = requestedEvent ? published.find(e => e.id === requestedEvent) : published.at(-1);
      if (!event) { const error = new Error('Picks are not published for this gameweek yet.'); error.status = 404; throw error; }
      const [picks, live, fixtures, previousTotal] = await Promise.all([
        get(`entry/${entry}/event/${event.id}/picks/`), get(`event/${event.id}/live/`), get(`fixtures/?event=${event.id}`),
        event.id > (profile.started_event || 1) ? get(`entry/${entry}/event/${event.id - 1}/picks/`, 300_000)
          .then(previous => previous.entry_history.total_points).catch(() => null) : 0,
      ]).catch(error => {
        if (!requestedEvent && error.status === 404 && published.length > 1) return [];
        throw error;
      });
      if (!picks) {
        const previous = await this.squad(entry, published.at(-2).id);
        return { ...previous, awaitingPublication: true, events: previous.events.slice(0,-1) };
      }
      // A failed component never publishes a partial score/status snapshot.
      const compactEvent = ({ id, name, deadline_time, data_checked, average_entry_score, highest_score }) => ({ id, name, deadline_time, data_checked, average_entry_score, highest_score });
      const { id, name, player_first_name, player_last_name, summary_overall_points, summary_overall_rank, club_badge_src } = profile;
      const score = scoring.scorePublicSquad({ bootstrap, picks, live, fixtures, event });
      addFixturePoints(score, live);
      return { previousTotal, profile: { id, name, player_first_name, player_last_name, summary_overall_points, summary_overall_rank, club_badge_src,
          leagues: { classic: (profile.leagues?.classic || []).map(({ id, name, entry_rank, entry_last_rank, league_type }) => ({ id, name, entry_rank, entry_last_rank, league_type })) } },
        started: fixtures.some(f => f.started || f.finished || f.finished_provisional),
        fixturesComplete: fixtures.length > 0 && fixtures.every(f => f.finished || f.finished_provisional),
        preferUpcoming: preferUpcoming(fixtures),
        nextDeadline: bootstrap.events.find(e => Date.parse(e.deadline_time) > Date.now())?.deadline_time || null,
        event: compactEvent(event), events: published.map(compactEvent), teams: bootstrap.teams.map(({ id, name, short_name }) => ({ id, name, short_name })), totalPlayers: bootstrap.total_players,
        ...score,
        nextExpectedPoints: event.id === published.at(-1)?.id ? picks.picks.filter(p => p.position <= 11).reduce((sum, pick) => {
          const player = bootstrap.elements.find(p => p.id === pick.element);
          return sum + Number(player?.ep_next || 0) * (pick.is_captain ? 2 : 1);
        }, 0) : null,
        history: picks.entry_history, updatedAt: new Date().toISOString() };
    },
    async leagueChips(id, page, event) {
      const { standings } = await get(`leagues-classic/${id}/standings/?page_standings=${page}`, 60_000);
      const chips = {};
      // Fetch only published picks for the visible page, in bounded batches.
      for (let start = 0; start < standings.results.length; start += 6) {
        await Promise.all(standings.results.slice(start, start + 6).map(async ({ entry }) => {
          const picks = await get(`entry/${entry}/event/${event}/picks/`, 300_000).catch(() => null);
          if (picks?.active_chip) chips[entry] = picks.active_chip;
        }));
      }
      return chips;
    },
    async player(id) {
      const [bootstrap, summary] = await Promise.all([get('bootstrap-static/', 300_000), get(`element-summary/${id}/`, 60_000)]);
      const player = bootstrap.elements.find(p => p.id === id);
      if (!player) { const error = new Error('Player not found.'); error.status = 404; throw error; }
      const alternatives = bootstrap.elements.filter(p => p.element_type === player.element_type && p.id !== id).map(scoring.publicPlayer);
      return { player: scoring.publicPlayer(player), ...summary, fixtures: projectedFixtures(bootstrap, player, summary), teams: bootstrap.teams.map(({ id, name, short_name }) => ({ id, name, short_name })), alternatives };
    },
  };
}

export function registerFantasy(app, apiBaseUrl) {
  const service = createFantasyService(fetch, apiBaseUrl);
  const positive = value => /^\d{1,9}$/.test(String(value || '')) && Number(value) > 0;
  const route = (pattern, work) => app.get(pattern, async (req, res) => {
    if (Object.values(req.params).some(value => !positive(value)) ||
        ['event', 'page'].some(key => req.query[key] !== undefined && !positive(req.query[key]))) {
      res.status(400).json({ error: 'Enter a valid FPL ID or gameweek.' }); return;
    }
    try { res.set('Cache-Control', 'no-store').json(await work(req)); }
    catch (error) {
      if (error.code === "fantasy_game_updating") maintenance.markResponse(res);
      res.status(error.status || 503).json({
      error: error.message || 'FPL is temporarily unavailable.',
      code: error.code === 'fantasy_game_updating' ? error.code : undefined,
    }); }
  });
  route('/api/fpl/scout/:gw', req => service.scout(Number(req.params.gw)));
  route('/api/fpl/entry/:id', req => service.squad(Number(req.params.id), Number(req.query.event) || undefined));
  route('/api/fpl/profile/:id', req => service.get(`entry/${req.params.id}/`, 60_000));
  route('/api/fpl/league/:id', req => service.get(`leagues-classic/${req.params.id}/standings/?page_standings=${Number(req.query.page) || 1}`, 60_000));
  route('/api/fpl/league/:id/chips/:event', req => service.leagueChips(req.params.id, Number(req.query.page) || 1, req.params.event));
  route('/api/fpl/player/:id', req => service.player(Number(req.params.id)));
  return service;
}
