const test = require("node:test");
const assert = require("node:assert/strict");
const { createMaintenance, maintenanceError, updating } = require("./fpl_maintenance");

test("only explicit upstream messages confirm maintenance", () => {
  for (const body of ['{"detail":"The game is being updated."}', '"The game is updating"', '<h1>The game is updating</h1>'])
    assert.equal(updating(body), true);
  for (const body of ['{"name":"The game is updating"}', 'Service unavailable', '{"error":"Try later"}'])
    assert.equal(updating(body), false);
});

for (const outcome of ["recovered", "timeout"]) {
  test("one 90 second recovery check continues until " + outcome, async t => {
    let probe, calls = 0;
    t.mock.method(global, "setTimeout", (fn, delay) => {
      assert.equal(delay, 90000);
      assert.equal(probe, undefined);
      probe = fn;
      return { unref() {} };
    });
    const gate = createMaintenance();
    const read = async () => {
      if (++calls <= 2) throw maintenanceError();
      if (outcome === "timeout") throw new Error("timeout");
      return "ok";
    };
    for (let i = 0; i < 8; i++)
      await assert.rejects(gate.run(read), { code: "FPL_GAME_UPDATING" });
    assert.equal(calls, 1);
    for (let i = 0; i < 2; i++) {
      assert.equal(gate.active(), true);
      const tick = probe;
      probe = undefined;
      await tick();
    }
    assert.equal(gate.active(), false);
    assert.equal(probe, undefined);
    if (outcome === "timeout") await assert.rejects(gate.run(read), /timeout/);
    else assert.equal(await gate.run(read), "ok");
  });
}

test("Scout marks confirmed manager failures but leaves missing picks and other faults actionable", async () => {
  const { createScout } = require("./scout/service");
  const routes = new Map();
  let failure = maintenanceError();
  const scout = createScout({
    source: () => ({}),
    remote: async () => { throw failure; },
    updating: () => true,
  });
  scout.register({ get: (path, handler) => routes.set(path, handler), post() {} }, "");
  async function request(path) {
    const res = {
      headers: {},
      set(key, value) { this.headers[key] = value; return this; },
      status(value) { this.statusCode = value; return this; },
      json(value) { this.body = value; },
    };
    await routes.get("/fantasy/scout" + path)({ params: { id: "1" } }, res);
    assert.equal(res.statusCode, 503);
    return res;
  }
  try {
    const update = await request("/manager/:id");
    assert.equal(update.headers["X-FPL-Maintenance"], "confirmed");
    assert.equal(update.body.code, "fantasy_game_updating");
    failure = Object.assign(new Error("Unavailable"), { status: 503 });
    assert.equal((await request("/manager/:id")).headers["X-FPL-Maintenance"], undefined);
    assert.equal((await request("")).headers["X-FPL-Maintenance"], undefined);
  } finally { scout.stop(); }
});
