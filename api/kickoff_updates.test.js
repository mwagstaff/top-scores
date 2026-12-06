"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { waiting, chooseReport, parseFeed, officialReports, manualUpdate, socialReport } = require("./kickoff_updates");
const { createStore } = require("./kickoff_update_store");

const match = { match_details_id: "209671", home_team: "Manchester United", away_team: "Coventry City",
  league: "Premier League", kickoff_at: "2026-12-05T15:00:00.000Z", score_status: "LIVE" };
const now = Date.parse("2026-12-05T16:00Z");
const story = { source: "Sky Sports", url: "https://www.skysports.com/news/report", uk: true,
  published_at: "2026-12-05T12:54Z", title: "Man Utd kick-off delayed after protesters blocked the team coach",
  text: "Manchester United against Coventry has been delayed until 4.35pm." };

test("only disrupted fixtures trigger a lookup, including explicit early postponements", () => {
  assert.equal(waiting(match, now - 45 * 60000 - 1), false);
  assert.equal(waiting(match, now - 45 * 60000), true);
  for (const score_status of ["1", "HT", "FT", "ABANDONED"]) assert.equal(waiting({ ...match, score_status }, now), false);
  assert.equal(waiting({ ...match, home_score: 0, away_score: 0 }, now), false);
  for (const score_status of ["POSTPONED", "DELAYED"]) assert.ok(waiting({ ...match, score_status }, now - 7200000));
});

test("realistic RSS and official structured news supply separately attributed facts", async () => {
  const xml = `<rss><channel><item><title>${story.title}</title><link>${story.url}</link>
    <description><![CDATA[<b>${story.text}</b>]]></description><pubDate>${story.published_at}</pubDate></item></channel></rss>`;
  const news = parseFeed(xml, "Sky Sports", "skysports.com");
  assert.equal(parseFeed(xml, "BBC", "bbc.co.uk").length, 0);
  const url = "https://www.manutd.com/news/statement";
  const article = { "@type": "NewsArticle", url, headline: "Team news", datePublished: "2026-12-05T15:45Z",
    description: "Manchester United face Coventry with the game now kicking off at 16:35 GMT." };
  const official = await officialReports([match], "Manchester United", "https://www.manutd.com/news", true,
    async path => `<script type="application/ld+json">${JSON.stringify(path === url ? article : { hasPart: [article] })}</script>`);
  const update = chooseReport(match, [...news, ...official], now);
  assert.equal(update.reason, story.title);
  assert.equal(update.url, story.url);
  assert.equal(update.revised_kickoff_at, "2026-12-05T16:35:00.000Z");
  assert.equal(update.time_source.url, url);
  assert.equal(chooseReport(match, news, now).revised_kickoff_at, update.revised_kickoff_at);
});

test("ignore unrelated, speculative, stale and unsafe reports", () => {
  for (const patch of [{ text: "Manchester United v Hull" }, { text: "Coventry could be delayed" },
    { published_at: "2026-11-05" }, { published_at: "2026-12-06" }, { url: "javascript:alert(1)" }]) {
    assert.equal(chooseReport(match, [{ ...story, ...patch }], now), null);
  }
  const post = { ...story, url: "https://x.com/ManUtd/status/123", account: { verified: true, name: match.home_team, handle: "ManUtd" } };
  assert.ok(socialReport(post, match));
  assert.equal(socialReport({ ...post, account: { ...post.account, verified: false } }, match), null);
  assert.equal(socialReport({ ...post, url: "https://x.com/fan/status/123" }, match), null);
});

test("British summer time, tentative times and postponements", () => {
  const summer = { ...match, kickoff_at: "2026-07-01T14:00:00Z" };
  const report = { ...story, published_at: "2026-07-01T13:00Z" };
  const at = Date.parse("2026-07-01T14:30Z");
  assert.equal(chooseReport(summer, [report], at).revised_kickoff_at, "2026-07-01T15:35:00.000Z");
  for (const text of ["Coventry delayed until 17:00 tomorrow", "Coventry delayed until 17:00 local time",
    "Coventry delayed until 12:00", "Coventry delayed until 17:99", "Coventry delayed until 17:00 subject to inspection"]) {
    assert.equal(chooseReport(summer, [{ ...report, text }], at).revised_kickoff_at, null);
  }
  const postponed = chooseReport({ ...match, score_status: "POSTPONED" }, [{ ...story,
    title: "Man Utd v Coventry postponed due to flooding", text: "" }], now);
  assert.equal(postponed.revised_kickoff_at, null);
  assert.match(postponed.reason, /flooding/);
});

test("background lookup is shared, survives restart, honours overrides and clears when play starts", async () => {
  const rows = new Map();
  let calls = 0, time = now;
  const options = {
    now: () => time, news: async () => [story], reports: async () => { calls++; return []; },
    read: async name => rows.get(name)?.payload ? [rows.get(name)] : [],
    save: async (name, _id, payload) => rows.set(name, { _id, payload }),
  };
  const store = createStore(options);
  await store.refresh([{ ...match, score_status: "FT" }]);
  assert.equal(calls, 0);
  await Promise.all([store.refresh([match]), store.refresh([match])]);
  await store.refresh([match]);
  assert.equal(calls, 1);
  assert.equal(store.present(match).kickoff_update.reason, story.title);
  const summary = { id: "209671", date: "2026-12-05", time: "15:00", score_status: "DELAYED" };
  assert.deepEqual(store.present(summary).kickoff_update, store.present(match).kickoff_update);
  assert.equal(store.get({ ...summary, time: "17:30" }), null);
  assert.equal(store.get({ ...summary, score_status: "1" }), null);
  const manual = manualUpdate({ reason: "Pitch inspection", source: "Club", url: "https://example.org/statement" }, now);
  await store.override(match, manual);
  assert.deepEqual(store.get(match), manual);
  const restarted = createStore({ ...options, news: async () => [] });
  await restarted.refresh([match]);
  assert.deepEqual(restarted.get(match), manual);
  await restarted.override(match, null);
  assert.equal(restarted.get(match).source, story.source);
  assert.equal(restarted.get({ ...match, score_status: "2" }), null);
  assert.equal(restarted.get({ ...match, kickoff_at: "2026-12-12T15:00Z" }), null);
  time += 16 * 60000;
  assert.equal(restarted.get(match), null);
  assert.throws(() => manualUpdate({ ...manual, url: "javascript:alert(1)" }, now));
});

test("the list and details can adopt the confirmed revised kick-off at different times", async () => {
  const options = {
    now: () => now, read: async () => [], save: async () => true,
    news: async () => [story], reports: async () => [],
  };
  const store = createStore(options);
  await store.refresh([match]);
  const report = store.get(match);
  const revised = { ...match, score_status: "DELAYED", kickoff_at: "2026-12-05T16:35Z" };
  assert.deepEqual(store.get(revised), report);
  await store.refresh([revised]);
  assert.deepEqual(store.get(revised), report);
  assert.deepEqual(store.get(match), report);
  assert.equal(store.get({ ...revised, score_status: "1" }), null);
  assert.equal(store.present({ ...revised, kickoff_at: "2026-12-05T17:30Z" }).kickoff_update, null);
  const cold = createStore(options);
  await cold.refresh([revised]);
  assert.deepEqual(cold.get(revised), report);
});
