import { EscapeDetails, useEscapeDismiss } from "../escape";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { useInitialSeed } from "../bootstrap";
import { hasScoutForecast } from "../../../server-shared/scoutCoverage.mjs";
import { useForecast } from "../scoutCache";
import type { useFantasyPreferences } from "../fantasySync";
import { chipName, fetchFantasy, money } from "../fantasyData";
import {
  allChips,
  base,
  date,
  emptyLocks,
  pct,
  positions,
  replacePlayer,
  signed,
  toggle,
  type History,
  type ExpertTotals,
  type Manager,
  type Pick,
  type Plan,
  type Player,
  type Share,
  type Snapshot,
  type Team,
} from "../scout";
import { PageMeta } from "./PageMeta";
import { SquadPitch, PitchCard, PlayerPanel } from "./FantasyScreen";
import "../scout.css";
function playLabel(p: number) {
  return p >= 0.95
    ? "Almost certain to play"
    : p >= 0.8
      ? "Very likely to play"
      : p >= 0.6
        ? "Likely to play"
        : p >= 0.4
          ? "May play"
          : p > 0
            ? "Unlikely to play"
            : "Not expected to play";
}

function useRead<T>(path: string | null, refresh: number | string) {
  const [state, set] = useState<{ path: string | null; data?: T; error?: string }>({ path });
  useEffect(() => {
    if (!path) {
      set({ path });
      return;
    }
    const c = new AbortController();
    fetchFantasy<T>(path, c.signal).then(
      (data) => {
        if (!c.signal.aborted) {
          set({ path, data });
        }
      },
      (e) => {
        if (!c.signal.aborted)
          set((prev) => ({
            path,
            // Keep an unexpired share through network loss, but clear it on a server refusal.
            data:
              prev.path === path && (!path.includes("fpl-sync") || e instanceof TypeError)
                ? prev.data
                : undefined,
            error: e.message,
          }));
      },
    );
    return () => c.abort();
  }, [path, refresh]);
  return state.path === path ? state : { path };
}
function Modal({ title, close, children }: { title: string; close: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current!;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog className="sc-dialog" ref={ref} aria-label={title} onCancel={close}>
      <header>
        <h2>{title}</h2>
        <button onClick={close}>Close</button>
      </header>
      {children}
    </dialog>
  );
}
function Search({ players, choose }: { players: Player[]; choose: (id: number) => void }) {
  const [q, set] = useState("");
  const list = players
    .filter((p) => (p.full + " " + p.name + " " + p.club).toLowerCase().includes(q.toLowerCase()))
    .sort((a, b) => b.weekly[0].points - a.weekly[0].points);
  return (
    <>
      <input
        type="search"
        placeholder="Find a player or club"
        aria-label="Find a player or club"
        value={q}
        onChange={(e) => set(e.target.value)}
      />
      <div className="sc-search">
        {list.map((p) => (
          <button key={p.id} onClick={() => choose(p.id)}>
            {p.full} · {p.club} · {positions[p.pos]} · {money(p.price)} · {p.weekly[0].points.toFixed(1)}
          </button>
        ))}
      </div>
    </>
  );
}
function Money({
  label,
  value,
  onChange,
}: {
  label: string;
  value?: number | null;
  onChange: (n: number | null) => void;
}) {
  return (
    <label>
      {label}{" "}
      <input
        type="number"
        inputMode="decimal"
        min="0"
        step=".1"
        placeholder="£m"
        defaultValue={value == null ? "" : value / 10}
        onChange={(e) => onChange(e.target.value === "" ? null : Math.round(+e.target.value * 10))}
      />
    </label>
  );
}
function Editor({ initial, players, save }: { initial: Team; players: Player[]; save: (t: Team) => void }) {
  const [team, set] = useState(initial),
    [slot, select] = useState<number>();
  const change = (fields: Partial<Team>) => set({ ...team, ...fields });
  const name = (id: number) => players.find((p) => p.id === id)?.name || "Choose player";
  return (
    <>
      <p>
        Enter the upcoming squad. When no team is linked, this editor starts with the standard Scout picks.
        Select a player to replace them or swap two slots. Put the reserve keeper first. Use the selling
        prices shown on FPL’s Transfers page.
      </p>
      <div className="sc-controls">
        <Money label="Bank (£m)" value={team.bank} onChange={(bank) => change({ bank })} />
        {(["free", "used", "spent"] as const).map((k) => (
          <label key={k}>
            {{ free: "Free transfers left", used: "Transfers made", spent: "Points already deducted" }[k]}{" "}
            <input
              type="number"
              min="0"
              max={k === "free" ? 5 : undefined}
              value={team[k] ?? ""}
              onChange={(e) => change({ [k]: e.target.value === "" ? null : +e.target.value })}
            />
          </label>
        ))}
      </div>
      {team.ids.map((id, i) => (
        <div key={i}>
          <div className="sc-edit">
            <button onClick={() => select(slot === i ? undefined : i)}>
              {i < 11 ? i + 1 : i === 11 ? "GK" : "Sub " + (i - 11)} · {name(id)}
            </button>
            <Money
              key={id}
              label="Sell"
              value={team.sell[id]}
              onChange={(v) => {
                const sell = { ...team.sell };
                if (v == null) delete sell[id];
                else sell[id] = v;
                change({ sell });
              }}
            />
          </div>
          {slot === i && (
            <Search
              players={players}
              choose={(next) => {
                set(replacePlayer(team, i, next));
                select(undefined);
              }}
            />
          )}
        </div>
      ))}
      <div className="sc-controls">
        {(["captain", "vice"] as const).map((k) => (
          <label key={k}>
            {k === "captain" ? "Captain" : "Vice-captain"}{" "}
            <select value={team[k]} onChange={(e) => change({ [k]: +e.target.value })}>
              {team.ids.slice(0, 11).map((id) => (
                <option key={id} value={id}>
                  {name(id)}
                </option>
              ))}
            </select>
          </label>
        ))}
      </div>
      <h3>Available chips</h3>
      {allChips.map((c) => (
        <label key={c}>
          <input
            type="checkbox"
            checked={team.chips.includes(c)}
            onChange={() => change({ chips: toggle(team.chips, c) })}
          />
          {chipName(c)}{" "}
        </label>
      ))}
      <p>
        <label>
          Active chip{" "}
          <select value={team.active || ""} onChange={(e) => change({ active: e.target.value })}>
            <option value="">None</option>
            {allChips.map((c) => (
              <option key={c} value={c}>
                {chipName(c)}
              </option>
            ))}
          </select>
        </label>
      </p>
      <label>
        <input
          type="checkbox"
          checked={!!team.previousFreeHit}
          onChange={() => change({ previousFreeHit: !team.previousFreeHit })}
        />{" "}
        Played Free Hit last week
      </label>
      <p>
        <button onClick={() => save(team)}>Use this squad</button>
      </p>
    </>
  );
}
function Pitch({
  data,
  pick,
  open,
  week = 0,
  table,
  set,
  label,
}: {
  data: Snapshot;
  pick: Pick;
  open: (id: number) => void;
  week?: number;
  table: boolean;
  set: (value: boolean) => void;
  label: string;
}) {
  const players = new Map(data.players.map((p) => [p.id, p])),
    result = data.result;
  const rows = [1, 2, 3, 4]
    .map((pos) => pick.ids.slice(0, 11).filter((id) => players.get(id)?.pos === pos))
    .concat([pick.ids.slice(11)]);
  const cards = rows.map((ids, i) =>
    ids.map((id, j) => {
      const p = players.get(id);
      if (!p) return null;
      const move = pick.moves?.find((m) => m.in === id);
      const role = id === pick.captain ? "C" : id === pick.vice ? "V" : undefined;
      const fixtures = p.details.filter((f) => f.gw === data.weeks[week]);
      const detail = fixtures.map((f) => f.opponent).join(" · ") || "No fixture";
      const points = p.weekly[week].points.toFixed(1);
      const score =
        points + (result ? " → " + result.actual[id] + (result.used.includes(id) ? " ✓" : "") : "");
      const label = [
        p.full,
        move && "Transferred in for " + players.get(move.out)?.name,
        p.club,
        role === "C" ? "Captain" : role ? "Vice captain" : "",
        i === 4 ? "Bench " + (j || "GK") : "",
        detail,
        points + " projected points",
        result && result.actual[id] + " actual",
        !p.available && "Unavailable",
      ]
        .filter(Boolean)
        .join(", ");
      const badge = move && (
        <em className="sc-in-badge" title={"Replaces " + players.get(move.out)?.name}>
          ↑ IN
        </em>
      );
      const className = "sc-player" + (move ? " sc-incoming" : "");
      if (table)
        return (
          <button key={id} className={className} onClick={() => open(id)} aria-label={label}>
            {badge}
            <strong>
              {p.full}
              {!p.available ? " ⚠" : ""}
            </strong>
            <b>{role || (i === 4 ? j || "GK" : "")}</b>
            <small>{detail}</small>
            <span>{score}</span>
          </button>
        );
      return (
        <PitchCard
          key={id}
          player={{ code: p.code, web_name: p.name }}
          onClick={() => open(id)}
          label={label}
          className={className}
          role={role}
          warning={!p.available ? "Availability concern" : undefined}
          detail={detail}
          difficulty={fixtures[0]?.difficulty}
          score={score}
          events={badge}
        />
      );
    }),
  );
  return (
    <>
      <div className="fpl-pitch-controls">
        <div className="fpl-view-switch">
          <button aria-pressed={!table} onClick={() => set(false)}>
            Pitch
          </button>
          <button aria-pressed={table} onClick={() => set(true)}>
            Table
          </button>
        </div>
        <strong>
          {label} · {pick.formation}
          {table && " · " + pick.points.toFixed(1) + " projected points · " + money(pick.cost)}
        </strong>
      </div>
      {table ? (
        <div className="sc-table">
          {cards.map((row, i) => (
            <div key={i} className={i === 4 ? "sc-bench" : "sc-row"}>
              {row}
            </div>
          ))}
        </div>
      ) : (
        <SquadPitch
          rows={cards}
          pointsLabel="Projected points"
          points={pick.points.toFixed(1)}
          value={money(pick.cost)}
        />
      )}
    </>
  );
}
function ScoreBreakdown({ pick }: { pick: Pick }) {
  return (
    <>
      <dl className="sc-breakdown">
        <dt>Extra captain points</dt>
        <dd>{pick.captainPoints.toFixed(1)}</dd>
        <dt>Expected bench points</dt>
        <dd>{pick.benchPoints.toFixed(1)}</dd>
        <dt>Transfer deductions</dt>
        <dd>{pick.hit ?? 0}</dd>
      </dl>
      <small>
        Individual projections exclude captain multipliers. The total accounts for automatic substitutions and
        vice-captain cover.
        {pick.proven === false && " Scout used the best squad found within the search time."}
      </small>
    </>
  );
}
function ExpertScores({ totals, weekly }: { totals?: ExpertTotals; weekly?: History["experts"] }) {
  return (
    <span className="sc-experts">
      {(["FFScout", "PL"] as const).map((key) => {
        const total = totals?.[key], week = weekly?.[key], score = total ?? week;
        return (
          <span className="sc-expert" key={key}>
            <span>
              <strong>{key === "FFScout" ? "Fantasy Football Scout" : "Premier League Scout"}</strong>
              {total && <small>{total.weeks} shared {total.weeks === 1 ? "week" : "weeks"}
                {total.retrospective > 0 && ` · ${total.retrospective} captured after deadline`}</small>}
              {week?.retrospective && <small>Captured after deadline</small>}
            </span>
            {score?.scout != null && score.expert != null ? (
              <span className="sc-expert-points">
                <span>Top Scores <b>{score.scout}</b></span>
                <span>Expert <b>{score.expert}</b></span>
              </span>
            ) : <small>{week ? "Awaiting final points" : totals ? "No shared results yet" : "No selection recorded"}</small>}
          </span>
        );
      })}
    </span>
  );
}

