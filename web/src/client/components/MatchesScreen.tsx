import { useAccountFields, accountSelection, editCompetitions, scopeFields } from "../accountCompetitions";
import { useEscapeDismiss } from "../escape";
import { KeyHint, useMatchKeyboard } from "../keyboard";
import { useEffect, useMemo, useState, useRef } from "react";
import { Link, useLocation, useNavigate, useSearchParams } from "react-router-dom";
import { competitionDateCounts, preferredCompetitionDate, nextMatchDate, nextMatchDateLabel } from "../competitionDates";
import { competitionLogo } from "../competitionLogos";
import { loadCompetitions } from "../catalog";
import { cachedDay, loadDay } from "../dayStore";
import { nextTVGuideDay } from "../tvGuide";
import {
  competitionPath,
  displayTime,
  rankedTVMatches,
  dateLabel,
  matchPath,
  matchesSearchQuery,
  moveDate,
  ukChannels,
  localDate,
  validDate,
} from "../football";
import { isMatchAbandoned, isMatchFinished } from "../matchState";
import { BroadcastChannels, FixtureRow, WatchabilityRating } from "./FixtureRow";
import { PageMeta } from "./PageMeta";
import { StadiumBackdrop } from "./StadiumBackdrop";
import { defaultPreferences, type Match, type MatchesMode } from "../types";
import { useInitialSeed } from "../bootstrap";
import { normalizeMatch } from "../api";
import { fetchTeamRankings } from "../api";
import { isEuropeanClubCompetition, useEnglishEuropeanMatcher } from "../englishClubs";
import { readMatchViewPreferences, saveMatchViewPreferences, useMatchViewPreferences, type MatchScope } from "../matchViewPreferences";

