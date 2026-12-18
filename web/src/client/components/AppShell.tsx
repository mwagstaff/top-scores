import { useAccountProvider } from "../accountCompetitions";
import { KeyHint } from "../keyboard";
import { Link, NavLink, useLocation } from "react-router-dom";
import { useEffect, useState, type PropsWithChildren } from "react";
import { competitionPath, dateLabel, localDate, validDate } from "../football";
import { useInitialSeed } from "../bootstrap";
import { normalizeMatch } from "../api";
import { loadDay } from "../dayStore";
import { countCompetitions } from "../football";
import { loadCompetitions, type Competition } from "../catalog";
import { competitionLogo } from "../competitionLogos";
import { isMatchAbandoned, isMatchFinished, isMatchLive } from "../matchState";
import { ScrollPosition } from "./ScrollPosition";

const signedInAvatar = new URL("../assets/signed-in-account.png", import.meta.url).href;

export function AppShell({ children }: PropsWithChildren) {
  const accountProvider = useAccountProvider();
  const location = useLocation();
  const isFantasy = location.pathname === "/fpl" || location.pathname === "/fpl/settings" || location.pathname === "/fpl/scout";
  const [competitions, setCompetitions] = useState<Competition[]>([]);
  const [catalogError, setCatalogError] = useState(false);
  useEffect(() => { if (isFantasy) return; let active = true; loadCompetitions().then(items => { if (active) setCompetitions(items); }).catch(() => { if (active) setCatalogError(true); }); return () => { active = false; }; }, [isFantasy]);
  const seed = useInitialSeed();
  const requestedDate = new URLSearchParams(location.search).get("date");
  const selectedDate = validDate(requestedDate) ? requestedDate : null;
  const activityDate = selectedDate || localDate();
  const activityDateLabel = activityDate === localDate() ? "today" : `on ${dateLabel(activityDate)}`;
  const [activity, setActivity] = useState(() => {
    const matches = seed?.date === activityDate && seed.matches
      ? seed.matches.map(normalizeMatch)
      : [];
    return {
      date: activityDate,
      counts: countCompetitions(matches),
      liveCounts: countCompetitions(matches.filter(isMatchLive)),
      finishedCounts: countCompetitions(matches.filter((match) => isMatchFinished(match) || isMatchAbandoned(match))),
    };
  });
  useEffect(() => {
    if (isFantasy) return;
    let cancelled = false,
      running = false;
    const update = async () => {
      if (document.visibilityState !== "visible" || running || cancelled) return;
      running = true;
      const date = selectedDate || localDate();
      try {
        let day = await loadDay(date);
        while (day.hasMore && !cancelled)
          day = await loadDay(date, false, true, day.page + 1);
        if (!cancelled)
          setActivity({
            date,
            counts: countCompetitions(day.matches),
            liveCounts: countCompetitions(day.matches.filter(isMatchLive)),
            finishedCounts: countCompetitions(day.matches.filter((match) => isMatchFinished(match) || isMatchAbandoned(match))),
          });
      } catch {
        /* Keep the last known activity if a refresh fails. */
      } finally {
        running = false;
      }
    };
    void update();
    const timer = window.setInterval(update, 60_000);
    document.addEventListener("visibilitychange", update);
    return () => {
      cancelled = true;
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", update);
    };
  }, [selectedDate, isFantasy]);
  useEffect(() => {
    document.documentElement.dataset.theme = "dark";
  }, []);
  const nav = [
    { to: "/", label: "Scores & fixtures", mark: "◷" },
    { to: "/tv", label: "On TV", mark: "▣" },
    { to: "/results", label: "Results", mark: "↙" },
    { to: "/tables", label: "Tables", mark: "≡" },
    { to: "/fpl", label: "FPL", mark: "♜" },
    { to: "/account", label: "Account", mark: "◎" },
  ];
  return (
    <div className="football-app" onMouseOver={prefetchTeam} onFocus={prefetchTeam}>
      <ScrollPosition />
      <a className="skip-link" href="#main-content">
        Skip to content
      </a>
      <header className="site-header">
        <div className="site-header-inner">
          <Link
            to="/"
            className="wordmark"
            aria-label="Top Scores home"
          >
            <img
              src="/generated-assets/app-icon.png?v=3"
              width="44"
              height="44"
              alt=""
            />
            <span>Top Scores</span>
          </Link>
          <nav className="main-nav" aria-label="Primary">
            {nav.map((item) => (
              <NavLink key={item.to} to={item.to} aria-label={item.to === "/account" && accountProvider ? "Account, signed in" : undefined}>
                {item.to === "/account" && accountProvider ? (
                  <img src={signedInAvatar} alt="" width="26" height="26" />
                ) : <span aria-hidden="true">{item.to === "/fpl" ? <img className="nav-fpl-icon" src="/generated-assets/fpl-lion.png" width="20" height="22" alt="" /> : item.mark}</span>}
                <span>{item.label}</span>
                {item.to !== "/account" && <KeyHint>{{ "/": "S", "/tv": "V", "/results": "R", "/tables": "T", "/fpl": "F" }[item.to]!}</KeyHint>}
              </NavLink>
            ))}
          </nav>
        </div>
      </header>
      <div className={`site-layout${isFantasy ? " site-layout-fantasy" : ""}`}>
        {!isFantasy && <aside className="league-rail" aria-label="Competitions">
          <span className="eyebrow">Competitions <KeyHint>C</KeyHint></span>
          <span className="competition-keyboard-guide" aria-hidden="true">↑ ↓ move · Enter open</span>
          {catalogError && <p>Competitions unavailable. Reload to retry.</p>}
          {competitions.map(({ id, name, aliases }, index) => {
            const names = [name, ...aliases];
            const count = activity.date === activityDate
              ? names.reduce((total, alias) => total + (activity.counts[alias] || 0), 0)
              : 0;
            const live = names.some((alias) => (activity.liveCounts[alias] || 0) > 0);
            const finished = count > 0 && names.reduce((total, alias) => total + (activity.finishedCounts[alias] || 0), 0) === count;
            return (
              <Link
                key={name}
                className={
                  location.pathname === competitionPath(name) ? "selected" : ""
                }
                to={`${competitionPath(name)}${selectedDate ? `?date=${selectedDate}` : ""}`}
              >
                <span className="league-number">
                  {competitionLogo(id, name) ? <img src={competitionLogo(id, name)} width="26" height="26" alt="" loading="lazy" /> : String(index + 1).padStart(2, "0")}
                </span>
                <span className="league-name">{name.replace("UEFA ", "")}</span>
                {count > 0 && (
                  <span
                    className={`competition-count${live ? " is-live" : finished ? " is-finished" : ""}`}
                    aria-label={`${count} ${count === 1 ? "match" : "matches"} ${activityDateLabel}${live ? ", live match in progress" : finished ? ", all matches finished" : ""}`}
                    title={`${count} ${count === 1 ? "match" : "matches"} ${activityDateLabel}${live ? " · live match in progress" : finished ? " · all matches finished" : ""}`}
                  >
                    {count}
                  </span>
                )}
              </Link>
            );
          })}
        </aside>}
        <main id="main-content" className="site-main" tabIndex={-1}>
          {children}
        </main>
      </div>
      <footer className="site-footer">
        <span>Top Scores</span>
        <a href="https://skynolimit.dev/">Developed by Sky No Limit</a>
      </footer>
    </div>
  );
}

function prefetchTeam(event: { target: EventTarget | null }) {
  const link = (event.target as HTMLElement)?.closest?.('a[href^="/teams/"]');
  if (!link) return;
  const url = new URL(link.getAttribute('href')!, window.location.origin);
  void import('../teamData').then(({ loadTeam }) => loadTeam(decodeURIComponent(url.pathname.slice(7)), url.searchParams.get('id') || undefined));
  void import('./TeamPage');
}
