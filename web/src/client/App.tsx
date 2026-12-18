import { Navigate, useMatch, useLocation, Route, Routes } from "react-router-dom";
import { lazy, Suspense, useEffect, useState, type ComponentType } from "react";
import { useFantasyPreferences } from "./fantasySync";
import { AccountPage, useAccountCompetitions } from "./account";
import { KeyboardNavigation } from "./keyboard";
import { AppShell } from "./components/AppShell";
import { MatchesScreen } from "./components/MatchesScreen";
const TablesScreen = lazy(() =>
  import("./components/TablesScreen").then((module) => ({
    default: module.TablesScreen,
  })),
);
const ScoutScreen = lazy(() => import("./components/ScoutScreen"));
const FantasyScreen = lazy(() => import("./components/FantasyScreen"));
const MatchPage = lazy(() => import("./components/MatchPage"));
const CompetitionPage = lazy(() => import("./components/CompetitionPage"));

const TeamPage = lazy(() => import("./components/TeamPage"));

interface Pages {
  ScoutScreen: ComponentType<{ sync: ReturnType<typeof useFantasyPreferences>; active: boolean }>;
  FantasyScreen: ComponentType<{ sync: ReturnType<typeof useFantasyPreferences> }>;
  TeamPage: ComponentType;
  MatchPage: ComponentType;
  CompetitionPage: ComponentType;
  TablesScreen: ComponentType;
}
const defaultPages = {
  ScoutScreen,
  FantasyScreen,
  TeamPage,
  MatchPage,
  CompetitionPage,
  TablesScreen,
};
function FixturesRedirect() {
  const location = useLocation();
  return <Navigate replace to={`/${location.search}${location.hash}`} />;
}

// Keep one sync session and the current plan alive across FPL navigation.
function FantasyWorkspace({ FantasyScreen, ScoutScreen, sync }: Pick<Pages, "FantasyScreen" | "ScoutScreen"> & { sync: ReturnType<typeof useFantasyPreferences> }) {
  const active = !!useMatch("/fpl/scout");
  const [warm, setWarm] = useState(false);
  useEffect(() => setWarm(true), []);
  return <>
    {!active && <FantasyScreen sync={sync} />}
    <Suspense fallback={active ? <p role="status">Loading Scout…</p> : null}>
      {(active || warm) && <ScoutScreen sync={sync} active={active} />}
    </Suspense>
  </>;
}

export default function App({ pages = defaultPages }: { pages?: Pages }) {
  const { MatchPage, CompetitionPage, TablesScreen, TeamPage } = pages;
  useAccountCompetitions();
  const sync = useFantasyPreferences();
  const fantasy = <FantasyWorkspace sync={sync} FantasyScreen={pages.FantasyScreen} ScoutScreen={pages.ScoutScreen} />;
  return (
    <KeyboardNavigation><AppShell>
      <Suspense
        fallback={
          <div className="football-empty" role="status">
            Loading football…
          </div>
        }
      >
        <Routes>
          <Route path="/" element={<MatchesScreen mode="fixtures" />} />
          <Route path="/fixtures" element={<FixturesRedirect />} />
          <Route path="/results" element={<MatchesScreen mode="results" />} />
          <Route path="/tv" element={<MatchesScreen tv />} />
          <Route path="/teams/:name" element={<TeamPage />} />
          <Route path="/matches/:id" element={<MatchPage />} />
          <Route path="/competitions/:name" element={<CompetitionPage />} />
          <Route path="/fpl" element={fantasy} />
          <Route path="/fpl/scout" element={fantasy} />
          <Route path="/fpl/settings" element={fantasy} />
          <Route path="/account" element={<AccountPage sync={sync} />} />
          <Route path="/tables" element={<TablesScreen />} />
          <Route
            path="*"
            element={
              <div className="football-empty">
                <h1>Page not found</h1>
                <a href="/">Back to football</a>
              </div>
            }
          />
        </Routes>
      </Suspense>
    </AppShell></KeyboardNavigation>
  );
}
