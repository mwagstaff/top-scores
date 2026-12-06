"use strict";
const test = require("node:test"),
  assert = require("node:assert/strict");
const fs = require("node:fs"),
  os = require("node:os"),
  path = require("node:path");
const { ff, official, discover, update } = require("./experts");
const { refresh } = require("./shadow");
const { sample } = require("../fixture.cjs");
const { select } = require("./run");
const players = [1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4].map((pos, i) => ({
  id: i + 1,
  pos,
  team: i,
  code: 100 + i,
  club: "ARS",
  name: "P" + i,
  full: "First Player" + i,
}));
players[0].full = "Đorđe Petrović";
players[1].full = "António João Silva";
const s = { weeks: [14], deadline: "2026-12-05T11:00:00Z", players };
const url = "https://www.premierleague.com/en/news/123/scout-selection-best-fantasy-team-for-gameweek-14";
const html =
  '<article><h1>Scout Selection: Best Fantasy team for Gameweek 14</h1><time datetime="04 Dec 2026"></time><div class="article__content"><h5>Watch the stream</h5>' +
  players.map((p) => "<h5>" + p.full + " (Arsenal) £5.0m</h5>").join("") +
  "</div></article>";
const widget =
  '<div class="scout-picks-fpl"><a href="/2026/12/04/fpl-gameweek-14-scout-picks"><h4 class="scoutpicks-title">FPL GW14 Scout Picks</h4></a><div class="scout-picks-pitch">' +
  [1, 2, 3, 4, 5]
    .map(
      (pos) =>
        '<ul class="row-' +
        pos +
        '">' +
        players
          .filter((p) => p.pos === pos || pos === 5)
          .map((p) => '<li><img src="/photos/players/110x140/' + p.code + '.png?v=2026"></li>')
          .join("") +
        "</ul>",
    )
    .join("") +
  "</div></div>";
test("FFScout uses photo codes, excludes the bench and duplicate layouts, rejects broken or stale teams", () => {
  assert.deepEqual(
    ff(widget + widget, s).ids,
    players.map((p) => p.id),
  );
  assert.equal(ff(widget, { ...s, weeks: [1] }), null);
  assert.throws(() => ff(widget.replace("101.png", "102.png"), s));
  assert.throws(() => ff(widget.replace("2026/12", "2025/12"), s));
});
test("PL discovers the exact round across sitemap pages and resolves editorial spellings within club", async () => {
  const article = html
    .replace("Đorđe Petrović", "Djordje Petrovic")
    .replace("António João Silva", "Antonio Silva");
  const found = await discover("PL", s, async (u) =>
    u === url
      ? article
      : "<urlset><url><loc>" + url + (u.endsWith("1.xml") ? "0" : "") + "</loc></url></urlset>",
  );
  assert.deepEqual(
    found.ids,
    players.map((p) => p.id),
  );
  assert.throws(() => official(article, url, { ...s, players: [...players, { ...players[1], id: 99 }] }));
  assert.throws(() => official(article.replace("Arsenal", "Chelsea"), url, s));
  assert.throws(() => official(article.replace("Gameweek 14", "Gameweek 13"), url, s));
});
test("keep revised pre-deadline evidence through outages and lock it against late edits", () => {
  const a = update(null, { url, ids: [1] }, "2026-12-04T18:00Z", s.deadline);
  const b = update(a, { url, ids: [2] }, "2026-12-05T10:55Z", s.deadline);
  const c = update(b, null, "2026-12-05T10:59Z", s.deadline, "timeout");
  assert.equal(c.history.length, 2);
  assert.equal(update(c, { url, ids: [3] }, "2026-12-05T12:00Z", s.deadline).history.at(-1).ids[0], 2);
  assert.equal(update(null, { url, ids: [3] }, s.deadline, s.deadline).history[0].preDeadline, false);
});
test("late expert files refresh already settled weeks and compare raw XIs only", async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "expert-test-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const snapshot = { ...sample(), _id: "2026-15" };
  snapshot.standard = await select(snapshot.players);
  const result = {
    _id: snapshot._id,
    updated_at: "1",
    participated: snapshot.players.map((p) => p.id),
    actual: Object.fromEntries(snapshot.players.map((p) => [p.id, 2])),
    score: 24,
  };
  const db = {
    collection: (name) =>
      name.endsWith("selections")
        ? { find: () => ({ sort: () => [snapshot] }), findOne: async () => snapshot }
        : { find: () => ({ toArray: async () => [result] }), findOne: async () => result },
  };
  const cache = new Map();
  await refresh(db, dir, cache);
  const team = { ids: snapshot.standard.ids.slice(0, 11), url };
  fs.writeFileSync(
    path.join(dir, "experts-2026-15.json"),
    JSON.stringify({
      PL: update(null, team, "2026-12-01", snapshot.deadline),
      FFScout: update(null, team, "2026-12-20", snapshot.deadline),
    }),
  );
  await refresh(db, dir, cache);
  const totals = JSON.parse(fs.readFileSync(path.join(dir, "totals.json")));
  assert.equal(totals.expertXI.prospective.PL.expertPoints, 22);
  assert.equal(totals.expertXI.prospective.PL.ties, 1);
  assert.equal(totals.expertXI.retrospective.FFScout.publishedPoints, 22);
});
