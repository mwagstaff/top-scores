"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { EventEmitter } = require("node:events");
const { createScout } = require("./service");
const { solve } = require("./planner");
const { sample } = require("./fixture.cjs");
const mongo = require("../mongo_client");

test("rival advice calculates affordable moves from the requested public squad", async t => {
  const data = sample();
  data.deadline = new Date(Date.now() + 86400000).toISOString();
  const [pick] = await solve(data.players.slice(0, 15));
  const published = {
    picks: pick.ids.map((element, i) => ({
      element, position: i + 1, is_captain: element === pick.captain, is_vice_captain: element === pick.vice,
    })),
    entry_history: { bank: 5 },
  };
  t.mock.method(mongo, "getDb", async () => ({ collection: () => ({ findOne: async () => data }) }));
  const scout = createScout({
    source: () => ({ bootstrap: { events: [{ id: 14, deadline_time: "2020-01-01" }] } }),
    remote: async url => {
      assert.match(url, /entry\/123\//);
      return url.endsWith("/13/picks/") ? { ...published, active_chip: null } : published;
    },
  });
  t.after(() => scout.stop());
  const routes = {};
  scout.register({ get: (path, fn) => { routes[path] = fn; }, post() {} }, "");
  await scout.tick();
  async function advice(free) {
    const res = Object.assign(new EventEmitter(), {
      set() {}, status(code) { this.code = code; return this; }, json(value) { this.value = value; },
    });
    await routes["/fantasy/scout/rival/:id/:free"]({ params: { id: "123", free } }, res);
    return res;
  }
  const result = await advice("1");
  assert.equal(result.code, undefined, result.value.error);
  assert.equal(result.value.week, 15);
  assert.match(result.value.assumptions, /published GW14 picks and £0.5m.*1 free transfer/);
  assert.match(result.value.projection, /vs rolling over GW15–17/);
  assert.match(result.value.captaincy, /Captain Player/);
  assert.ok(result.value.moves.length <= 1);
  assert.equal((await advice("6")).code, 400);
  published.active_chip = "freehit";
  assert.match((await advice("1")).value.assumptions, /published GW13/);
});
