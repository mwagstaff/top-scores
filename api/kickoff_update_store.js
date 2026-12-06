"use strict";

const { waiting, idOf, chooseReport, newsReports, bsdReports } = require("./kickoff_updates");
const { zonedDateTimeToUtcMs } = require("./match_time");
const HOUR = 3600000;
const AUTO = "bsd_kickoff_updates", MANUAL = "bsd_kickoff_overrides";

// The list and detail feeds can adopt the announced time at different polls.
function applies(record, kickoff) {
  const time = Date.parse(kickoff);
  return !!record && (time === Date.parse(record.kickoff) ||
    time === Date.parse(record.update?.revised_kickoff_at));
}

function createStore({ read, save, news = newsReports, reports = bsdReports, now = Date.now }) {
  const automatic = new Map(), overrides = new Map(), checked = new Map();
  let changedAt = null, running = false;
  function change(map, id, value) {
    const previous = map.get(id);
    const changed = previous?.kickoff !== value?.kickoff || previous?.postponed !== value?.postponed ||
      JSON.stringify(previous?.update) !== JSON.stringify(value?.update);
    if (value) map.set(id, value);
    else map.delete(id);
    if (changed) changedAt = new Date(now()).toISOString();
  }
  function get(m) {
    const id = idOf(m);
    const manual = overrides.get(id), auto = automatic.get(id);
    if (!manual && !auto) return null;
    // Cached batch states can carry only the original local date and time.
    // Resolve these before client time-zone conversion, still checking for reschedules.
    if (!m.kickoff_at) {
      const kickoff = zonedDateTimeToUtcMs(m.date, m.time);
      if (!Number.isFinite(kickoff)) return null;
      m = { ...m, kickoff_at: new Date(kickoff).toISOString() };
    }
    const record = applies(manual, m.kickoff_at) ? manual : auto;
    if (!applies(record, m.kickoff_at) || !waiting(m, now())) return null;
    if (record === auto && (now() > record.expires || record.postponed !== /postponed/i.test(m.score_status || ""))) return null;
    return record.update;
  }
  async function override(m, update) {
    const id = idOf(m);
    const record = update && { kickoff: m.kickoff_at, update };
    if (!await save(MANUAL, id, record)) throw Error("Storage unavailable");
    change(overrides, id, record);
    checked.delete(id);
  }
  async function refresh(matches) {
    if (running) return;
    running = true;
    try {
      const time = now();
      const active = matches.filter(m => {
        if (!/^\d+$/.test(idOf(m))) return false;
        const age = time - Date.parse(m.kickoff_at);
        return age >= -24 * HOUR && age <= 6 * HOUR && waiting(m, time);
      });
      // Read overrides independently so other API workers see edits, including future postponements.
      const manual = await read(MANUAL, { payload: { $ne: null } });
      const ids = new Set(manual.map(row => row._id));
      for (const id of overrides.keys()) if (!ids.has(id)) change(overrides, id, null);
      for (const row of manual) change(overrides, row._id, row.payload);
      const activeIds = new Set(active.map(idOf));
      for (const id of automatic.keys()) {
        if (!activeIds.has(id) || automatic.get(id).expires <= time) change(automatic, id, null);
      }
      for (const id of checked.keys()) if (!activeIds.has(id)) checked.delete(id);
      const due = active.filter(m => {
        const last = checked.get(idOf(m));
        return !last || last.kickoff !== m.kickoff_at || last.status !== m.score_status || time - last.time >= 120000;
      });
      if (!due.length) return;
      for (const row of await read(AUTO, { _id: { $in: due.map(idOf) } })) {
        if (row.payload?.expires > time) change(automatic, row._id, row.payload);
      }
      const articles = await news(due);
      for (const m of due) {
        const id = idOf(m);
        checked.set(id, { time, kickoff: m.kickoff_at, status: m.score_status });
        const previous = automatic.get(id);
        const kickoff = applies(previous, m.kickoff_at) ? previous.kickoff : m.kickoff_at;
        const update = chooseReport({ ...m, kickoff_at: kickoff }, [...articles, ...await reports(m)], now());
        if (!update) continue;
        const record = { kickoff, postponed: /postponed/i.test(m.score_status || ""), update, expires: now() + 15 * 60000 };
        if (!await save(AUTO, id, record)) throw Error("Storage unavailable");
        change(automatic, id, record);
      }
    } finally { running = false; }
  }
  return {
    refresh, override, get,
    manual(m) {
      const record = overrides.get(idOf(m));
      return applies(record, m.kickoff_at) ? record.update : null;
    },
    present(m) {
      const update = get(m);
      // Explicit null withdraws a report. Older/partial responses can omit the field.
      return update || waiting(m, now()) ? { ...m, kickoff_update: update } : m;
    },
    get changedAt() { return changedAt; },
  };
}

module.exports = { createStore };
