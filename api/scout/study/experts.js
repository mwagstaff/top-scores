"use strict";
// Public editorial XIs only. No credentials, manager data or changes to published picks.
const fs = require("node:fs"),
  path = require("node:path"),
  cheerio = require("cheerio");
const { legal } = require("../score");
const clubs = require("../../fantasy_team_short_name_mappings.json");
const home = "https://www.fantasyfootballscout.co.uk/",
  pl = "https://www.premierleague.com";
const day = 86400000;
const norm = (s) =>
  String(s || "")
    .toLowerCase()
    .replace(/ø/g, "o")
    .replace(/ß/g, "ss")
    .replace(/ł/g, "l")
    .replace(/đ/g, "dj")
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
const aliases = {
  BOU: ["AFC Bournemouth"],
  BHA: ["Brighton", "Brighton and Hove Albion"],
  COV: ["Coventry", "Coventry City"],
  HUL: ["Hull", "Hull City"],
  IPS: ["Ipswich"],
  LEE: ["Leeds"],
  MCI: ["Man City"],
  MUN: ["Man Utd", "Man United"],
  NEW: ["Newcastle"],
  NFO: ["Nott'm Forest", "Nottm Forest"],
  TOT: ["Spurs", "Tottenham"],
  WHU: ["West Ham"],
};
function unique(xs, label) {
  if (xs.length !== 1) throw Error("Expected one match for " + label + ", found " + xs.length);
  return xs[0];
}
function named(players, name, club) {
  const pool = players.filter((p) =>
    [p.club, clubs[p.club], ...(aliases[p.club] || [])].some((c) => norm(c) === norm(club)),
  );
  const n = norm(name);
  const exact = pool.filter((p) => [p.full, p.name].some((v) => norm(v) === n));
  if (exact.length) return unique(exact, name);
  // Editorial names frequently omit middle names or shorten a compound surname.
  const words = n.split(" ");
  return unique(
    pool.filter((p) => {
      const full = norm(p.full).split(" ");
      if (words.length < 2) return false;
      let i = 0;
      for (const word of full) if (word === words[i]) i++;
      return i === words.length && (words[0] === full[0] || norm(p.name) === words.slice(1).join(" "));
    }),
    name + " (" + club + ")",
  );
}
function team(players) {
  if (
    new Set(players.map((p) => p.id)).size !== 11 ||
    !legal(players) ||
    players.some((p) => players.filter((q) => q.team === p.team).length > 3)
  )
    throw Error("Incomplete, duplicate or illegal expert XI");
  return players.map((p) => p.id);
}
function dated(date, s) {
  const age = Date.parse(s.deadline) - Date.parse(date);
  // Articles give a calendar day only. Capture time independently determines deadline status.
  if (!(age >= -day && age < 15 * day)) throw Error("Article outside gameweek publication window");
}
function ff(html, s) {
  const $ = cheerio.load(html),
    teams = [];
  for (const el of $(".scout-picks-fpl").toArray()) {
    const box = $(el),
      h = box.find(".scoutpicks-title");
    if (norm(h.text()) !== "fpl gw" + s.weeks[0] + " scout picks") continue;
    const url = new URL(h.closest("a").attr("href"), home);
    const m = url.pathname.match(/^\/(\d{4})\/(\d\d)\/(\d\d)\//);
    if (url.origin !== new URL(home).origin || !m || /early-scout-picks/.test(url.pathname))
      throw Error("Unverified Scout Picks article");
    const date = m.slice(1).join("-");
    dated(date, s);
    const players = [];
    for (let pos = 1; pos <= 4; pos++)
      for (const li of box.find(".scout-picks-pitch .row-" + pos + " li").toArray()) {
        const src = $(li).find("img").first().attr("src") || "";
        const code = src.match(/\/players\/[^/]+\/p?(\d+)\.(?:png|webp)/i)?.[1];
        let p;
        if (code)
          p = unique(
            s.players.filter((p) => p.code === Number(code)),
            "photo " + code,
          );
        else {
          const title = $(li)
            .attr("title")
            ?.match(/^(.+?) \((.*?)\) - [^,]+, (.+)$/);
          if (!title) throw Error("Missing player identity");
          p = named(s.players, title[2] + " " + title[1], title[3]);
        }
        if (p.pos !== pos) throw Error("Unexpected position for " + p.name);
        players.push(p);
      }
    teams.push({ url: url.href, date, ids: team(players) });
  }
  if (!teams.length) return null;
  if (teams.some((t) => t.ids.join() !== teams[0].ids.join())) throw Error("Conflicting Scout Picks widgets");
  return teams[0];
}
function links(xml, gw) {
  const $ = cheerio.load(xml, { xml: true });
  return [
    ...new Set(
      $("url > loc")
        .toArray()
        .map((x) => $(x).text().trim())
        .filter(
          (url) =>
            url.startsWith(pl + "/en/news/") &&
            new RegExp("/scout-selection-[a-z0-9-]*gameweek-" + gw + "(?:-|/|$)").test(url),
        ),
    ),
  ];
}
function official(html, url, s) {
  const $ = cheerio.load(html);
  const title = norm($("h1").text());
  if (!title.startsWith("scout selection ") || !new RegExp("\\bgameweek " + s.weeks[0] + "\\b").test(title))
    throw Error("Unexpected Premier League article");
  const date = $("article time").first().attr("datetime");
  dated(date, s);
  const players = [];
  for (const el of $(".article__content :is(h2,h3,h4,h5,h6)").toArray()) {
    const m = $(el)
      .text()
      .trim()
      .match(/^(.+?)\s*\(([^()]+)\)\s*£\s*\d/i);
    if (m) players.push(named(s.players, m[1], m[2]));
  }
  return { url, date, ids: team(players) };
}
async function get(url) {
  const r = await fetch(url, {
    signal: AbortSignal.timeout(15000),
    headers: { "User-Agent": "TopScores-ScoutEvaluation/1.0" },
  });
  if (!r.ok) throw Error("HTTP " + r.status + " from " + new URL(url).hostname);
  return r.text();
}
async function discover(source, s, read = get) {
  if (source === "FFScout") return ff(await read(home), s);
  for (const page of [1, 2, 3]) {
    const urls = links(await read(pl + "/en/sitemap/news-" + page + ".xml"), s.weeks[0]);
    if (urls.length) {
      const url = unique(urls, "Premier League article");
      return official(await read(url), url, s);
    }
  }
  return null;
}
function update(previous, found, now, deadline, error) {
  const history = previous?.history || [],
    last = history.at(-1);
  if (last && Date.parse(now) >= Date.parse(deadline)) return previous;
  if (found && (!last || last.ids.join() !== found.ids.join() || last.url !== found.url))
    history.push({ ...found, captured: now, preDeadline: Date.parse(now) < Date.parse(deadline) });
  return { checked: now, status: error ? "retry" : found ? "captured" : "waiting", error, history };
}
async function collect(db, dir) {
  fs.mkdirSync(dir, { recursive: true });
  const now = Date.now(),
    memo = new Map();
  const read = (url) => {
    if (!memo.has(url)) memo.set(url, get(url));
    return memo.get(url);
  };
  const query = {
    deadline: { $gt: new Date(now - 5 * day).toISOString(), $lt: new Date(now + 14 * day).toISOString() },
  };
  const selections = db.collection("fantasy_scout_selections");
  for await (const s of selections.find(query, { projection: { season: 1, weeks: 1, deadline: 1 } })) {
    if (s._id !== s.season + "-" + s.weeks[0] || !/^\d{4}-\d+$/.test(s._id)) throw Error("Invalid week key");
    const file = path.join(dir, "experts-" + s._id + ".json");
    const state = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file)) : {};
    for (const source of ["FFScout", "PL"]) {
      const prev = state[source],
        remaining = Date.parse(s.deadline) - Date.now();
      if (remaining <= 0 && prev?.history.length) continue;
      const interval = remaining > 2 * day || remaining < 0 ? 3600000 : remaining > 3600000 ? 300000 : 60000;
      if (Date.now() - Date.parse(prev?.checked) < interval - 5000) continue;
      let found, error;
      try {
        // Most timer ticks need only deadline metadata.
        if (!s.players) {
          const projection = Object.fromEntries(
            ["id", "name", "full", "club", "team", "pos", "code"].map((k) => ["players." + k, 1]),
          );
          s.players = (await selections.findOne({ _id: s._id }, { projection })).players;
        }
        found = await discover(source, s, read);
      } catch (e) {
        error = e.message;
      }
      state[source] = update(prev, found, new Date().toISOString(), s.deadline, error);
      console.log(s._id, source, state[source].status, error || "");
      const tmp = file + ".tmp";
      fs.writeFileSync(tmp, JSON.stringify(state, null, 2) + "\n", { mode: 0o600 });
      fs.renameSync(tmp, file);
    }
  }
}
async function main() {
  const client = new (require("mongodb").MongoClient)(process.env.MONGODB_URI_TOP_SCORES);
  try {
    await collect(client.db("top_scores"), process.argv[2]);
  } finally {
    await client.close();
  }
}
if (require.main === module)
  main().catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  });
module.exports = { ff, official, links, discover, update, collect };
