"use strict";

const cheerio = require("cheerio");
const HOUR = 3600000;
const feeds = [
  ["BBC Sport", "https://feeds.bbci.co.uk/sport/football/rss.xml", "bbc.co.uk"],
  ["Sky Sports", "https://www.skysports.com/rss/12040", "skysports.com"],
  ["Sky News", "https://feeds.skynews.com/feeds/rss/uk.xml", "sky.com"],
];
const london = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Europe/London", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit",
});
const clean = value => String(value || "").replace(/\s+/g, " ").trim();
const words = value => clean(value).toLowerCase().replace(/\butd\b/g, "united").replace(/\bman (united|city)\b/g, "manchester $1").replace(/[^\p{L}\d]+/gu, " ").trim();
const idOf = m => String(m.match_details_id || m.id);
const iso = value => Number.isFinite(Date.parse(value)) ? new Date(value).toISOString() : null;
function safeURL(value) {
  try {
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password ? url : null;
  } catch { return null; }
}

function waiting(m, now) {
  const status = clean(m.score_status || m.match_time).toUpperCase();
  if (/^(MATCH )?POSTPONED\.?$/.test(status)) return true;
  if (m.home_score != null || m.away_score != null || m.home_goal_scorers?.length || m.away_goal_scorers?.length) return false;
  return status === "DELAYED" || (/^(NS|LIVE|INPLAY|0'?)?$/.test(status) && now >= Date.parse(m.kickoff_at) + HOUR / 4);
}

function mentions(text, m, side) {
  const full = words(m[side + "_team"]);
  const names = [full, words(m[side + "_short_name"]), full.replace(/ (city|fc)$/, "")];
  return names.some(name => name.length >= 3 && (" " + words(text) + " ").includes(" " + name + " "));
}

// Only interpret an explicit new time on the same UK match day. Never guess a date
// from relative delays, an original kick-off, a foreign time zone or a tentative time.
function revisedTime(text, kickoff) {
  if (/\b(tomorrow|next week|next month|local time|EST|EDT|CET|CEST|PST|PDT|UTC[+-]|expected|provisional|earliest|not before|could|may|unconfirmed|subject to)\b/i.test(text)) return null;
  if (/\b(?:on|next) (?:mon|tues|wednes|thurs|fri|satur|sun)day|\b\d{1,2}(?:st|nd|rd|th)? (?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)/i.test(text)) return null;
  const times = [...text.matchAll(/\b(?:now kicking off at |will now kick off at |delayed until |pushed back to |moved to |rescheduled (?:to|for) |(?:new |revised )kick[ -]?off(?: time)?(?: is| at|:)? |kick[ -]?off (?:is now (?:at )?|will now be (?:at )?|has been confirmed (?:for|as) ))(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?\b/gi)];
  if (times.length !== 1) return null;
  const [, h, min, suffix] = times[0];
  if ((!min && !suffix) || (suffix && (+h < 1 || +h > 12)) || +h > 23 || +min > 59) return null;
  const hour = suffix ? +h % 12 + (/pm/i.test(suffix) ? 12 : 0) : +h;
  const [day, month, year] = london.format(kickoff).split(",")[0].split("/");
  for (const offset of [0, 1]) {
    const date = new Date(Date.UTC(+year, +month - 1, +day, hour - offset, +(min || 0)));
    const clock = String(hour).padStart(2, "0") + ":" + (min || "00");
    if (date >= kickoff && london.format(date) === day + "/" + month + "/" + year + ", " + clock) return date.toISOString();
  }
  return null;
}

function parseFeed(xml, source, domain) {
  const $ = cheerio.load(xml, { xml: true });
  return $("item").toArray().flatMap(item => {
    const field = key => clean($(item).find(key).first().text());
    const url = safeURL(field("link"));
    if (!url || !(url.hostname === domain || url.hostname.endsWith("." + domain))) return [];
    const plain = key => clean(cheerio.load(field(key)).text());
    return [{ source, url: url.href, title: plain("title"), text: plain("description"), published_at: field("pubDate"), uk: true }];
  });
}

function socialReport(item, m) {
  const account = item.account;
  const handle = clean(account?.handle).toLowerCase().replace(/^@/, "");
  const url = safeURL(item.url);
  if (!account?.verified || !url || !["x.com", "twitter.com", "www.x.com", "www.twitter.com"].includes(url.hostname)
      || url.pathname.split("/")[1].toLowerCase() !== handle || !/^\/[^/]+\/status\/\d+/.test(url.pathname)) return null;
  const league = ["premierleague", "efl", "thefacup"].includes(handle);
  const club = ["home", "away"].find(side => words(account.name).replace(/ (fc|football club)$/, "") === words(m[side + "_team"]));
  const knownClub = ({ manutd: "manchester united", coventry_city: "coventry city" })[handle];
  const linkedClub = club && item.linked?.teams?.some(team => String(team.id) === String(m[club + "_team_id"]));
  if (!league && !(club && (knownClub === words(m[club + "_team"]) || linkedClub))) return null;
  return { ...item, source: account.name || "@" + handle, official: true, club, uk: league || m.league === "Premier League",
    linked: item.linked?.events?.some(e => String(e.id) === idOf(m)) };
}

function chooseReport(m, items, now) {
  const kickoff = Date.parse(m.kickoff_at);
  const candidates = [];
  for (const item of items.filter(Boolean)) {
    const url = safeURL(item.url);
    const published = Date.parse(item.published_at);
    if (!url || !item.source || !Number.isFinite(published) || published > now + 60000 || published < kickoff - 24 * HOUR) continue;
    const title = clean(item.title), body = clean(item.text);
    const text = clean(title + " " + body);
    if (!item.linked && !["home", "away"].every(side => item.club === side || mentions(text, m, side))) continue;
    if (!/\b(delay(?:ed)?|postponed|called off|pushed back|rescheduled|now kicking off|will now kick off|revised kick[ -]?off|new kick[ -]?off)\b/i.test(text)
        || /\b(might|could|rumour|risk of|not delayed|not postponed|no delay|last season|previous meeting|if postponed)\b/i.test(text)) continue;
    const postponed = /postponed/i.test(m.score_status || m.match_time || "");
    if (!postponed && /\b(?:postponed|called off)\b/i.test(text)) continue;
    const revised = item.uk && !postponed ? revisedTime(text, kickoff) : null;
    const explanation = [title, ...body.split(/(?<=[.!?])\s+/)].find(line =>
      line.length <= 230 && !/unforeseen circumstances|after \d|after a delay|after being delayed/i.test(line) && /\b(delay(?:ed)?|postponed|called off|kick[ -]?off)\b/i.test(line) &&
      /\b(because|due to|owing to|following|after|amid|caused by|as a result of)\b/i.test(line) && !line.includes("?") && (!postponed || /postponed|called off/i.test(line)));
    if (!explanation && !revised) continue;
    candidates.push({ official: Boolean(item.official), reason: explanation || null, revised,
      attribution: { source: item.source, url: url.href, published_at: new Date(published).toISOString(),
        ...(item.observed ? { observed: true } : {}) } });
  }
  candidates.sort((a, b) => Number(b.official) - Number(a.official) ||
    b.attribution.published_at.localeCompare(a.attribution.published_at));
  const reason = candidates.find(item => item.reason);
  const time = candidates.find(item => item.revised);
  if (!reason && !time) return null;
  return { ...(reason || time).attribution, reason: reason?.reason || null, revised_kickoff_at: time?.revised || null,
    ...(reason && time && reason.attribution.url !== time.attribution.url ? { time_source: time.attribution } : {}) };
}

async function download(url) {
  const response = await fetch(url, { signal: AbortSignal.timeout(6000) });
  if (!response.ok) throw Error("Report HTTP " + response.status);
  return response.text();
}

async function available(requests) {
  return (await Promise.allSettled(requests)).flatMap(r => r.status === "fulfilled" ? r.value : []);
}

// Read published article metadata only from the same official site as the index.
function articles(html) {
  const $ = cheerio.load(html);
  return $('script[type="application/ld+json"]').toArray().flatMap(node => {
    try { return [JSON.parse($(node).text())].flat(); } catch { return []; }
  });
}

async function officialReports(matches, source, index, club, load = download) {
  const root = new URL(index);
  const html = await load(index);
  const links = club
    ? articles(html).flatMap(page => page.hasPart || []).filter(item =>
        /delay|postpon|kick[ -]?off|kicking off|reschedul/i.test(item.description)).map(item => item.url)
    : cheerio.load(html, { xml: true })("loc").toArray().slice(0, 60).map(node => node.children[0]?.data)
        .filter(url => matches.some(m => mentions(url, m, "home") || mentions(url, m, "away")));
  return available([...new Set(links)].filter(url => safeURL(url)?.origin === root.origin).slice(0, 4).map(async url => {
    const page = await load(url);
    const $ = cheerio.load(page);
    const article = articles(page).find(item => item["@type"] === "NewsArticle");
    return [{ source, url, official: true, uk: true,
      title: article?.headline || $('meta[property="og:title"]').attr("content"),
      text: article?.description || $('meta[name="description"]').attr("content"),
      published_at: article?.datePublished || $('meta[property="article:published_time"]').attr("content") }];
  }));
}

async function newsReports(matches = []) {
  const requests = feeds.map(async ([source, url, domain]) => parseFeed(await download(url), source, domain));
  const premier = matches.filter(m => m.league === "Premier League");
  if (premier.length) requests.push(officialReports(premier, "Premier League", "https://www.premierleague.com/en/sitemap/news-1.xml", false));
  if (matches.some(m => [m.home_team, m.away_team].some(name => words(name) === "manchester united"))) {
    requests.push(officialReports(matches, "Manchester United", "https://www.manutd.com/en/news", true));
  }
  return available(requests);
}

async function bsdReports(m) {
  const client = require("./bsd_client");
  const id = idOf(m);
  const requests = [
    client.getSocial({ eventId: id }, { maxPages: 1 }).then(items => items.map(item => socialReport(item, m)).filter(Boolean).map(item => ({ ...item, linked: true }))),
    ...[m.home_team_id, m.away_team_id].filter(Boolean).map(team_id =>
      client.getSocial({}, { query: { team_id }, maxPages: 1 }).then(items => items.map(item => socialReport(item, m)))),
    client.getCommentary(id).then(data => (data.commentary || []).map(line => ({
      source: "Match commentary", linked: true, uk: m.league === "Premier League", text: line.text,
      observed: !line.published_at && !line.timestamp, published_at: line.published_at || line.timestamp || new Date().toISOString(),
      url: "https://top-scores.com/api/v1/matches/" + id + "/commentary?format=text",
    }))),
  ];
  return available(requests);
}

function manualUpdate(input, now) {
  if (input === null) return null;
  const reason = clean(input?.reason), source = clean(input?.source), url = safeURL(input?.url);
  const revised = iso(input?.revised_kickoff_at);
  const published = iso(input?.published_at || new Date(now).toISOString());
  if ((!reason && !revised) || reason.length > 230 || !source || source.length > 80 || !url || url.href.length > 2048 ||
      !published || (input?.revised_kickoff_at && !revised)) throw Error("Enter a reason or revised time, a source name, a valid HTTPS link and valid dates.");
  return { reason: reason || null, source, url: url.href, published_at: published, revised_kickoff_at: revised };
}

module.exports = { waiting, parseFeed, socialReport, chooseReport, officialReports, newsReports, bsdReports, manualUpdate, idOf };