function Performance({
  rows,
  totals,
  scores,
  open,
}: {
  rows: History[];
  totals?: ExpertTotals;
  scores: Record<number, number>;
  open: (r: History) => void;
}) {
  const done = rows.filter((r) => r.score != null),
    matched = done.filter((r) => scores[r.gw] != null);
  let total = 0,
    you = 0,
    projected = 0;
  const points = [...done].reverse().map((r) => ({
    gw: r.gw,
    sc: (total += r.score!),
    you: (you += scores[r.gw] ?? 0),
    expected: (projected += r.projected),
  }));
  const scale = Math.max(1, total, you, projected);
  return (
    <section className="sc-history">
      <h2>Scout performance</h2>
      <p>£100m, rebuilt weekly without chips. Your recorded FPL scores include transfer costs and chips.</p>
      {!rows.length && <p>Results will appear after the first recorded deadline.</p>}
      {!!done.length && (
        <>
          <p>
            {done.length} settled · Scout {total} ({(total / done.length).toFixed(1)} per week) · Projected{" "}
            {projected.toFixed(1)} · Mean absolute team error{" "}
            {(done.reduce((s, r) => s + Math.abs(r.score! - r.projected), 0) / done.length).toFixed(1)} ·
            Captain average {(done.reduce((s, r) => s + (r.captainScore || 0), 0) / done.length).toFixed(1)}
          </p>
          {!!matched.length && (
            <p>
              Across {matched.length} shared weeks · You {you} · Scout{" "}
              {matched.reduce((s, r) => s + r.score!, 0)}
            </p>
          )}
          <svg
            viewBox="0 0 320 106"
            role="img"
            aria-label="Cumulative points, starting at zero. Green Scout, purple projected, blue your team when all weeks are available."
          >
            {(["sc", "expected", "you"] as const).map((k, i) =>
              k !== "you" || matched.length === done.length ? (
                <polyline
                  key={k}
                  fill="none"
                  stroke={["#55df9b", "#ceaaff", "#2aa8ff"][i]}
                  strokeWidth="2.5"
                  points={
                    "4,100 " +
                    points
                      .map((p, j) => 4 + (312 * (j + 1)) / points.length + "," + (100 - (94 * p[k]) / scale))
                      .join(" ")
                  }
                />
              ) : null,
            )}
          </svg>
          <small>
            Green · Scout　 Purple · Projected{matched.length === done.length ? "　 Blue · You" : ""}
          </small>
        </>
      )}
      {totals && rows.length > 0 && (
        <section className="sc-expert-season">
          <h3>Expert comparisons</h3>
          <p>Season totals include only weeks with both teams recorded. We count the starting XI without captain bonuses or substitutions.</p>
          <ExpertScores totals={totals} />
        </section>
      )}
      {rows.map((r) => (
        <button className="sc-history-row" key={r.gw} onClick={() => open(r)}>
          GW{r.gw} · Projected {r.projected.toFixed(1)} ·{" "}
          {r.score == null
            ? "Awaiting final points"
            : "Scout " +
              r.score +
              " · Average " +
              r.average +
              " · Captain " +
              r.captainScore +
              " · Mean player error " +
              (r.errors?.scout?.mae?.toFixed(1) ?? "—") +
              (scores[r.gw] != null
                ? " · You " + scores[r.gw] + " (" + signed(r.score - scores[r.gw]) + ")"
                : "")}
          {r.experts && <span className="sc-expert-week"><strong>Starting XI</strong><ExpertScores weekly={r.experts} /></span>}
        </button>
      ))}
    </section>
  );
}
const sections = [
  ["points", "Projected points", "Compare line-ups and scoring"],
  ["transfers", "Transfer planner", "Plan moves and review your budget"],
  ["captain", "Captain and chips", "Compare captains and chip timing"],
  ["settings", "Squad settings", "Edit your team and customise Scout picks"],
] as const;
const tabNames = ["Scout", "Mine", "Best XI", "Transfers"];
export default function ScoutScreen({
  sync,
  active,
}: {
  sync: ReturnType<typeof useFantasyPreferences>;
  active: boolean;
}) {
  const seed = useInitialSeed(),
    manager = sync.preferences.manager;
  const [refresh, setRefresh] = useState(0),
    [archive, viewArchive] = useState<History>(),
    [history, showHistory] = useState(false);
  const latest = useForecast(seed?.scout, refresh),
    old = useRead<Snapshot>(
      archive ? base + "/history/" + archive.gw + "?season=" + archive.season : null,
      refresh,
    );
  const past = useRead<{ rows: History[]; expertTotals?: ExpertTotals }>(history || archive ? base + "/history" : null, refresh);
  const personal = useRead<Manager>(manager ? base + "/manager/" + manager : null, refresh);
  const share = useRead<Share>(
    sync.connected ? "/api/fpl-sync/scout" : null,
    [manager, refresh, active].join("-"),
  );
  const expires = (share.data?.updated || 0) + 6 * 3600000;
  const deadline = Date.parse(latest.data?.deadline || "");
  useEffect(() => {
    const reload = () => {
      if (!document.hidden) setRefresh((v) => v + 1);
    };
    const timer = setInterval(reload, 120000);
    window.addEventListener("focus", reload);
    window.addEventListener("online", reload);
    document.addEventListener("visibilitychange", reload);
    return () => {
      clearInterval(timer);
      window.removeEventListener("focus", reload);
      window.removeEventListener("online", reload);
      document.removeEventListener("visibilitychange", reload);
    };
  }, []);
  useEffect(() => {
    const now = Date.now();
    const next = Math.min(...[deadline, expires].filter((time) => time > now));
    if (next - now > 2147483647) return;
    const timer = setTimeout(() => setRefresh((v) => v + 1), next - now + 1);
    return () => clearTimeout(timer);
  }, [deadline, expires, refresh]);
  useEffect(() => {
    if (!active) {
      viewArchive(undefined);
      showHistory(false);
    }
  }, [active]);
  useEscapeDismiss(active && (history || !!archive), () => {
    showHistory(!!archive);
    viewArchive(undefined);
  });
  const data = archive ? old.data : latest.data;
  const waiting = latest.data && !(latest.data.hasForecast ?? hasScoutForecast(latest.data));
  const shared =
    expires > Date.now() && share.data?.manager === manager && share.data?.gw === latest.data?.weeks[0]
      ? share.data?.team
      : undefined;
  return (
    <div className="fpl-page sc" hidden={!active}>
      {active && (
        <>
          <PageMeta title="FPL Scout" description="Compare projected points and plan your FPL squad." />
          <header className="fpl-heading">
            <div>
              <Link to="/fpl">← FPL</Link>
              <h1>Scout{data ? " · Gameweek " + data.weeks[0] : ""}</h1>
              {data && (
                <p>
                  {archive ? "Locked" : "Deadline"} {date(data.deadline)} UK
                  {(archive || !waiting) && ` · Updated ${date(data.updated)}`}
                </p>
              )}
            </div>
            <div className="sc-controls">
              <button
                onClick={() => {
                  viewArchive(undefined);
                  showHistory(!history && !archive);
                }}
              >
                {history || archive ? "Upcoming picks" : "Performance"}
              </button>
              <button onClick={() => setRefresh((v) => v + 1)}>Refresh</button>
            </div>
          </header>
          {(history || archive) && (
            <Performance
              rows={past.data?.rows || []}
              totals={past.data?.expertTotals}
              scores={personal.data?.scores || {}}
              open={(r) => {
                showHistory(false);
                viewArchive(r);
              }}
            />
          )}
          {(past.error || personal.error || share.error) && (
            <p role="status">{past.error || personal.error || share.error}</p>
          )}
        </>
      )}
      <div hidden={history || !!archive}>
        {latest.error && <p role="alert">{latest.error}</p>}
        {latest.data && Date.parse(latest.data.deadline) <= Date.now() ? (
          <p>Deadline passed. Waiting for the next gameweek.</p>
        ) : latest.data && waiting ? (
          active && !history && !archive && (
            <section className="fpl-update sc-waiting">
              <div className="sc-stands" aria-hidden="true">
                <img src="/scout-stands.webp" width="1056" height="704" alt="" />
              </div>
              <div role="status">
                <h2>The Scout is in the stands</h2>
                <p>Our Scout is watching this week’s matches and taking notes.<br />
                  Check back closer to Gameweek {latest.data.weeks[0]} for the latest picks.</p>
              </div>
              <Link to="/fpl">Back to FPL</Link>
            </section>
          )
        ) : latest.data ? (
          <Board
            key={[manager, latest.data.season, latest.data.weeks[0], !!shared].join("-")}
            data={latest.data}
            active={active}
            archive={false}
            published={personal.data}
            shared={shared}
            share={share.data}
            ready={latest.data !== seed?.scout}
            reload={() => setRefresh((v) => v + 1)}
          />
        ) : (
          !latest.error && <p role="status">Loading Scout…</p>
        )}
      </div>
      {active &&
        archive &&
        (old.data ? (
          <Board
            key={old.data.revision}
            data={old.data}
            archive
            ready
            reload={() => setRefresh((v) => v + 1)}
          />
        ) : (
          <p role="status">{old.error || "Loading selection…"}</p>
        ))}
    </div>
  );
}
function Board({
  active = true,
  data,
  archive,
  published,
  shared,
  share,
  ready,
  reload,
}: {
  data: Snapshot;
  active?: boolean;
  archive: boolean;
  published?: Manager;
  shared?: Team;
  share?: Share;
  ready: boolean;
  reload: () => void;
}) {
  const [table, setTable] = useState(false);
  const [manual, edit] = useState<Team>(),
    [mode, budget] = useState("standard"),
    [horizon, range] = useState(1),
    [hits, allow] = useState(false);
  const [locks, lock] = useState(emptyLocks),
    [view, select] = useState("Scout picks"),
    [dialog, open] = useState<number | "edit" | "search">(),
    [plan, setPlan] = useState<Plan>(),
    [error, setError] = useState(""),
    [waiting, wait] = useState(false),
    [attempt, retry] = useState(0);
  const team = manual || shared || published?.team,
    source = manual
      ? "Manual scenario"
      : shared
        ? "Shared by phone · " + date(share!.updated!)
        : team
          ? "Published GW" + published?.gw + " · Check changes, selling prices and transfers"
          : "";
  const byID = new Map(data.players.map((p) => [p.id, p])),
    player = (id: number) => byID.get(id)!,
    name = (id: number) => player(id)?.name || "Unknown";
  const custom = !!(locks.captain || locks.start.length || locks.locked.length || locks.exclude.length);
  const body = JSON.stringify({ revision: data.revision, team, mode, horizon, hits, ...locks });
  const needs = !!team || custom || mode === "mine";
  useEffect(() => {
    if (archive || !ready || !needs) {
      setPlan(undefined);
      wait(false);
      setError("");
      return;
    }
    const c = new AbortController();
    wait(true);
    setError("");
    const timer = setTimeout(async () => {
      try {
        const r = await fetch(base + "/plan", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body,
          signal: c.signal,
          cache: "no-store",
        });
        const value = await r.json();
        if (c.signal.aborted) return;
        if (!r.ok) {
          if (r.status === 409) reload();
          throw Error(value.error || "Unable to plan.");
        }
        setPlan(value);
      } catch (e) {
        if (!c.signal.aborted) setError((e as Error).message);
      } finally {
        if (!c.signal.aborted) wait(false);
      }
    }, 120);
    return () => {
      clearTimeout(timer);
      c.abort();
    };
  }, [body, archive, ready, needs, attempt]);
  const valid = team && plan?.revision === data.revision && !error ? plan : undefined;
  const scout = archive
    ? data.standard
    : custom || mode === "mine"
      ? plan?.revision === data.revision
        ? plan.picks
        : data.standard
      : data[mode === "unlimited" ? "unlimited" : "standard"];
  const choices: [string, Pick | undefined][] = [
    ["Scout picks", scout],
    ["Your team", valid?.current],
    ["Best existing XI", valid?.best],
    ["Recommended transfers", valid?.plans[0]],
  ];
  const extra: [string, Pick][] = [
    ...(valid?.chips || []).map((c) => [chipName(c.chip), c.pick] as [string, Pick]),
    ...(valid?.plans.slice(1) || []).map((p, i) => ["GW" + data.weeks[i + 1], p] as [string, Pick]),
  ];
  const current = [...choices, ...extra].find(([label, p]) => label === view && p),
    pick = current?.[1] || scout,
    label = current?.[0] || "Scout picks";
  const week = valid?.plans.indexOf(pick) ?? -1;
  const [profile, showProfile] = useState<number>();
  const selected = typeof dialog === "number" ? player(dialog) : undefined;
  const [params, navigate] = useSearchParams();
  const section = archive ? undefined : sections.find(([id]) => id === params.get("view"));
  const page = section?.[0];
  useEscapeDismiss(active && !!page, () => navigate({}), "section");
  const top = useRef<HTMLDivElement>(null);
  const previousPage = useRef(page);
  useEffect(() => {
    if (!active) {
      open(undefined);
      showProfile(undefined);
      return;
    }
    if (previousPage.current === page) return;
    previousPage.current = page;
    top.current?.focus({ preventScroll: true });
    window.scrollTo({ top: 0 });
  }, [page, active]);
  if (!active) return null;
  const reset = () => {
    lock(emptyLocks);
    budget("standard");
    preview("Scout picks");
  };
  const setLocks = (v: typeof locks) => {
    lock(v);
    preview("Scout picks");
    open(undefined);
  };
  const preview = (title: string) => {
    select(title);
    setTable(false);
    if (page) navigate({});
  };
  const moves = (p: Pick) => (
    <>
      {p.moves?.length ? (
        p.moves.map((m) => (
          <p key={m.out}>
            <button onClick={() => open(m.out)}>
              {name(m.out)} {money(m.sale)}
            </button>{" "}
            →{" "}
            <button onClick={() => open(m.in)}>
              {name(m.in)} {money(m.buy)}
            </button>
            <br />
            <small>
              {m.starts ? "Starts" : "Bench"} · {signed(m.playerGain)} individual projected points before
              captaincy and transfer costs
            </small>
          </p>
        ))
      ) : (
        <p>Keep your squad and roll any available transfer.</p>
      )}
      <small>
        {p.free} free · {p.hit || 0} points deducted · {money(p.bank ?? 0)} left
      </small>
    </>
  );
  return (
    <>
      {archive && (
        <>
          <h2>
            Deadline selection · {pick.points.toFixed(1)} projected
            {data.result ? " → " + data.result.score + " actual" : ""}
          </h2>
          <p>
            ✓ Counted towards the final score.{" "}
            {data.result && "Scoring captain · " + name(data.result.captain)}
          </p>
          {data.result && (
            <EscapeDetails>
              <summary>Prediction accuracy</summary>
              {data.players
                .filter((p) => pick.ids.includes(p.id))
                .map((p) => (
                  <p key={p.id}>
                    {p.full} · {p.weekly[0].points.toFixed(1)} projected · {data.result!.actual[p.id]} actual
                  </p>
                ))}
            </EscapeDetails>
          )}
        </>
      )}
      <div ref={top} tabIndex={-1} className="sc-workspace">
        {section && (
          <>
            <Link className="sc-back" to="/fpl/scout">
              ← Back to pitch
            </Link>
            <h2>{section[1]}</h2>
          </>
        )}
        {!archive && (
          <>
            {data.stale && <p>Showing the last available forecast. Check the update time.</p>}
            {[...data.warnings, ...(valid?.warnings || [])].map((w) => (
              <p className="sc-note" key={w}>
                {w}
              </p>
            ))}
            {waiting && <p role="status">Updating recommendations…</p>}
            {error && (
              <p role="alert">
                {error} Showing the last available selection.{" "}
                <button onClick={() => retry((v) => v + 1)}>Retry</button>
              </p>
            )}
          </>
        )}
        {!page && (
          <div className={archive ? "" : "fpl-dashboard sc-grid"}>
            <section className="sc-main" aria-label="Line-up">
              {!archive && (
                <div className="sc-tabs" role="group" aria-label="Choose line-up">
                  {choices.map(([title, option], i) => (
                    <button
                      key={title}
                      aria-pressed={label === title}
                      title={option ? title : "Enter squad details for " + title}
                      aria-label={
                        title +
                        (option
                          ? ", " + option.points.toFixed(1) + " projected points"
                          : ", enter squad details")
                      }
                      disabled={!option && (!ready || waiting)}
                      onClick={() => {
                        select(title);
                        if (!option) open("edit");
                      }}
                    >
                      <span>{tabNames[i]}</span>
                      <strong>{option?.points.toFixed(1) ?? "—"}</strong>
                    </button>
                  ))}
                </div>
              )}

              <Pitch
                label={custom && label === "Scout picks" ? "Custom Scout picks" : label}
                table={table}
                set={setTable}
                data={data}
                pick={pick}
                week={Math.max(0, week)}
                open={open}
              />
              {pick.moves?.map((m) => (
                <p className="sc-change" key={m.in}>
                  ↑ {name(m.in)} in for {name(m.out)}
                </p>
              ))}

              {archive && <ScoreBreakdown pick={pick} />}
            </section>
            {!archive && (
              <nav className="sc-tools" aria-label="Scout tools">
                {sections.map(([id, title, description]) => (
                  <Link key={id} to={"?view=" + id}>
                    <span>
                      {title}
                      <small>{description}</small>
                    </span>
                    <span aria-hidden="true">›</span>
                  </Link>
                ))}
                {!team && (
                  <button disabled={!ready} onClick={() => open("edit")}>
                    Enter squad to compare
                  </button>
                )}
                {team && <small>{source}</small>}
              </nav>
            )}
          </div>
        )}
        {page === "points" && (
          <section className="sc-panel">
            <p>Choose a line-up to see it on the pitch. Differences are relative to your team.</p>
            {choices
              .filter(([title]) => team || title === "Scout picks")
              .map(([title, p]) => (
                <button
                  className="sc-choice"
                  key={title}
                  disabled={!p}
                  aria-pressed={label === title}
                  onClick={() => preview(title)}
                >
                  <span>
                    {title}
                    {p && (
                      <small className="sc-formation">
                        {p.formation} · Captain {name(p.captain)}
                      </small>
                    )}
                  </span>
                  <strong>{p?.points.toFixed(1) || "—"}</strong>
                  <small>
                    {p && valid?.current && title !== "Your team"
                      ? signed(p.points - valid.current.points)
                      : ""}
                  </small>
                  {p && (
                    <span aria-hidden="true" className="sc-bar">
                      <i
                        style={{
                          width:
                            (Math.max(0, p.points) * 100) /
                              Math.max(1, ...choices.map(([, item]) => item?.points ?? 0)) +
                            "%",
                        }}
                      />
                    </span>
                  )}
                </button>
              ))}

            {!valid?.current && (
              <button disabled={!ready} onClick={() => open("edit")}>
                Enter squad to compare
              </button>
            )}
            <h3>
              {label} · {pick.points.toFixed(1)} projected points
            </h3>
            <ScoreBreakdown pick={pick} />
          </section>
        )}
        {page === "settings" && (
          <section className="sc-panel">
            <h3>Your team</h3>{" "}
            <p>{source || "Link your FPL team or enter a squad for personal recommendations."}</p>
            <div className="sc-controls">
              <button disabled={!ready} onClick={() => open("edit")}>
                {team ? "Edit planning inputs" : "Enter squad"}
              </button>
              {manual && <button onClick={() => edit(undefined)}>Discard edits</button>}
              <Link to="/fpl/settings" state={{ fromFpl: true }}>Team settings</Link>
            </div>
            {share?.device && (
              <small>
                Browser {share.device} ·{" "}
                {share.allowed
                  ? "Sharing enabled. Open FPL on your phone to refresh."
                  : "Enable Scout sharing for this browser in the app’s Website sync settings."}
              </small>
            )}
            <h3>Scout picks</h3>{" "}
            <div className="sc-controls">
              <label>
                Scout budget{" "}
                <select
                  value={mode}
                  onChange={(e) => {
                    budget(e.target.value);
                    select("Scout picks");
                  }}
                >
                  <option value="standard">£100m</option>
                  <option value="mine">My budget</option>
                  <option value="unlimited">Unlimited</option>
                </select>
              </label>
              <button disabled={!ready} onClick={() => open("search")}>
                Find a player
              </button>
              <button onClick={reset}>Reset Scout picks</button>
            </div>
            {custom && (
              <p>
                Custom Scout picks ·{" "}
                {locks.locked
                  .map((id) => "Keep " + name(id))
                  .concat(
                    locks.start.map((id) => "Start " + name(id)),
                    locks.exclude.map((id) => "Exclude " + name(id)),
                    locks.captain ? ["Captain " + name(locks.captain)] : [],
                  )
                  .join(" · ")}
              </p>
            )}
          </section>
        )}
        {page === "transfers" && (
          <section className="sc-panel">
            <button disabled={!ready} onClick={() => open("edit")}>
              Edit squad, budget and free transfers
            </button>
            <div className="sc-controls">
              <label>
                Plan for{" "}
                <select value={horizon} onChange={(e) => range(+e.target.value)}>
                  {[1, 3, 5].map((n) => (
                    <option key={n} value={n}>
                      {n} gameweek{n === 1 ? "" : "s"}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                <input type="checkbox" checked={hits} onChange={(e) => allow(e.target.checked)} /> Allow
                points deductions
              </label>
            </div>
            {valid?.total != null && (
              <>
                <p>
                  {valid.total.toFixed(1)} net over {valid.plans.length} GW ·{" "}
                  {signed(valid.total - valid.holdTotal!)} vs keeping your squad. Future moves assume
                  unchanged prices.
                </p>
                {valid.plans.map((p, i) => (
                  <div className="sc-block" key={i}>
                    <button onClick={() => preview(i ? "GW" + data.weeks[i] : "Recommended transfers")}>
                      GW{data.weeks[i]} · {p.points.toFixed(1)} pts · View pitch →
                    </button>
                    {moves(p)}
                  </div>
                ))}
              </>
            )}
            <p>
              <a href="https://fantasy.premierleague.com/transfers" target="_blank" rel="noreferrer">
                Make transfers on FPL ↗
              </a>
            </p>
          </section>
        )}
        {page === "captain" && (
          <div className="sc-panel">
            <p>
              Showing options for {label} · GW{data.weeks[Math.max(week, 0)]}
            </p>
            <section>
              {" "}
              <h2>Captain options</h2>
              {pick.ids
                .slice(0, 11)
                .map(player)
                .filter(Boolean)
                .sort((a, b) => b.weekly[Math.max(week, 0)].points - a.weekly[Math.max(week, 0)].points)
                .slice(0, 3)
                .map((p) => (
                  <button className="sc-captain" key={p.id} onClick={() => open(p.id)}>
                    {p.name} · {p.weekly[Math.max(week, 0)].points.toFixed(1)} extra ·{" "}
                    {playLabel(p.weekly[Math.max(week, 0)].play)}
                    <small>
                      {p.details
                        .filter((f) => f.gw === data.weeks[Math.max(week, 0)])
                        .map((f) => f.opponent)
                        .join(" · ") || "Blank"}{" "}
                      · {p.reasons[0]}
                    </small>
                  </button>
                ))}
            </section>
            <section>
              <h2>Chips</h2>
              {team?.active ? (
                <p>{chipName(team.active)} active</p>
              ) : !valid?.chips.length ? (
                <p>Confirm available chips and transfer details in planning inputs.</p>
              ) : (
                <>
                  <small>
                    Gains include transfer costs. Wildcard compares permanent rebuilds, Free Hit lasts one
                    week, and later chip gains are estimates for known fixtures.
                  </small>
                  {valid.chips.map((c) => (
                    <div className="sc-block" key={c.chip}>
                      <button onClick={() => preview(chipName(c.chip))}>
                        {chipName(c.chip)} · {c.use ? "Use now" : "Save"} · {signed(c.gain)} over {c.span} GW
                      </button>
                      <p>
                        {c.later
                          ? "Later estimate · GW" + c.later.gw + " " + signed(c.later.gain)
                          : "No later comparison available"}{" "}
                        · Expires GW{c.expiry}
                      </p>
                      {!!c.pick.moves?.length && moves(c.pick)}
                    </div>
                  ))}
                </>
              )}
            </section>
            <Link to="?view=settings">Edit available chips</Link>
          </div>
        )}
      </div>
      {dialog === "edit" && (
        <Modal title="Planning inputs" close={() => open(undefined)}>
          <p>
            Changes apply to this preview only. Top Scores calculates plans using your squad and transfer
            details. Scout never submits transfers.
          </p>
          <Editor
            players={data.players}
            initial={
              team || {
                ids: data.standard.ids,
                captain: data.standard.captain,
                vice: data.standard.vice,
                sell: {},
                chips: [],
              }
            }
            save={(t) => {
              edit(t);
              open(undefined);
            }}
          />
        </Modal>
      )}
      {dialog === "search" && (
        <Modal title="Find a player" close={() => open(undefined)}>
          <Search players={data.players} choose={open} />
        </Modal>
      )}
      {profile && (
        <PlayerPanel id={profile} rivals={[]} picksComplete={false} onClose={() => showProfile(undefined)} />
      )}
      {selected && !profile && (
        <Modal key={selected.id} title={selected.full} close={() => open(undefined)}>
          <p>
            {selected.club} · {positions[selected.pos]} · {money(selected.price)} · {selected.confidence}{" "}
            confidence
          </p>
          <ul>
            <p>{playLabel(selected.weekly[0].play)}</p>
            {selected.reasons
              .filter((s) => !s.endsWith(" availability estimate"))
              .map((s) => (
                <li key={s}>{s}</li>
              ))}
          </ul>
          {selected.details.map((f, i) => (
            <div className="sc-block" key={i}>
              <strong>
                GW{f.gw} · {f.opponent} · {f.points.toFixed(1)} pts
              </strong>
              <p>
                {f.minutes} expected minutes · {pct(f.clean)} team clean sheet
                {f.win != null ? " · " + pct(f.win) + " win" : ""} · {f.role}
              </p>
              <small>
                Form {f.form || "—"} vs {f.opposition || "—"} ·{" "}
                {f.fallback ? "FPL estimate" : f.forecast ? "BSD forecast" : "Team form estimate"}
              </small>
            </div>
          ))}
          {!archive && (
            <>
              <button onClick={() => showProfile(selected.id)}>Full FPL player details</button>
              <h3>Customise Scout picks</h3>
              <div className="sc-controls">
                {(["locked", "start", "exclude"] as const).map((k) => (
                  <button
                    key={k}
                    aria-pressed={locks[k].includes(selected.id)}
                    onClick={() => setLocks({ ...locks, [k]: toggle(locks[k], selected.id) })}
                  >
                    {{ locked: "Lock in squad", start: "Lock in XI", exclude: "Exclude" }[k]}
                  </button>
                ))}
                <button
                  aria-pressed={locks.captain === selected.id}
                  onClick={() =>
                    setLocks({ ...locks, captain: locks.captain === selected.id ? undefined : selected.id })
                  }
                >
                  Make captain
                </button>
              </div>
              <h3>Alternatives</h3>
              <Search
                players={data.players.filter(
                  (p) => p.pos === selected.pos && p.available && p.id !== selected.id,
                )}
                choose={open}
              />
            </>
          )}
        </Modal>
      )}
    </>
  );
}
