import { hasScoutForecast } from "./server-shared/scoutCoverage.mjs";
import { kickoffState, normalizeKickoffUpdate } from "./server-shared/kickoff.mjs";

function fixtureStatus(match, fallback) {
  const state = kickoffState({ scoreStatus: match.score_status, kickoffAt: match.kickoff_at,
    homeScore: match.home_score, awayScore: match.away_score, date: match.date, time: match.time });
  return state === "Scheduled" ? fallback : state || match.score_status || fallback;
}

const escape = (value) =>
  String(value ?? "").replace(
    /[&<>"']/g,
    (char) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        char
      ],
  );
function kickoffNotice(match, summary = false) {
  const update = normalizeKickoffUpdate(match.kickoff_update);
  if (!update || !["Delayed", "Postponed"].includes(fixtureStatus(match, ""))) return "";
  const uk = value => new Date(value).toLocaleString("en-GB", { timeZone: "Europe/London", dateStyle: "medium", timeStyle: "short" });
  const revised = update.revised_kickoff_at ? `<strong>Revised kick-off · ${uk(update.revised_kickoff_at)} UK</strong> ` : "";
  if (summary) {
    const label = revised || (fixtureStatus(match, "") === "Postponed" ? "Postponement details" : "Delay details");
    return `<a class="kickoff-summary" href="${escape(matchLink(match))}">${label} ›</a>`;
  }
  const link = item => `<div><a href="${escape(item.url)}">${escape(item.source)}</a> · ${item.observed ? "Checked " : ""}${uk(item.published_at)} UK</div>`;
  return `<div class="kickoff-notice">${revised}${update.time_source ? link(update.time_source) : ""}${escape(update.reason)}${link(update)}</div>`;
}

const todayUK = () =>
  new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/London",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date());
const validDate = (value) =>
  /^\d{4}-\d{2}-\d{2}$/.test(value || "") &&
  Number.isFinite(Date.parse(value)) &&
  new Date(value).toISOString().slice(0, 10) === value;
const ukChannels = (match) => [
  ...new Set(
    (match.tv_channels || [])
      .filter(
        (channel) =>
          /^(GB|UK)$/i.test(channel.countryCode || "") ||
          /^(United Kingdom|UK)$/i.test(channel.country || "") ||
          (!channel.countryCode &&
            !channel.country &&
            /\b(bbc|itv|sky sports|tnt sports|premier sports|uk)\b/i.test(
              channel.name || "",
            )),
      )
      .map((channel) => channel.name.replace(/\s*\(UK\)$/i, "")),
  ),
];
const ukRelevant = (match) =>
  ukChannels(match).length ||
  /^(UEFA (?:Champions|Europa|Conference) League|FIFA World Cup|UEFA European Championship|Premier League|(?:EFL )?Championship|(?:EFL )?League (?:One|Two)|FA Cup|EFL Cup|Carabao Cup|Scottish |Women.s Super League|WSL|National League)/i.test(
    match.league || "",
  ) ||
  /^(England|Scotland|Wales|Northern Ireland)(?: Women)?$/i.test(
    match.home_team || "",
  ) ||
  /^(England|Scotland|Wales|Northern Ireland)(?: Women)?$/i.test(
    match.away_team || "",
  );
const matchLink = (match) =>
  `/matches/${encodeURIComponent(match.match_details_id || [match.date, match.time, match.league, match.home_team, match.away_team].join("|"))}?date=${match.date}`;

