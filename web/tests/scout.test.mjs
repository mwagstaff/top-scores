import test from "node:test";
import assert from "node:assert/strict";
import { createSyncStore } from "../fpl-sync.mjs";
import { replacePlayer } from "../src/client/scout.ts";
import { createPageRenderer } from "../page-document.mjs";

test("Scout shares only with the selected browser, strips extra fields and expires independently of preferences", () => {
  let now = 5000;
  const s = createSyncStore(":memory:", () => now);
  const prefs = { manager: 7, rivals: [], leagues: [] };
  const phone = s.create(prefs, "ios");
  const pair = () =>
    s.redeem(
      { secret: s.issue(phone.token).secret, preferences: prefs, revision: 1, mode: "replace" },
      "",
      "web",
    );
  try {
    const a = pair(),
      b = pair();
    const team = {
      ids: Array.from({ length: 15 }, (_, i) => i + 1),
      captain: 1,
      vice: 2,
      free: 2,
      bank: 3,
      sell: { 1: 45 },
      chips: ["3xc"],
      extra: "not shared",
    };
    const publish = () => s.publishScout(phone.token, { manager: 7, gw: 14, team });
    const permission = (allow) => s.scoutPermission(phone.token, { browser: a.deviceID, allow });
    publish();
    assert.equal(s.scout(a.token).team, undefined);
    assert.throws(() => s.scoutPermission(b.token, { browser: b.deviceID, allow: true }), { status: 403 });
    permission(true);
    publish();
    assert.equal(s.scout(a.token).team.sell[1], 45);
    assert.equal(s.scout(a.token).team.extra, undefined);
    assert.equal(s.scout(b.token).team, undefined);
    now += 6 * 3600000 + 1;
    assert.equal(s.scout(a.token).team, undefined);
    publish();
    permission(false);
    assert.equal(s.scout(a.token).team, undefined);
    permission(true);
    publish();
    s.update(phone.token, {
      base: { preferences: prefs, revision: 1 },
      preferences: { ...prefs, manager: 8 },
    });
    assert.equal(s.scout(a.token).team, undefined);
    assert.throws(publish, { status: 403 });
  } finally {
    s.close();
  }
});
test("manual swaps preserve the squad, replacements clear obsolete selling prices", () => {
  const t = { ids: [1, 2, 3], captain: 1, vice: 2, sell: { 1: 50 }, chips: [] };
  assert.deepEqual(replacePlayer(t, 0, 3).ids, [3, 2, 1]);
  const edited = replacePlayer(t, 0, 4);
  assert.equal(edited.captain, 4);
  assert.deepEqual(edited.sell, {});
  assert.equal(t.sell[1], 50);
});
test("Scout SSR seeds only the public pitch and omits expired selections", async (t) => {
  const data = { deadline: "2099-08-10T11:00:00Z", weeks: [15], standard: { ids: [1] }, players: [{ id: 1, details: [] }, { id: 2, details: [{ gw: 15, forecast: true }] }] };
  t.mock.method(globalThis, "fetch", async () => Response.json(data));
  let seed;
  const render = () =>
    createPageRenderer("https://example.test/api/v1", (_, s) => {
      seed = s;
      return "<main>Scout</main>";
    })('<title></title><div id="root"></div>', "/fpl/scout", "https://example.test");
  assert.equal((await render()).status, 200);
  assert.deepEqual(seed.scout.players, [data.players[0]]);
  assert.equal(seed.scout.hasForecast, true);
  data.players[1].details[0].gw = 16;
  await render();
  assert.equal(seed.scout.hasForecast, false);
  data.deadline = "2001-01-01T00:00:00Z";
  await render();
  assert.equal(seed.scout, undefined);
});
