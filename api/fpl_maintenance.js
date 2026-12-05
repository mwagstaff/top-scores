"use strict";

// Only inspect the upstream message, never arbitrary fields such as team names.
function updating(body) {
  if (!/game\s+is\s+(?:being\s+updated|updating)/i.test(body.slice(0, 65536).replace(/<[^>]*>/g, " "))) return false;
  let value;
  try { value = JSON.parse(body); }
  catch { value = body.slice(0, 65536).replace(/<[^>]*>/g, " "); }
  const messages = typeof value === "string" ? [value] : [value?.detail, value?.message, value?.error];
  return messages.some(message => typeof message === "string" &&
    /\bthe game is (?:being updated|updating)\b/i.test(message.replace(/\s+/g, " ")));
}

function maintenanceError() {
  return Object.assign(new Error("The game is being updated."), {
    status: 503, code: "FPL_GAME_UPDATING", upstreamMessage: "The game is being updated.",
  });
}

function markResponse(res) {
  res.set("X-FPL-Maintenance", "confirmed");
  res.set("Retry-After", "90");
  res.set("Cache-Control", "no-store");
}

// One bounded public read per process checks recovery even if all visitors leave.
// Any other outcome ends suppression, including an unrelated upstream failure.
function createMaintenance(onResume = () => {}) {
  let active = false;
  globalThis[Symbol.for("top-scores.fplUpdating")] = () => active;
  function schedule(read) {
    setTimeout(async () => {
      try { await read(); }
      catch (error) {
        if (error.code === "FPL_GAME_UPDATING") return schedule(read);
      }
      active = false;
      onResume();
    }, 90000).unref();
  }
  async function run(read) {
    if (active) throw maintenanceError();
    try { return await read(); }
    catch (error) {
      if (!active && error.code === "FPL_GAME_UPDATING") {
        active = true;
        schedule(read);
      }
      throw error;
    }
  }
  return { run, active: () => active };
}

module.exports = { updating, maintenanceError, markResponse, createMaintenance };