// A bounded, short-lived cache serves public HTML and its matching client seed.
export function createPageRenderer(
  apiBaseUrl,
  renderContent,
  present = (value) => value,
  fantasyService = null,
) {
  const cache = new Map();
  const pending = new Map();
  async function rawData(path) {
    const cached = cache.get(path);
    if (cached && Date.now() - cached.time < 10_000) return cached;
    if (pending.has(path)) return pending.get(path);
    const work = (async () => {
      const response = await fetch(`${apiBaseUrl}${path}`, {
        signal: AbortSignal.timeout(1800),
      });
      if (!response.ok)
        return cached && (response.status >= 500 || response.status === 429)
          ? { ...cached, stale: true }
          : { status: response.status };
      const value = {
        value: await response.json(),
        status: 200,
        time: Date.now(),
        hasMore: response.headers.get("X-Has-More") === "true",
        lastUpdated: response.headers.get("X-Last-Updated"),
      };
      cache.delete(path);
      cache.set(path, value);
      while (cache.size > 64) cache.delete(cache.keys().next().value);
      return value;
    })()
      .catch(() => (cached ? { ...cached, stale: true } : { status: 503 }))
      .finally(() => pending.delete(path));
    pending.set(path, work);
    return work;
  }
  async function data(path) {
    const result = await rawData(path);
    return { ...result, value: present(result.value) };
  }
  return async function render(template, originalUrl, origin) {
    const url = new URL(originalUrl, origin);
    let title = "Live scores & fixtures",
      description =
        "Football scores, fixtures and where to watch live in the UK. Follow today’s football with Top Scores.";
    let content = "",
      seed = null,
      status = 200;
    const date = validDate(url.searchParams.get("date"))
      ? url.searchParams.get("date")
      : (url.pathname.startsWith("/competitions/") &&
            url.searchParams.get("section") === "results")
        ? new Date(Date.parse(`${todayUK()}T12:00:00Z`) - 86400000)
            .toISOString()
            .slice(0, 10)
        : todayUK();
    const matchRoute = /^\/matches\/([^/]+)$/.exec(url.pathname);
    const competitionRoute = /^\/competitions\/([^/]+)$/.exec(url.pathname);
    if (matchRoute) {
      const id = decodeURIComponent(matchRoute[1]);
      let result;
      if (id.includes("|") && validDate(id.split("|")[0])) {
        const day = id.split("|")[0];
        const payload = await data(
          `/matches?${new URLSearchParams({ start: day, end: day, time_zone: "Europe/London", page_size: "200", page: "1", sort: "asc" })}`,
        );
        const match = payload.value?.find?.(
          (match) =>
            [
              match.date,
              match.time,
              match.league,
              match.home_team,
              match.away_team,
            ].join("|") === id,
        );
        result = match
          ? { ...payload, value: match }
          : { status: payload.status === 200 ? 404 : payload.status };
      } else
        result = await data(
          `/matches/${encodeURIComponent(id)}?time_zone=Europe%2FLondon`,
        );
      if (result.value) {
        const match = result.value;
        seed = { match, fetchedAt: result.time };
        title = `${match.home_team} v ${match.away_team}`;
        description = `${title}: ${match.league}, ${match.date} at ${match.time} UK. Scores, match updates and UK TV coverage.`;
        content = `<p><a href="/?date=${escape(match.date)}">← Back to matches</a></p><h1>${escape(title)}</h1><p>${escape(match.league)} · ${escape(match.date)} · ${escape(match.time)} UK</p><h2>${match.home_score != null ? `${escape(match.home_score)} – ${escape(match.away_score)}` : escape(match.time)}</h2><p>${escape(fixtureStatus(match, "Upcoming"))}</p>${kickoffNotice(match)}<h2>Where to watch in the UK</h2><p>${escape(ukChannels(match).join(" · ") || "No UK broadcast confirmed.")}</p>`;
      } else {
        title = "Match unavailable";
        content =
          "<h1>Match unavailable</h1><p>Return to the fixtures or try again shortly.</p>";
        status = result.status === 404 || result.status === 400 ? 404 : 503;
      }
    } else if (
      ["/", "/fixtures", "/tv", "/results"].includes(url.pathname) ||
      competitionRoute
    ) {
      const competition = competitionRoute
        ? decodeURIComponent(competitionRoute[1])
        : null;
      title =
        competition ||
        (url.pathname === "/tv"
          ? "Football on UK TV"
          : url.pathname === "/results"
            ? "Football results"
            : title);
      description = `${title}. Fixtures, results and UK broadcast information on Top Scores.`;
      const query = new URLSearchParams({
        start: date,
        end: date,
        time_zone: "Europe/London",
        page_size: "200",
        page: "1",
        sort: "asc",
      });
      const result = await data(`/matches?${query}`);
      content = `<h1>${escape(title)}</h1><p>${escape(date)}</p>`;
      if (Array.isArray(result.value)) {
        seed = {
          date,
          matches: result.value,
          fetchedAt: result.time,
          hasMore: result.hasMore,
          lastUpdated: result.lastUpdated,
        };
        const matches = result.value.filter(
          (match) =>
            (competition
              ? match.league === competition
              : url.searchParams.get("scope") === "all" || ukRelevant(match)) &&
            (url.pathname !== "/tv" || ukChannels(match).length) &&
            (url.pathname !== "/results" ||
              ["FT", "AET", "PENS"].includes(match.score_status)),
        );
        let league = "";
        for (const match of matches) {
          if (match.league !== league) {
            league = match.league;
            content += `<h2><a href="/competitions/${encodeURIComponent(league)}">${escape(league)}</a></h2>`;
          }
          content += `<a class="server-fixture" href="${escape(matchLink(match))}"><time>${escape(fixtureStatus(match, match.time))}</time><strong>${escape(match.home_team)} ${match.home_score != null ? `${escape(match.home_score)} – ${escape(match.away_score)}` : "v"} ${escape(match.away_team)}</strong><span>${escape(ukChannels(match).join(" · "))}</span></a>${kickoffNotice(match, true)}`;
        }
        if (!matches.length)
          content +=
            "<p>No matches for this selection. Choose another date in the fixture list.</p>";
      } else
        content +=
          "<p>Scores are temporarily unavailable. Please try again.</p>";
    } else if (/^\/teams\/[^/]+$/.test(url.pathname)) {
      title = `${decodeURIComponent(url.pathname.slice(7))} · Team details`;
      description = `${title}: season statistics, fixtures, results, squad and manager.`;
      content = `<h1>${escape(title)}</h1><p>Loading team details…</p>`;
    } else if (url.pathname === "/fpl/scout") {
      title = "FPL Scout";
      description = "Compare projected points, plan transfers and explore the next gameweek’s picks.";
      const result = await rawData("/fantasy/scout");
      if (result.value && Date.parse(result.value.deadline) > Date.now()) {
        const s = result.value;
        // Check the entire round before trimming the hydration seed to the starting squad.
        seed = { scout: { ...s, hasForecast: hasScoutForecast(s), stale: result.stale || s.stale, players: s.players.filter(p => s.standard.ids.includes(p.id)) }, fetchedAt: result.time };
      }
      content = "<h1>FPL Scout</h1>";
    } else if (url.pathname === "/fpl/settings") {
      title = "FPL team settings";
      description = "Connect your Top Scores app or choose your FPL team.";
      content = "<h1>FPL team settings</h1>";
    } else if (url.pathname === "/fpl") {
      title = "Fantasy Premier League";
      const entry = url.searchParams.get("entry");
      const event = url.searchParams.get("event");
      if (fantasyService && /^[1-9]\d{0,8}$/.test(entry || "") && (!event || /^[1-9]\d{0,8}$/.test(event))) {
        try {
          let timer;
          const fantasy = await Promise.race([
            fantasyService.squad(Number(entry), Number(event) || undefined),
            new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('SSR timeout')), 1500); }),
          ]).finally(() => clearTimeout(timer));
          seed = { fantasy, fantasyPath: `/api/fpl/entry/${entry}${event ? `?event=${event}` : ""}` };
        } catch { /* Render the usable shell; the client provides retry and errors. */ }
      }
      description = "Your published FPL squad, live points, rivals, leagues and player analysis on Top Scores.";
      content = "<h1>Fantasy Premier League</h1><p>Follow your team using your public manager ID.</p>";
    } else if (url.pathname === "/account") {
      title = "Account";
      content = "<h1>Top Scores account</h1>";
    } else if (url.pathname === "/tables") {
      title = "League tables";
      content = "<h1>League tables</h1><p>Standings and live positions.</p>";
    } else {
      title = "Page not found";
      content =
        "<h1>Page not found</h1><a href='/'>Back to football</a>";
      status = 404;
    }
    const canonical = `${origin}${url.pathname === "/fixtures" ? "/" : url.pathname}${validDate(url.searchParams.get("date")) && !matchRoute ? `?date=${date}` : ""}`;
    const head = `<link rel="canonical" href="${escape(canonical)}"><meta property="og:title" content="${escape(title)} · Top Scores"><meta property="og:description" content="${escape(description)}"><meta property="og:url" content="${escape(canonical)}"><meta property="og:image" content="${escape(origin)}/generated-assets/apple-touch-icon.png?v=3">${status !== 200 ? '<meta name="robots" content="noindex">' : ""}`;
    let root = `<div class="server-page"><a class="wordmark" href="/">top scores.</a><nav aria-label="Primary"><a href="/">Scores & fixtures</a><a href="/tv">On TV</a><a href="/results">Results</a><a href="/tables">Tables</a></nav><main>${content}</main><footer class="site-footer"><span>Top Scores</span><a href="https://skynolimit.dev/">Developed by Sky No Limit</a></footer></div>`;
    if (renderContent && status === 200) {
      seed = {
        ...seed,
        fetchedAt: seed?.fetchedAt || Date.now(),
        rendered: true,
        locale: Intl.DateTimeFormat().resolvedOptions().locale,
      };
      root = await renderContent(originalUrl, seed);
    }
    const html = template
      .replace(
        /<title>.*?<\/title>/s,
        `<title>${escape(title)} · Top Scores</title>`,
      )
      .replace(
        /(<meta\s+name="description"\s+content=")[^"]*/s,
        `$1${escape(description)}`,
      )
      .replace("</head>", `${head}</head>`)
      .replace(
        '<div id="root"></div>',
        `<div id="root">${root}</div><script id="football-seed" type="application/json">${JSON.stringify(seed).replace(/</g, "\\u003c")}</script>`,
      );
    return { html, status };
  };
}