export function MatchesScreen({
  mode = "fixtures",
  tv = false,
  competition,
}: {
  mode?: MatchesMode;
  tv?: boolean;
  competition?: string;
}) {
  const navigate = useNavigate();
  const location = useLocation();
  const dateRail = useRef<HTMLDivElement>(null);
  const [params, setParams] = useSearchParams();
  const savedView = useMatchViewPreferences();
  const [competitionAliases, setCompetitionAliases] = useState<string[]>([]);
  useEffect(() => { let active = true; if (competition) loadCompetitions().then(items => { if (active) { const entry = items.find(item => item.name === competition || item.aliases.includes(competition)); setCompetitionAliases(entry ? [entry.name, ...entry.aliases] : []); } }).catch(() => {}); return () => { active = false; }; }, [competition]);
  const fields = useAccountFields();
  const sort = fields.matchGroupSortOrder;
  const preferences = useMemo(() => ({...defaultPreferences, matchGroupSortOrder:
    sort === "alphabetical" || sort === "teamScore" || sort === "kickoffThenTeamScore" ? sort : defaultPreferences.matchGroupSortOrder
  }), [sort]);
  const today = localDate();
  const seed = useInitialSeed();
  const [todayFinished, setTodayFinished] = useState<boolean | undefined>(() =>
    seed?.date === today && seed.matches ? seed.matches.map(normalizeMatch).some((match) => isMatchFinished(match) || isMatchAbandoned(match)) : undefined);
  useEffect(() => {
    if (mode !== "results") return;
    let cancelled = false;
    const check = async () => {
      if (document.visibilityState !== "visible") return;
      try {
        let day = await loadDay(today);
        while (day.hasMore && !day.matches.some((match) => isMatchFinished(match) || isMatchAbandoned(match)) && !cancelled)
          day = await loadDay(today, false, true, day.page + 1);
        if (!cancelled) setTodayFinished(day.matches.some((match) => isMatchFinished(match) || isMatchAbandoned(match)));
      } catch { /* Do not hide today when its status is unknown. */ }
    };
    void check();
    const timer = window.setInterval(check, 60_000);
    return () => { cancelled = true; window.clearInterval(timer); };
  }, [mode, today]);
  const latestResultDate = todayFinished === false ? moveDate(today, -1) : today;
  const requestedDate = params.get("date");
  const candidateDate = validDate(requestedDate) ? requestedDate : mode === "results" ? latestResultDate : today;
  const date = tv && candidateDate < today ? today : mode === "results" && candidateDate > latestResultDate ? latestResultDate : candidateDate;
  useEffect(() => {
    if (validDate(requestedDate) && requestedDate !== date) {
      setParams(current => { const next = new URLSearchParams(current); next.set("date", date); return next; }, { replace: true, state: location.state });
    }
  }, [requestedDate, date, setParams]);
  useEffect(() => {
    const apply = () => setParams(current => {
      const next = new URLSearchParams(current), view = readMatchViewPreferences();
      next.set("scope", view.scope); next.set("highlight", view.highlightEnglishEuropean ? "1" : "0");
      return next;
    }, {replace:true});
    window.addEventListener("account-competitions", apply);
    return () => window.removeEventListener("account-competitions", apply);
  }, [setParams]);
  const requestedScope = params.get("scope");
  const scope: MatchScope = requestedScope === "top" || requestedScope === "epl" || requestedScope === "all"
    ? requestedScope : savedView.scope;
  const selectedOptions = accountSelection(fields);
  const dayScope = competition ? false : selectedOptions.length && !selectedOptions.includes("scope:all")
    ? "view_option=" + selectedOptions.join(",") : scope === "all" ? false : scope;
  const filteredScope = Boolean(dayScope);
  const filter =
    tv ? "tv" : "all";

  const seededDay = useMemo(
    () =>
      !filteredScope && seed?.date === date && seed.matches
        ? {
            matches: seed.matches.map(normalizeMatch),
            fetchedAt: seed.fetchedAt,
            page: 1,
            hasMore: Boolean(seed.hasMore),
            lastUpdated: seed.lastUpdated || null,
            totalCount: seed.matches.length,
          }
        : undefined,
    [seed, date, filteredScope],
  );
  const [query, setQuery] = useState<string>(location.state?.restoredMatchQuery || "");
  const [searchOpen, setSearchOpen] = useState(false);
  const searchToggle = useRef<HTMLButtonElement>(null);
  useEscapeDismiss(searchOpen, () => {
    setSearchOpen(false);
    setQuery("");
    searchToggle.current?.focus();
  });
  const searchInput = useRef<HTMLInputElement>(null);
  const [data, setData] = useState(() => ({
    key: `${date}:${dayScope}`,
    value:
      seededDay || (seed?.rendered ? undefined : cachedDay(date, dayScope)),
  }));
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [refresh, setRefresh] = useState(0);
  const [rating, setRating] = useState<((name: string, id?: string | null) => number) | null>(null);
  const key = `${date}:${dayScope}`;
  const detailsAvailable = !tv && date <= today;
  const requestedDetails = params.get("details");
  const showDetails = detailsAvailable && (requestedDetails === "1" || (requestedDetails !== "0" && savedView.showDetails));
  const requestedHighlight = params.get("highlight");
  const highlightEnglish = requestedHighlight === "1" || (requestedHighlight !== "0" && savedView.highlightEnglishEuropean);
  useEffect(() => {
    const storedView = readMatchViewPreferences();
    const changes: { scope?: MatchScope; showDetails?: boolean; highlightEnglishEuropean?: boolean } = {};
    const next = new URLSearchParams(params);
    if (requestedScope === "all" || requestedScope === "top" || requestedScope === "epl") {
      if (storedView.scope !== requestedScope) changes.scope = requestedScope;
    } else next.set("scope", storedView.scope);
    if (!detailsAvailable) next.delete("details");
    else if (requestedDetails === "1" || requestedDetails === "0") {
      if (storedView.showDetails !== (requestedDetails === "1")) changes.showDetails = requestedDetails === "1";
    } else next.set("details", storedView.showDetails ? "1" : "0");
    if (requestedHighlight === "1" || requestedHighlight === "0") {
      if (storedView.highlightEnglishEuropean !== (requestedHighlight === "1")) changes.highlightEnglishEuropean = requestedHighlight === "1";
    } else next.set("highlight", storedView.highlightEnglishEuropean ? "1" : "0");
    if (Object.keys(changes).length) saveMatchViewPreferences(changes);
    if (next.toString() !== params.toString()) setParams(next, { replace: true, state: location.state });
  }, [params, requestedScope, requestedDetails, requestedHighlight, savedView, detailsAvailable, setParams]);
  const payload = data.key === key ? data.value : cachedDay(date, dayScope);
  useEffect(() => {
    if (!preferences.matchGroupSortOrder.toLowerCase().includes("teamscore"))
      return;
    let cancelled = false;
    void Promise.all([import("../matchGrouping"), fetchTeamRankings()])
      .then(([module, entries]) => {
        const lookup = new module.TeamRatingLookup(entries);
        if (!cancelled)
          setRating(() => lookup.resolvedRating.bind(lookup));
      })
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, [preferences.matchGroupSortOrder]);
  useEffect(() => {
    let cancelled = false,
      inFlight = false;
    let timer = 0;
    setError("");
    const run = async () => {
      if (inFlight || cancelled) return;
      if (document.visibilityState !== "visible") {
        timer = window.setTimeout(run, 60_000);
        return;
      }
      inFlight = true;
      setBusy(true);
      try {
        const value = await loadDay(date, dayScope, refresh > 0);
        if (!cancelled) {
          setData({ key, value });
          setError("");
        }
      } catch (error) {
        if (!cancelled)
          setError(
            error instanceof Error
              ? error.message
              : "Scores are temporarily unavailable.",
          );
      } finally {
        inFlight = false;
        if (!cancelled) {
          setBusy(false);
          window.clearTimeout(timer);
          timer = window.setTimeout(
            run,
            date === localDate()
              ? 10_000
              : preferences.refreshIntervalMinutes * 60_000,
          );
        }
      }
    };
    const activate = () => {
      if (document.visibilityState === "visible") void run();
    };
    void run();
    window.addEventListener("online", activate);
    document.addEventListener("visibilitychange", activate);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
      window.removeEventListener("online", activate);
      document.removeEventListener("visibilitychange", activate);
    };
  }, [key, refresh, preferences.refreshIntervalMinutes]);
  useEffect(() => {
    if (!payload) return;
    const connection = (
      navigator as Navigator & {
        connection?: { saveData?: boolean; effectiveType?: string };
      }
    ).connection;
    if (connection?.saveData || /2g/.test(connection?.effectiveType || ""))
      return;
    const timer = window.setTimeout(() => {
      void loadDay(moveDate(date, -1), dayScope).catch(() => {});
      void loadDay(moveDate(date, 1), dayScope).catch(() => {});
    }, 1500);
    return () => window.clearTimeout(timer);
  }, [key, Boolean(payload)]);
  useEffect(() => {
    if (!competition || requestedDate) return;
    let active = true;
    void loadCompetitions().then(items => {
      const entry = items.find(item => item.name === competition || item.aliases.includes(competition));
      return preferredCompetitionDate([...new Set([competition, ...(entry ? [entry.name, ...entry.aliases] : [])])], today, mode === 'results');
    }).then(nextDate => {
      if (active && nextDate) setParams(current => { if (current.has('date')) return current; const next = new URLSearchParams(current); next.set('date', nextDate); return next; }, { replace: true, state: location.state });
    }).catch(() => {});
    return () => { active = false; };
  }, [competition, requestedDate, today, mode, setParams]);
  const [dateCountsReady, setDateCountsReady] = useState(false);
  const [dateActivity, setDateActivity] = useState<{ counts: Record<string, number>; liveDates: Record<string, boolean>; finishedDates: Record<string, boolean> }>({ counts: {}, liveDates: {}, finishedDates: {} });
  const { counts: dateCounts, liveDates, finishedDates } = dateActivity;
  useEffect(() => {
    let active = true;
    setDateActivity({ counts: {}, liveDates: {}, finishedDates: {} });
    setDateCountsReady(false);
    const names = competition ? [...new Set([competition, ...competitionAliases])] : [];
    const update = () => {
      if (document.visibilityState !== "visible") return;
      void competitionDateCounts(names, moveDate(date, -15), moveDate(date, 15), mode === 'results', { scope: dayScope, tv, query, leagues: params.get('comps')?.split(',') })
        .then(activity => { if (active) { setDateActivity(activity); setDateCountsReady(true); } }).catch(() => {});
    };
    update();
    const timer = window.setInterval(update, 60_000);
    document.addEventListener("visibilitychange", update);
    return () => { active = false; window.clearInterval(timer); document.removeEventListener("visibilitychange", update); };
  }, [competition, competitionAliases, date, mode, dayScope, tv, query, params.get("comps")]);
  useEffect(() => {
    const rail = dateRail.current;
    const selected = rail?.querySelector<HTMLElement>('[aria-pressed="true"]');
    if (rail && selected) rail.scrollLeft += selected.getBoundingClientRect().left - rail.getBoundingClientRect().left - (rail.clientWidth - selected.clientWidth) / 2;
  }, [date]);
  const change = (values: Record<string, string>) => {
    if (values.scope === 'top' || values.scope === 'all' || values.scope === 'epl') editCompetitions(scopeFields(values.scope));
    if ('highlight' in values) editCompetitions({highlightEnglishEuropeanClubs: values.highlight === '1'});
    if ("scope" in values || "comps" in values || "date" in values) setUndoView(null);
    setParams((current) => {
      const next = new URLSearchParams(current);
      for (const [key, value] of Object.entries(values)) {
        if (value) next.set(key, value);
        else next.delete(key);
      }
      return next;
    }, { state: location.state?.matchGuideReturn ? { matchGuideReturn: location.state.matchGuideReturn } : null });
  };
  const relevant = useMemo(
    () =>
      (payload?.matches || []).filter((match) => {
        if (competition && match.league !== competition && !competitionAliases.includes(match.league)) return false;
        const legacyComps = params.get("comps")?.split(",");
        if (legacyComps && !legacyComps.includes(match.league)) return false;
        if (mode === "results" && !isMatchFinished(match) && !isMatchAbandoned(match)) return false;
        if (tv && (isMatchFinished(match) || isMatchAbandoned(match))) return false;
        return true;
      }),
    [payload, competition, competitionAliases, scope, mode, tv, preferences, params],
  );
  const matches = useMemo(
    () =>
      relevant.filter((match) => {
        if (filter === "tv" && !ukChannels(match.tvChannels).length)
          return false;
        return matchesSearchQuery(match, query);
      }),
    [relevant, filter, query],
  );
  const [undoView, setUndoView] = useState<{ date: string; mode: MatchesMode; tv: boolean; scope: string; comps: string; query: string } | null>(null);
  const undoAvailable = undoView && undoView.date === date && undoView.mode === mode && undoView.tv === tv && scope === "all" && !params.get("comps") && !query && !competition;
  useEffect(() => {
    setUndoView(null);
  }, [date, mode, tv, competition]);
  const showAllDayMatches = () => {
    change({ scope: "all", comps: "" });
    setUndoView({ date, mode, tv, scope, comps: params.get("comps") || "", query });
    setQuery("");
    const allDay = cachedDay(date);
    if (allDay && !allDay.hasMore) setData({ key: `${date}:false`, value: allDay });
  };
  useEffect(() => {
    if (location.state?.restoredMatchView) {
      setQuery(location.state.restoredMatchQuery || "");
      setUndoView(location.state.restoredMatchView.undoView || null);
    }
  }, [location.state?.restoredMatchView]);
  const tvReturn = tv ? location.state?.matchGuideReturn : null;
  const openDayTVGuide = () => {
    setQuery("");
    const previous = new URLSearchParams(params);
    previous.set("date", date);
    navigate(`/tv?date=${date}&scope=all`, { state: {
      matchGuideReturn: { url: `${location.pathname}?${previous}`, query, undoView }
    } });
  };
  useEffect(() => {
    if (location.state?.keyboardReturn) {
      setQuery(location.state.restoredMatchQuery || "");
      setSearchOpen(Boolean(location.state.restoredMatchQuery) || Boolean(location.state.keyboardSearch));
      if (location.state.keyboardSearch) searchInput.current?.focus();
    }
  }, [location.key]);
  useMatchKeyboard({
    date, scope, query,
    openSearch: () => { setSearchOpen(true); searchInput.current?.focus(); },
    changeDate: step => {
      const nextDate = moveDate(date, step);
      if ((tv && nextDate < today) || (mode === "results" && nextDate > latestResultDate)) return false;
      change({ date: nextDate });
      return true;
    },
    setScope: competition ? undefined : next => change({ scope: next, comps: "" }),
    toggleDetails: detailsAvailable ? () => change({ details: showDetails ? "0" : "1" }) : undefined,
    openTV: () => {
      if (date < today) navigate(`/tv?date=${today}&scope=all`);
      else openDayTVGuide();
    },
  });
  const isEnglishEuropean = useEnglishEuropeanMatcher(useMemo(() => relevant.some(match => isEuropeanClubCompetition(match.league)), [relevant]));
  // Ignores the search box so the toggle stays put while typing.
  const highlightAvailable = useMemo(() => {
    if (!isEnglishEuropean) return false;
    const listed = filter === "tv" ? relevant.filter(match => ukChannels(match.tvChannels).length) : relevant;
    const highlightedCount = listed.filter(isEnglishEuropean).length;
    return highlightedCount > 0 && highlightedCount < listed.length;
  }, [relevant, filter, isEnglishEuropean]);
  const [allCompetitionCount, setAllCompetitionCount] = useState<{ key: string; count: number; tvCount: number } | null>(null);
  const emptyCountKey = `${date}:${mode}:${tv}`;
  useEffect(() => {
    if (!payload || error || competition) return;
    let active = true;
    setAllCompetitionCount(null);
    void (async () => {
      let day = await loadDay(date);
      while (active && day.hasMore) day = await loadDay(date, false, false, day.page + 1);
      const count = day.matches.filter(match => {
        const finished = isMatchFinished(match) || isMatchAbandoned(match);
        if (mode === "results" && !finished) return false;
        if (tv && (finished || !ukChannels(match.tvChannels).length)) return false;
        return true;
      }).length;
      const tvCount = day.matches.filter(match => !isMatchFinished(match) && !isMatchAbandoned(match) && ukChannels(match.tvChannels).length > 0).length;
      if (active) setAllCompetitionCount({ key: emptyCountKey, count, tvCount });
    })().catch(() => { /* Do not offer a filter override without verified extra matches. */ });
    return () => { active = false; };
  }, [payload, matches.length, error, emptyCountKey, date, mode, tv, competition, scope, params.get("comps"), query]);
  const availableCount = allCompetitionCount?.key === emptyCountKey ? allCompetitionCount.count : undefined;
  const availableTVCount = allCompetitionCount?.key === emptyCountKey ? allCompetitionCount.tvCount : undefined;
  const noMoreTVToday = tv && date === today && availableCount === 0;
  const nextDateKey = JSON.stringify([date, mode, dayScope, tv, competition, competitionAliases, query, params.get("comps")]);
  const [nextDate, setNextDate] = useState<{ key: string; date: string } | null>(null);
  useEffect(() => {
    if (!payload || matches.length || error || (mode === "results" && date >= latestResultDate)) return;
    let active = true;
    const names = competition ? [...new Set([competition, ...competitionAliases])] : [];
    void nextMatchDate(names, date, mode === "results" ? latestResultDate : '9999-12-31', mode === "results",
      { scope: dayScope, tv, query, leagues: params.get("comps")?.split(",") }, () => active)
      .then(found => { if (active) setNextDate(found ? { key: nextDateKey, date: found } : null); })
      .catch(() => { if (active) setNextDate(null); });
    return () => { active = false; };
  }, [nextDateKey, Boolean(payload), matches.length, error, latestResultDate]);
  const jumpDate = nextDate?.key === nextDateKey ? nextDate.date : undefined;

  const groups = useMemo(() => {
    const groups = new Map<string, Match[]>();
    for (const match of matches)
      groups.set(match.league, [...(groups.get(match.league) || []), match]);
    return [...groups]
      .sort(
        (a, b) =>
          (b[1][0].competitionWeight || 0) - (a[1][0].competitionWeight || 0) ||
          a[0].localeCompare(b[0]),
      )
      .map(
        ([league, games]) =>
          [
            league,
            [...games].sort((a, b) =>
              preferences.matchGroupSortOrder === "alphabetical"
                ? a.homeTeam.localeCompare(b.homeTeam)
                : (preferences.matchGroupSortOrder !== "teamScore"
                    ? a.time.localeCompare(b.time)
                    : 0) ||
                  (rating &&
                  preferences.matchGroupSortOrder
                    .toLowerCase()
                    .includes("teamscore")
                    ? rating(b.homeTeam, b.homeTeamId) +
                      rating(b.awayTeam, b.awayTeamId) -
                      rating(a.homeTeam, a.homeTeamId) -
                      rating(a.awayTeam, a.awayTeamId)
                    : 0) ||
                  a.homeTeam.localeCompare(b.homeTeam),
            ),
          ] as const,
      );
  }, [matches, preferences.matchGroupSortOrder, rating]);
  const selectedTVMatches = rankedTVMatches(relevant);
  const guideKey = `${date}:${dayScope}:${params.get("comps") || ""}`;
  const [futureTV, setFutureTV] = useState<{
    key: string;
    status: "loading" | "found" | "empty" | "error";
    day?: { date: string; matches: Match[] };
  } | null>(null);
  useEffect(() => {
    if (!tv || !payload || selectedTVMatches.length || competition || mode === "results") return;
    let active = true;
    const included = params.get("comps")?.split(",");
    setFutureTV({ key: guideKey, status: "loading" });
    void nextTVGuideDay(date, payload, dayScope, match => !included || included.includes(match.league), 14, () => active)
      .then(day => {
        if (active) setFutureTV({ key: guideKey, status: day ? "found" : "empty", day: day || undefined });
      })
      .catch(() => {
        if (active) setFutureTV({ key: guideKey, status: "error" });
      });
    return () => { active = false; };
  }, [guideKey, Boolean(payload), selectedTVMatches.length, competition, mode, tv]);
  const fallback = futureTV?.key === guideKey && !selectedTVMatches.length ? futureTV : null;
  const guideMatches = selectedTVMatches.length ? selectedTVMatches : fallback?.day?.matches || [];
  const guideDate = selectedTVMatches.length ? date : fallback?.day?.date || date;
  const tvMatches = guideMatches.slice(0, 3);
  const otherTVMatches = guideMatches.length - tvMatches.length;
  const guideCountIncomplete = Boolean(selectedTVMatches.length && payload?.hasMore);
  const guideDayLabel = guideDate === today ? "today" : guideDate === moveDate(today, 1) ? "tomorrow" : `on ${dateLabel(guideDate, true)}`;
  const loading = !payload && !error;
  return (
    <>
      {!competition && (
        <PageMeta
          title={
            tv
              ? "Football on UK TV"
              : mode === "results"
                ? "Football results"
                : "Live scores & fixtures"
          }
          description="Today’s football scores, fixtures and UK TV channels. Find your match and where to watch with Top Scores."
        />
      )}
      {!competition && (
        <header className="football-heading compact-heading">
          <StadiumBackdrop ready={Boolean(payload)} homes={mode === "fixtures" && !tv ? relevant.map(match => ({ name: match.homeTeam, id: match.homeTeamId })) : undefined} />
          <h1>
            {tv
              ? "Football on TV"
              : mode === "results"
                ? "Results"
                : "Scores & fixtures"}
          </h1>
        </header>
      )}
      <div
        className={`scores-layout${mode === "results" ? " results-layout" : ""}${!tv ? " scores-layout-full" : ""}`}
      >
        <section
          className={`scores-primary${mode === "fixtures" && !tv ? " fixtures-with-side-tv" : ""}`}
          aria-label={
            competition ? `${competition} matches` : "Football matches"
          }
        >
          <div className="date-navigator">
            <button
              aria-label="Previous day"
              disabled={tv && date <= today}
              onClick={() => change({ date: moveDate(date, -1) })}
            >
              ←
            </button>
            <div ref={dateRail} className="date-shortcuts" aria-label="Match dates">
              {Array.from({ length: 31 }, (_, index) => index - 15).map((offset) => {
                const day = moveDate(date, offset);
                if ((tv && day < today) || (mode === "results" && day > latestResultDate)) return null;
                const [year, month, dayOfMonth] = day.split("-").map(Number);
                const instant = new Date(year, month - 1, dayOfMonth);
                return (
                  <button
                    key={day}
                    disabled={Boolean(competition && (!dateCountsReady || !dateCounts[day]))}
                    className={`date-offset-${Math.abs(offset)}`}
                    aria-label={`${dateLabel(day)}${dateCounts[day] ? `, ${dateCounts[day]} ${dateCounts[day] === 1 ? "match" : "matches"}${liveDates[day] ? ", live match in progress" : finishedDates[day] ? ", all matches finished" : ""}` : ""}`}
                    aria-pressed={day === date}
                    onClick={() => change({ date: day })}
                  >
                    <span>
                      {day === today
                        ? "Today"
                        : instant.toLocaleDateString(undefined, {
                            weekday: "short",
                          })}
                    </span>
                    <span>
                      {instant.toLocaleDateString(undefined, {
                        month: "short",
                        day: "numeric",
                      })}
                    </span>
                    {dateCounts[day] > 0 && <span className={`date-count${liveDates[day] ? " is-live" : finishedDates[day] ? " is-finished" : ""}`} aria-hidden="true" />}
                  </button>
                );
              })}
            </div>
            <button
              aria-label="Next day"
              disabled={mode === "results" && date >= latestResultDate}
              onClick={() => change({ date: moveDate(date, 1) })}
            >
              →
            </button>
            <label className="date-picker">
              <span className="sr-only">Choose a date</span>
              <input
                aria-label="Choose a date"
                type="date"
                min={tv ? today : undefined}
                max={mode === "results" ? latestResultDate : undefined}
                value={date}
                onChange={(e) => {
                  if (validDate(e.target.value) && (!tv || e.target.value >= today) && (mode !== "results" || e.target.value <= latestResultDate))
                    change({ date: e.target.value });
                }}
              />
            </label>
          </div>
          <div className="match-search-row">
            <button
              ref={searchToggle}
              className="search-toggle"
              aria-label="Search matches"
              aria-expanded={searchOpen}
              onClick={() => {
                setSearchOpen((v) => !v);
                setQuery("");
              }}
            >
              ⌕ <span>Search</span> <KeyHint>/</KeyHint>
            </button>
            {searchOpen && (
              <label className="match-search-field">
                <span aria-hidden="true">⌕</span>
                <input
                  ref={searchInput}
                  type="search"
                  aria-label="Search teams or competitions"
                  placeholder="Find a team or competition"
                  autoFocus
                  value={query}
                  onChange={(e) => setQuery(e.target.value)}
                />
              </label>
            )}
            {!competition && (
              <div className="scope-toggles" role="group" aria-label="Competition scope">
                {[["all", "All competitions"], ["top", "Top teams"], ["epl", "Premier League teams"]].map(([value, label]) => <button key={value} aria-pressed={scope === value} onClick={() => change({ scope: value, comps: "" })}>{value === 'top' && <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" aria-hidden="true"><path d="M7 3h10v5a5 5 0 0 1-10 0V3Zm0 2H3v3a4 4 0 0 0 5 4m9-7h4v3a4 4 0 0 1-5 4M12 13v6m-5 2h10m-8-2h6" /></svg>}{value === 'epl' && <img src="/competition-logos/FantasyPremierLeagueLion.webp" width="22" height="22" alt="" />}<span>{label}</span><KeyHint>{value === "all" ? "A" : value === "top" ? "O" : "P"}</KeyHint></button>)}
              </div>
            )}
            {highlightAvailable && <label className="match-details-toggle"><input type="checkbox" checked={highlightEnglish} onChange={event => change({ highlight: event.target.checked ? "1" : "0" })} />Highlight English clubs in Europe</label>}
            {detailsAvailable && <label className="match-details-toggle"><input type="checkbox" checked={showDetails} onChange={event => change({ details: event.target.checked ? "1" : "0" })} />Show details<KeyHint>D</KeyHint></label>}
          </div>
          <div className="match-keyboard-guide" aria-hidden="true"><KeyHint>← →</KeyHint> dates <span>·</span> <KeyHint>↑ ↓</KeyHint> matches <span>·</span> <KeyHint>Enter</KeyHint> open</div>
          <div className="fixture-date-heading">
            <h2>{dateLabel(date)}</h2>
            <span>
              {loading ? "Finding matches…" : `${matches.length} matches`}
            </span>
          </div>
          {error && (
            <div className="refresh-notice" role="status">
              {payload
                ? "Unable to refresh. Showing saved scores."
                : "We couldn’t load these matches."}{" "}
              <button onClick={() => setRefresh((v) => v + 1)}>
                Try again
              </button>
            </div>
          )}
          {loading ? (
            <div
              className="fixture-skeleton"
              role="status"
              aria-label="Loading matches"
            >
              {[0, 1, 2, 3].map((i) => (
                <div key={i}>
                  <span />
                  <span />
                </div>
              ))}
            </div>
          ) : groups.length ? (
            groups.map(([league, games]) => {
              const logo = competitionLogo(games[0].leagueId ?? "", league);
              return (
                <section className="fixture-competition" key={league}>
                  <div className="competition-heading">
                    <Link to={competitionPath(league)}>
                      {logo ? (
                        <img className="competition-logo" src={logo} alt="" width="26" height="26" loading="lazy" />
                      ) : (
                        <span className="competition-mark" aria-hidden="true">
                          {league
                            .replace(/^UEFA /, "")
                            .split(" ")
                            .slice(0, 2)
                            .map((w) => w[0])
                            .join("")}
                        </span>
                      )}
                      <h3>{league}</h3>
                      <span aria-hidden="true">↗</span>
                    </Link>
                    <span>{games.length}</span>
                  </div>
                  {games.map((match) => (
                    <FixtureRow
                      match={match}
                      key={match.id}
                      showBroadcast={mode !== "results"}
                      showRating={tv}
                      compactTV={mode === "fixtures" && !tv}
                      showDetails={showDetails}
                      highlighted={highlightAvailable && highlightEnglish && isEnglishEuropean?.(match)}
                    />
                  ))}
                </section>
              );
            })
          ) : (
            !error && (
              <div className="football-empty">
                {noMoreTVToday ? (
                  <svg className="empty-tv" viewBox="0 0 160 120" fill="none" aria-hidden="true">
                    <rect x="12" y="10" width="136" height="86" rx="9" fill="var(--surface)" stroke="currentColor" strokeWidth="3" />
                    <rect x="21" y="19" width="118" height="62" rx="3" fill="#060b10" stroke="currentColor" strokeOpacity="0.3" />
                    <circle cx="80" cy="89" r="2" fill="currentColor" />
                    <path d="M65 97l-7 14m37-14 7 14M49 112h62" stroke="currentColor" strokeWidth="3" strokeLinecap="round" />
                  </svg>
                ) : <span aria-hidden="true">◷</span>}
                <h3>
                  {noMoreTVToday
                      ? "No more matches on TV today"
                      : query
                      ? "No matches found"
                      : filter === "tv"
                        ? "No UK broadcasts listed"
                        : "A quiet day for football"}
                </h3>
                <p>
                  {noMoreTVToday
                    ? "Choose another day to see what’s on TV."
                    : query
                    ? "Try another team or channel, or widen your filters."
                    : "Choose another day or explore all competitions."}
                </p>
                <div className="empty-match-actions">
                {competition && !noMoreTVToday && <button
                  onClick={() => {
                    setQuery("");
                    if (competition) {
                      navigate(`${mode === "results" ? "/results" : tv ? "/tv" : "/"}?date=${date}&scope=all`);
                    } else {
                      change({ scope: "all", comps: "" });
                    }
                  }}
                >
                  {availableCount === undefined ? "Show matches across all competitions" : `Show ${availableCount} ${availableCount === 1 ? "match" : "matches"} across all competitions`}
                </button>}
                {jumpDate && <>
                  {competition && !noMoreTVToday && <span className="empty-action-separator">or</span>}
                  <button onClick={() => change({ date: jumpDate })}>Jump to next matchdate ({nextMatchDateLabel(jumpDate, today)})</button>
                </>}
                </div>
              </div>
            )
          )}
          {payload?.hasMore && (
            <button
              className="load-more"
              disabled={busy}
              onClick={async () => {
                setBusy(true);
                try {
                  const value = await loadDay(
                    date,
                    dayScope,
                    true,
                    payload.page + 1,
                  );
                  setData({ key, value });
                } catch {
                  setError("Unable to load more matches.");
                } finally {
                  setBusy(false);
                }
              }}
            >
              {busy ? "Loading…" : "Load more matches"}
            </button>
          )}
          {!competition && tv && availableCount !== undefined && availableCount > matches.length && <div className="day-match-actions">
            <button className="show-all-day-matches" onClick={showAllDayMatches}>Show all matches for this day</button>
          </div>}
          {!competition && !tv && payload && <div className="day-match-actions">
            <button className="show-all-day-matches" disabled={availableCount === undefined || availableCount <= matches.length}
              onClick={showAllDayMatches}>
              {availableCount === undefined ? "Checking other matches…" : availableCount <= matches.length
                ? date === today ? "No other matches today" : "No other matches this day"
                : date === today ? "Show all today's matches" : "Show all matches for this day"}
            </button>
            <button disabled={availableTVCount === undefined || availableTVCount === 0 || date < today}
              onClick={openDayTVGuide} data-key-hint="V">
              {availableTVCount === undefined ? "Checking TV listings…" : availableTVCount === 0 || date < today
                ? date === today ? "No matches on TV today" : "No matches on TV this day"
                : "Show TV guide"}
            </button>
          </div>}
          {tvReturn && <button className="undo-match-view" aria-label="Return to previous match view" title="Return to previous view"
            onClick={() => navigate(tvReturn.url, { state: { restoredMatchQuery: tvReturn.query, restoredMatchView: { undoView: tvReturn.undoView } } })}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><path d="M9 5 4 10l5 5M4 10h10a6 6 0 0 1 0 12" /></svg>
          </button>}
          {undoAvailable && <button
            className="undo-match-view"
            aria-label="Undo show all matches"
            title="Return to previous view"
            onClick={() => {
              setQuery(undoView.query);
              change({ scope: undoView.scope, comps: undoView.comps });
              setUndoView(null);
            }}
          >
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><path d="M9 5 4 10l5 5M4 10h10a6 6 0 0 1 0 12" /></svg>
          </button>}
          {payload?.lastUpdated && (
            <div className="scores-footnote">
              <span>
                Updated{" "}
                {new Intl.DateTimeFormat(undefined, {
                  hour: "2-digit",
                  minute: "2-digit",
                }).format(new Date(payload.lastUpdated))}
              </span>
            </div>
          )}
        </section>
        {tv && !competition && mode !== "results" && (
          <aside className="watch-sidebar" aria-label="UK viewing guide">
            <h2>TV Guide</h2>
            {!selectedTVMatches.length && !loading && !payload?.hasMore && fallback?.day?.date !== date && (
              <p className="watch-empty">
                {date === today ? "No more matches on TV today." : `No matches on TV on ${dateLabel(date, true)}.`}
              </p>
            )}
            {fallback?.day && fallback.day.date !== date && (
              <p className="watch-next-date">
                {fallback.day.date === moveDate(today, 1) ? "Tomorrow on TV" : `${dateLabel(fallback.day.date)} on TV`}
              </p>
            )}
            {tvMatches.map((match) => (
              <div className="watch-pick" key={match.id}>
                <Link className="watch-pick-details" to={matchPath(match)} state={{ match }}>
                <span className="watch-time">
                  {displayTime(match.time)}
                </span>
                <strong>
                  {match.homeTeam}
                  <small>v</small>
                  {match.awayTeam}
                </strong>
                <WatchabilityRating match={match} />
                </Link>
                <BroadcastChannels channels={ukChannels(match.tvChannels)} matchLabel={`${match.homeTeam} v ${match.awayTeam}`} />
              </div>
            ))}
            {!tvMatches.length && (
              <p className="watch-empty">
                {loading
                  ? "Finding broadcasts…"
                  : fallback?.status === "error"
                      ? "Unable to load upcoming TV listings."
                      : fallback?.status === "empty"
                        ? "No UK broadcasts found in the next 14 days."
                        : "Finding the next matches on TV…"}
              </p>
            )}
            <Link className="text-link" to={`/tv?date=${guideDate}`}>
              <span>
                Full TV Guide
                {!loading && (
                  <small className="guide-more-count">
                    {otherTVMatches > 0
                      ? `${otherTVMatches}${guideCountIncomplete ? "+" : ""} more ${otherTVMatches === 1 && !guideCountIncomplete ? "match" : "matches"} on TV ${guideDayLabel}`
                      : tvMatches.length
                        ? guideCountIncomplete
                          ? `More matches on TV may be listed ${guideDayLabel}`
                          : `See all matches on TV ${guideDayLabel}`
                        : "Browse TV listings"}
                  </small>
                )}
              </span>
              <span aria-hidden="true">→</span>
            </Link>
          </aside>
        )}
      </div>
    </>
  );
}
