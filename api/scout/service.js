"use strict";
const { maintenanceError, markResponse } = require("../fpl_maintenance");
const { createHash } = require("node:crypto");
const mongo = require("../mongo_client"),
  bsd = require("../bsd_client");
const { project, historyRows, version } = require("./projection");
const { settle } = require("./score");
const { readEvaluations, scoutPerformance, summary } = require("./performance");
const { pool } = require("./worker");
const hash = (x) => createHash("sha256").update(JSON.stringify(x)).digest("hex");
const iso = () => new Date(Date.now()).toISOString();
const minute = 60000;
const problem = (status, message) => Object.assign(new Error(message), { status });
const failure = (e) => console.warn("[Scout]", e.message);
const seasonOf = (b) => String(b.events[0].deadline_time).slice(0, 4);
const key = (season, gw) => season + "-" + gw;
function expiryFor(bootstrap, gw) {
  const expiry = {};
  for (const c of bootstrap.chips || [])
    if (c.start_event <= gw && c.stop_event >= gw) expiry[c.name] = c.stop_event;
  return expiry;
}
function createScout({ updating = () => false, source, fetchBootstrap, fetchFixtures, remote, matchTeam, nameScore, legacy }) {
  const workers = pool(),
    publicWork = pool(1),
    cache = new Map();
  let latestInput = {},
    current = null,
    season = null,
    timer,
    busy = false,
    nextForecast = 0,
    nextTick = 0,
    stopped = false,
    wasNear = false;
  const read = (path) => remote("https://fantasy.premierleague.com/api/" + path, "fpl_scout");
  async function collectHistory(db, b, fixtures) {
    const history = {},
      table = db.collection("fantasy_player_history"),
      results = db.collection("fantasy_scout_results");
    const elements = new Map(b.elements.map((e) => [e.id, e]));
    // Only load match rows needed for each club's five most recent fixtures.
    // Sorting by kick-off also handles rescheduled and double gameweeks.
    const finished = fixtures
      .filter((f) => f.finished)
      .sort((a, b) => Date.parse(b.kickoff_time) - Date.parse(a.kickoff_time));
    const recent = new Set(
      b.teams.flatMap((t) =>
        finished
          .filter((f) => f.team_h === t.id || f.team_a === t.id)
          .slice(0, 5)
          .map((f) => f.event),
      ),
    );
    const saved = new Map(
      (await table.find({ season }, { projection: { rows: 0 } }).toArray()).map((d) => [d.gw, d]),
    );
    for (const doc of await table.find({ season, gw: { $in: [...recent] } }).toArray())
      saved.set(doc.gw, doc);
    const archives = db.collection("fantasy_scout_selections");
    const selections = new Set(
      (await archives.find({ season, deadline: { $lte: iso() } }, { projection: { _id: 1 } }).toArray()).map(
        (s) => s._id,
      ),
    );
    const settled = new Set(
      (await results.find({ season }, { projection: { gw: 1 } }).toArray()).map((r) => r.gw),
    );
    let requests = 0;
    for (const event of [...b.events].reverse()) {
      const gw = event.id,
        week = fixtures.filter((f) => f.event === gw),
        id = key(season, gw);
      if (!week.some((f) => f.finished)) continue;
      let doc = saved.get(gw);
      const final = !!event.data_checked && week.every((f) => f.finished);
      const signature = hash([final, week.map((f) => [f.id, f.finished, f.team_h_score, f.team_a_score])]);
      const grade = selections.has(id) && final && !settled.has(gw);
      if (
        requests < 5 &&
        (grade ||
          doc?.signature !== signature ||
          (!final && Date.now() - Date.parse(doc.updated_at) > 30 * minute))
      ) {
        requests++;
        try {
          const live = await read("event/" + gw + "/live/");
          if (!live?.elements?.length) throw Error("Missing GW" + gw + " history");
          doc = {
            _id: id,
            season,
            gw,
            signature,
            rows: historyRows(live, week, elements),
            updated_at: iso(),
          };
          await table.replaceOne({ _id: id }, doc, { upsert: true });
          if (grade) {
            const archive = await archives.findOne({ _id: id });
            const result = settle({ ...archive, picks: archive.standard }, live, event.average_entry_score);
            await results.updateOne(
              { _id: id },
              { $set: { ...result, season, gw, updated_at: iso() } },
              { upsert: true },
            );
          }
        } catch (e) {
          failure(e);
          if (/429/.test(e.message)) requests = 5;
        }
      }
      if (recent.has(gw))
        for (const [id, rows] of Object.entries(doc?.rows || {})) (history[id] ||= []).push(...rows);
    }
    return history;
  }
  async function forecasts(db, near) {
    if (near && !wasNear) nextForecast = 0;
    wasNear = near;
    if (Date.now() >= nextForecast) {
      nextForecast = Date.now() + 10 * minute;
      try {
        const values = await bsd.getPremierLeaguePredictions();
        for (const p of values)
          if (p.event?.id && p.markets && Number(p.event.league_id) === 1)
            await mongo.upsertBsdRecord("bsd_predictions", p.event.id, p, {
              league_id: 1,
              event_id: p.event.id,
            });
        nextForecast = Date.now() + (near ? 30 : 180) * minute;
      } catch (e) {
        failure(e);
      }
    }
    return (
      await db
        .collection("bsd_predictions")
        .find({ league_id: 1, updated_at: { $gte: new Date(Date.now() - 36 * 60 * minute).toISOString() } })
        .toArray()
    ).map((d) => d.payload);
  }
  async function tick() {
    if (busy || stopped) return;
    for (const [id, item] of cache) if (item.until <= Date.now()) cache.delete(id);
    busy = true;
    try {
      const db = await mongo.getDb();
      if (!db) return;
      const now = Date.now();
      if (!current) {
        const saved = await db
          .collection("fantasy_scout_selections")
          .findOne({ deadline: { $gt: iso() } }, { sort: { deadline: 1 } });
        if (saved) {
          current = saved;
          season = saved.season;
        }
      }
      const shared = source();
      if (
        shared.bootstrap?.events?.length &&
        (!latestInput.bootstrap || shared.bootstrapAt > latestInput.bootstrapAt)
      )
        Object.assign(latestInput, { bootstrap: shared.bootstrap, bootstrapAt: shared.bootstrapAt });
      if (shared.fixtures?.length && (!latestInput.fixtures || shared.fixturesAt > latestInput.fixturesAt))
        Object.assign(latestInput, { fixtures: shared.fixtures, fixturesAt: shared.fixturesAt });
      let { bootstrap: b, fixtures, bootstrapAt, fixturesAt } = latestInput;
      if (!b?.events?.length || !fixtures?.length) return;
      season = seasonOf(b);
      const pending = () =>
        b.events
          .filter((e) => Date.parse(e.deadline_time) > Date.now())
          .sort((a, b) => a.id - b.id)
          .slice(0, 5);
      const near = Date.parse(pending()[0]?.deadline_time) - now < 6 * 3600000;
      const due = (stamp, mins) => !stamp || now - Date.parse(stamp) >= mins * minute;
      if (
        now < nextTick &&
        pending()[0]?.id === current?.weeks[0] &&
        !due(bootstrapAt, near ? 5 : 30) &&
        !due(fixturesAt, near ? 10 : 60)
      )
        return;
      nextTick = now + (near ? 2 : 5) * minute;
      if (due(bootstrapAt, near ? 5 : 30))
        try {
          const fresh = await fetchBootstrap();
          if (fresh?.events?.length && fresh.elements?.length && seasonOf(fresh) === season) {
            b = fresh;
            bootstrapAt = iso();
          }
        } catch (e) {
          failure(e);
        }
      if (due(fixturesAt, near ? 10 : 60))
        try {
          const fresh = await fetchFixtures();
          if (Array.isArray(fresh) && fresh.length) {
            fixtures = fresh;
            fixturesAt = iso();
          }
        } catch (e) {
          failure(e);
        }
      latestInput = { bootstrap: b, fixtures, bootstrapAt, fixturesAt };
      const weeks = pending().map((e) => e.id),
        gw = weeks[0],
        deadline = gw ? new Date(pending()[0].deadline_time).toISOString() : null;
      const history = await collectHistory(db, b, fixtures);
      if (!gw) {
        current = null;
        return;
      }
      if (!fixtures.some((f) => f.event === gw)) return;
      const events = (
        await db
          .collection("bsd_events")
          .find(
            {
              league_id: { $in: [1, "1"] },
              event_date: { $gte: new Date(now - 365 * 86400000).toISOString() },
            },
            { projection: { payload: 1 } },
          )
          .toArray()
      ).map((d) => d.payload);
      const statRows = await db
        .collection("bsd_event_stats")
        .find(
          { _id: { $in: events.filter((e) => e.status === "finished").map((e) => String(e.id)) } },
          { projection: { "payload.stats.home.xg": 1, "payload.stats.away.xg": 1 } },
        )
        .toArray();
      const stats = new Map(statRows.map((d) => [String(d._id), d.payload?.stats]));
      for (const e of events) {
        const row = stats.get(String(e.id));
        if (row)
          e.xg = Object.fromEntries(
            ["home", "away"].map((side) => [side, row[side]?.xg?.actual ?? row[side]?.xg]),
          );
      }
      const ids = events.filter((e) => Date.parse(e.event_date) > now).map((e) => String(e.id));
      const lineups = Object.fromEntries(
        (
          await db
            .collection("bsd_lineups")
            .find({ _id: { $in: ids } })
            .toArray()
        ).map((d) => [d._id, d.payload]),
      );
      const predictions = await forecasts(db, near);
      const playedByTeam = Object.fromEntries(
        b.teams.map((t) => [
          t.id,
          fixtures.filter((f) => f.finished && [f.team_h, f.team_a].includes(t.id)).length,
        ]),
      );
      const inputs = {
        bootstrap: b,
        fixtures,
        history,
        weeks,
        events,
        predictions,
        lineups,
        now,
        playedByTeam,
        legacy: legacy(gw, b, fixtures),
      };
      const players = project({ ...inputs, matchTeam, nameScore });
      const warnings = [];
      if (players.some((p) => p.details.some((f) => f.gw === gw && !f.forecast)))
        warnings.push("Some BSD forecasts are missing. Team form and available FPL data fill the gaps.");
      if (!events.some((e) => e.status === "finished"))
        warnings.push(
          "BSD team results are unavailable. Fixture estimates use the available forecasts and league averages.",
        );
      if (!Object.keys(history).length) warnings.push("Recent match history is still loading.");
      if (due(bootstrapAt, near ? 15 : 90) || due(fixturesAt, near ? 30 : 120))
        warnings.push("FPL updates are delayed. Check availability and fixtures.");
      const expiry = expiryFor(b, gw);
      const chipDeadlines = Object.fromEntries(
        Object.entries(expiry).map(([name, end]) => [
          name, b.events.find((e) => e.id === end)?.deadline_time ?? null,
        ]),
      );
      const revision = hash([season, weeks, deadline, players, expiry, chipDeadlines, version]);
      const data = {
        season,
        weeks,
        deadline,
        players,
        expiry,
        chipDeadlines,
        revision,
        version,
        warnings,
        bootstrapAt,
        fixturesAt,
      };
      const picks =
        current?.revision === revision
          ? { standard: current.standard, unlimited: current.unlimited }
          : await publicWork.run({ data });
      const id = key(season, gw);
      // Store the actual pre-deadline inputs separately from the public response.
      // Retain only the input revision referenced by the last published selection.
      const inputID = id + "-" + revision;
      if (current?.revision !== revision) {
        const { gzip } = require("node:zlib");
        const compressed = await require("node:util").promisify(gzip)(JSON.stringify(inputs));
        await db
          .collection("fantasy_scout_projections")
          .updateOne(
            { _id: inputID },
            { $setOnInsert: { season, gw, revision, version, compressed, updated_at: iso() } },
            { upsert: true },
          );
      }
      const updated = iso();
      if (Date.parse(updated) >= Date.parse(deadline) || stopped) return;
      const snapshot = { ...data, ...picks, updated, updated_at: updated };
      // Only the last completed pre-deadline calculation is eligible. An
      // existing expired selection can never be replaced, even after restart.
      await db.collection("fantasy_scout_selections").updateOne(
        {
          _id: id,
          $or: [{ deadline: { $gt: updated }, updated: { $lte: updated } }, { deadline: { $exists: false } }],
        },
        { $set: snapshot },
        { upsert: true },
      );
      await db
        .collection("fantasy_scout_projections")
        .deleteMany({ season, gw, revision: { $ne: revision }, updated_at: { $lt: updated } });
      current = snapshot;
    } catch (e) {
      failure(e);
    } finally {
      busy = false;
    }
  }
  function register(app, prefix) {
    const base = prefix + "/fantasy/scout";
    const route = (fn) => async (req, res) => {
      res.set("Cache-Control", "private, no-store");
      try {
        const value = await fn(req, res);
        if (!res.destroyed) res.json(value);
      } catch (e) {
        if (e.code === "FPL_GAME_UPDATING" && !res.destroyed) {
          markResponse(res);
          return res.status(503).json({ error: e.message, code: "fantasy_game_updating" });
        }
        if (!e.status) failure(e);
        if (!res.destroyed)
          res
            .status(e.status || 503)
            .json({ error: e.status ? e.message : "Scout is temporarily unavailable. Please retry." });
      }
    };
    const latest = () => {
      if (current && Date.parse(current.deadline) <= Date.now() && updating()) throw maintenanceError();
      if (!current || Date.parse(current.deadline) <= Date.now())
        throw problem(503, "Waiting for the next gameweek’s Scout picks.");
      return current;
    };
    app.get(
      base,
      route(() => {
        const data = latest();
        return { ...data, stale: Date.now() - Date.parse(data.updated) > 15 * minute };
      }),
    );
    // Clients with a complete snapshot can refresh freshness and warnings
    // without downloading every player again until the revision changes.
    app.get(
      base + "/status",
      route(() => {
        const { revision, updated, warnings } = latest();
        return { revision, updated, warnings, stale: Date.now() - Date.parse(updated) > 15 * minute };
      }),
    );
    app.get(
      base + "/player/:id",
      route((req) => {
        const p = latest().players.find((p) => p.id === Number(req.params.id));
        if (!p) throw problem(404, "Player unavailable.");
        return p;
      }),
    );
    async function calculate(data, options, res) {
      if (!options || options.revision !== data.revision)
        throw problem(409, "Scout has updated. Refresh your picks.");
      const id = hash(options),
        cached = cache.get(id);
      if (cached && cached.until > Date.now()) return cached.value;
      const controller = new AbortController();
      res.once("close", () => controller.abort());
      const value = await workers.run({ data, options }, controller.signal);
      if (latest().revision !== data.revision) throw problem(409, "Scout has updated. Refresh your picks.");
      if (cache.size >= 64) cache.delete(cache.keys().next().value);
      cache.set(id, { value, until: Date.now() + 5 * minute });
      return value;
    }
    app.post(base + "/plan", route((req, res) => calculate(latest(), req.body, res)));
    app.get(
      base + "/history",
      route(async (req) => {
        const db = await mongo.getDb(),
          year = String(req.query.season || season || "");
        const rows = await db
          .collection("fantasy_scout_selections")
          .find({ season: year, deadline: { $lte: iso() } }, { projection: { players: 0 } })
          .sort({ deadline: -1 })
          .toArray();
        const results = new Map(
          (await db.collection("fantasy_scout_results").find({ season: year }).toArray()).map((r) => [
            r.gw,
            r,
          ]),
        );
        return scoutPerformance(rows, results, await readEvaluations());
      }),
    );
    // Only the deadline-locked standard team belongs on the live pitch.
    app.get(
      base + "/pitch/:gw",
      route(async (req) => {
        const gw = Number(req.params.gw);
        const db = await mongo.getDb();
        const row = await db.collection("fantasy_scout_selections").findOne(
          { _id: key(season, gw), deadline: { $lte: iso() } },
          { projection: { standard: 1, deadline: 1, updated: 1 } },
        );
        if (!row?.standard || !(Date.parse(row.updated) < Date.parse(row.deadline))) return null;
        const { ids, captain, vice, cost } = row.standard;
        return { gw, deadline: row.deadline, ids, captain, vice, cost };
      }),
    );
    app.get(
      base + "/history/:gw",
      route(async (req) => {
        const db = await mongo.getDb(),
          id = key(String(req.query.season || season), Number(req.params.gw));
        const s = await db
          .collection("fantasy_scout_selections")
          .findOne({ _id: id, deadline: { $lte: iso() } });
        if (!s) throw problem(404, "No pre-deadline selection was recorded.");
        return { ...s, result: await db.collection("fantasy_scout_results").findOne({ _id: id }) };
      }),
    );
    // Only published gameweek picks are available here. Private team input
    // travels in POST bodies and never enters these routes or public storage.
    function latestPublishedWeek(id) {
      if (!/^[1-9]\d{0,8}$/.test(id)) throw problem(400, "Invalid manager.");
      const bootstrap = latestInput.bootstrap || source().bootstrap;
      return bootstrap?.events.filter(e => Date.parse(e.deadline_time) <= Date.now()).at(-1)?.id;
    }
    async function publishedTeam(id, gw) {
      if (!gw) return;
      let picks;
      try {
        picks = await read("entry/" + id + "/event/" + gw + "/picks/");
      } catch (error) {
        if (error.code === "FPL_GAME_UPDATING") throw error;
        return;
      }
      const order = new Map(picks.picks.map((p) => [p.element, p.position]));
      for (const sub of picks.automatic_subs || []) {
        const pos = order.get(sub.element_in);
        order.set(sub.element_in, order.get(sub.element_out));
        order.set(sub.element_out, pos);
      }
      const ids = [...order.keys()].sort((a, b) => order.get(a) - order.get(b));
      return {
        ids,
        captain: picks.picks.find((p) => p.is_captain)?.element,
        vice: picks.picks.find((p) => p.is_vice_captain)?.element,
        bank: picks.entry_history?.bank ?? null,
        free: null,
        sell: {},
        chips: [],
        previousFreeHit: picks.active_chip === "freehit",
      };
    }
    app.get(base + "/manager/:id", route(async req => {
      const { id } = req.params;
      const gw = latestPublishedWeek(id);
      const history = await read("entry/" + id + "/history/");
      const scores = Object.fromEntries(
        (history.current || []).map(r => [r.event, r.points - (r.event_transfers_cost || 0)]),
      );
      const team = await publishedTeam(id, gw);
      return team ? { scores, gw, team } : { scores };
    }));
    app.get(base + "/rival/:id/:free", route(async (req, res) => {
      const data = latest();
      const { id, free } = req.params;
      if (!/^[0-5]$/.test(free)) throw problem(400, "Choose between zero and five free transfers.");
      let gw = latestPublishedWeek(id);
      let team = await publishedTeam(id, gw);
      if (team?.previousFreeHit) {
        gw -= 1;
        team = await publishedTeam(id, gw);
      }
      if (!team || team.bank == null) throw problem(422, "This team has no published squad and bank balance yet.");
      const players = new Map(data.players.map(p => [p.id, p]));
      if (team.ids.some(id => !players.has(id))) throw problem(422, "Some published players are missing from this forecast.");
      const sell = Object.fromEntries(team.ids.map(id => [id, players.get(id).price]));
      const advice = await calculate(data, {
        revision: data.revision, advice: true, horizon: 3, maxHit: 0,
        team: { ...team, free: Number(free), sell },
      }, res);
      const row = advice.rows.find(row => row.id === advice.suggested);
      if (!row) throw problem(422, advice.notes.join(" ") || "No recommendation is available for this squad.");
      const name = id => players.get(id).name;
      const end = data.weeks[advice.span - 1];
      return {
        week: data.weeks[0], action: row.id === "0" ? "Keep the squad" : row.label,
        moves: row.pick.moves.map(m => name(m.out) + " → " + name(m.in)),
        captaincy: "Captain " + name(row.pick.captain) + " · Vice " + name(row.pick.vice),
        projection: row.pick.points.toFixed(1) + " projected points in GW" + data.weeks[0]
          + " · " + (row.gain >= 0 ? "+" : "") + row.gain.toFixed(1) + " vs rolling over GW" + data.weeks[0] + "–" + end,
        assumptions: "Based on published GW" + gw + " picks and £" + (team.bank / 10).toFixed(1)
          + "m in the bank. Assumes " + free + " free transfer" + (free === "1" ? "" : "s")
          + ", current market selling prices, no chips and no hits.",
      };
    }));
  }
  return {
    register,
    start() {
      void tick();
      timer = setInterval(() => void tick(), minute);
      timer.unref();
    },
    stop() {
      stopped = true;
      clearInterval(timer);
      workers.close();
      publicWork.close();
    },
    tick,
  };
}
module.exports = { createScout, expiryFor, summary };
