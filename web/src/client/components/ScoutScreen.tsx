import { EscapeDetails, useEscapeDismiss } from "../escape";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { useInitialSeed } from "../bootstrap";
import { hasScoutForecast } from "../../../server-shared/scoutCoverage.mjs";
import { useForecast } from "../scoutCache";
import type { useFantasyPreferences } from "../fantasySync";
import { chipName, fetchFantasy, money } from "../fantasyData";
import {
  alignScoutRow,
  allChips,
  base,
  date,
  emptyLocks,
  pct,
  positions,
  replacePlayer,
  signed,
  toggle,
  type Advice,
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
import { PlayerPortrait, SquadPitch, PitchCard, ScoutPlayerPanel } from "./FantasyScreen";
import "../scout.css";
function CalculationStatus({ children }: { children: ReactNode }) {
  return (
    <span role="status" className="sc-calculation">
      <span aria-hidden="true" />
      {children}
    </span>
  );
}

function lineupTabTitle(title: string) {
  return title === "Best existing XI" || title === "Your team" ? "Current team" : title;
}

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
type RivalAdvice = {
  week: number; action: string; moves: string[]; captaincy: string; projection: string; assumptions: string;
};

function RivalOption({ id }: { id: number }) {
  const { data } = useRead<{ name: string }>("/api/fpl/profile/" + id, 0);
  return <option value={id}>{data?.name || "Team"} · {id}</option>;
}

function RivalScout({ rivals, close }: { rivals: number[]; close: () => void }) {
  const [selected, select] = useState(String(rivals[0] ?? "manual"));
  const [manual, enter] = useState("");
  const [free, transfers] = useState(1);
  const [request, submit] = useState("");
  const [attempt, retry] = useState(0);
  const [feedback, notify] = useState("");
  const id = selected === "manual" ? manual.trim() : selected;
  const path = base + "/rival/" + id + "/" + free;
  const { data, error } = useRead<RivalAdvice>(request === path ? path : null, attempt);
  const title = "FPL Scout · Team " + id + " · GW" + data?.week;
  const lines = data ? [title, data.action, ...data.moves, data.captaincy, data.projection, data.assumptions] : [];
  async function share() {
    const text = lines.join("\n");
    try {
      if (navigator.share) await navigator.share({ title, text });
      else { await navigator.clipboard.writeText(text); notify("Recommendations copied."); }
    } catch (e) {
      if ((e as Error).name !== "AbortError") notify("Select and copy the recommendations below.");
    }
  }
  return <Modal title="Scout a rival" close={close}>
    <form className="sc-rival-form" onChange={() => { submit(""); notify(""); }} onSubmit={e => {
      e.preventDefault(); submit(path); retry(n => n + 1);
    }}>
      <label>Team<select aria-label="Team" value={selected} onChange={e => select(e.target.value)}>
        {rivals.map(id => <RivalOption key={id} id={id} />)}
        <option value="manual">Enter an FPL team ID</option>
      </select></label>
      {selected === "manual" && <label>FPL team ID<input required inputMode="numeric" pattern="[1-9][0-9]{0,8}" value={manual} onChange={e => enter(e.target.value)} /></label>}
      <label>Assumed free transfers<select aria-label="Assumed free transfers" value={free} onChange={e => transfers(Number(e.target.value))}>
        {[0,1,2,3,4,5].map(n => <option key={n}>{n}</option>)}
      </select></label>
      <button className="sc-primary" disabled={!/^[1-9]\d{0,8}$/.test(id)}>Get recommendations</button>
    </form>
    {request === path && !data && !error && <CalculationStatus>Scouting team {id}…</CalculationStatus>}
    {error && <p role="alert">{error}</p>}
    {data && <section className="sc-rival-result">
      <small>{title}</small><h3>{data.action}</h3>
      {data.moves.map(move => <p key={move}><strong>{move}</strong></p>)}
      <p>{data.captaincy}</p><p>{data.projection}</p><small>{data.assumptions}</small>
      <button onClick={share}>Share recommendations</button>
      {feedback && <p role="status">{feedback}</p>}
    </section>}
  </Modal>;
}

function Search({ players, choose, selected }: { players: Player[]; choose: (id: number) => void; selected?: number[] }) {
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
          <button key={p.id} aria-pressed={selected && selected.includes(p.id)} onClick={() => choose(p.id)}>
            {selected?.includes(p.id) && "✓ "}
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
  const raw = [1, 2, 3, 4]
    .map((pos) => pick.ids.slice(0, 11).filter((id) => players.get(id)?.pos === pos))
    .concat([pick.ids.slice(11)]);
  const [comparison, setComparison] = useState<{ label: string; prior?: number[][] }>({ label });
  const displayed = useRef(raw);
  if (comparison.label !== label) setComparison({ label, prior: displayed.current });
  const rows = raw.map((row, i) => i < 4 ? alignScoutRow(row, comparison.prior?.[i] ?? []) : row);
  useEffect(() => { displayed.current = rows; }, [rows]);
  const cards = rows.map((ids, i) =>
    ids.map((id, j) => {
      const p = players.get(id);
      if (!p) return null;
      const changed = comparison.prior && !comparison.prior[i].includes(id);
      const move = pick.moves?.find((m) => m.in === id);
      const role = id === pick.captain ? "C" : id === pick.vice ? "V" : undefined;
      const fixtures = p.details.filter((f) => f.gw === data.weeks[week]);
      const detail = fixtures.map((f) => f.opponent).join(" · ") || "No fixture";
      const points = p.weekly[week].points.toFixed(1);
      const score =
        points + (result ? " → " + result.actual[id] + (result.used.includes(id) ? " ✓" : "") : "");
      const label = [
        p.full,
        changed && "Changed since previous view",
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
      const badge = move ? (
        <em className={changed ? "sc-in-badge sc-change-badge" : "sc-in-badge"} title={"Replaces " + players.get(move.out)?.name}>
          {changed ? "✦ ↑ IN" : "↑ IN"}
        </em>
      ) : changed ? <em className="sc-change-badge">✦ Changed</em> : null;
      const className = "sc-player" + (move ? " sc-incoming" : "") + (changed ? " sc-changed" : "");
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
        const total = totals?.[key],
          week = weekly?.[key],
          score = total ?? week;
        return (
          <span className="sc-expert" key={key}>
            <span>
              <strong>{key === "FFScout" ? "Fantasy Football Scout" : "Premier League Scout"}</strong>
              {total && (
                <small>
                  {total.weeks} shared {total.weeks === 1 ? "week" : "weeks"}
                  {total.retrospective > 0 && ` · ${total.retrospective} captured after deadline`}
                </small>
              )}
              {week?.retrospective && <small>Captured after deadline</small>}
            </span>
            {score?.scout != null && score.expert != null ? (
              <span className="sc-expert-points">
                <span>
                  Top Scores <b>{score.scout}</b>
                </span>
                <span>
                  Expert <b>{score.expert}</b>
                </span>
              </span>
            ) : (
              <small>
                {week ? "Awaiting final points" : totals ? "No shared results yet" : "No selection recorded"}
              </small>
            )}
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
          <p>
            Season totals include only weeks with both teams recorded. We count the starting XI without
            captain bonuses or substitutions.
          </p>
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
          {r.experts && (
            <span className="sc-expert-week">
              <strong>Starting XI</strong>
              <ExpertScores weekly={r.experts} />
            </span>
          )}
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
    [history, showHistory] = useState(false),
    [rival, showRival] = useState(false);
  const latest = useForecast(seed?.scout, refresh),
    old = useRead<Snapshot>(
      archive ? base + "/history/" + archive.gw + "?season=" + archive.season : null,
      refresh,
    );
  const past = useRead<{ rows: History[]; expertTotals?: ExpertTotals }>(
    history || archive ? base + "/history" : null,
    refresh,
  );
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
      showRival(false);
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
              {!archive && !history && latest.data && !waiting && Date.parse(latest.data.deadline) > Date.now() && <button onClick={() => showRival(true)}>Scout a rival</button>}
              <button onClick={() => setRefresh((v) => v + 1)}>Refresh</button>
            </div>
          </header>
          {rival && <RivalScout rivals={sync.preferences.rivals} close={() => showRival(false)} />}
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
          active &&
          !history &&
          !archive && (
            <section className="fpl-update sc-waiting">
              <div className="sc-stands" aria-hidden="true">
                <img src="/scout-stands.webp" width="1056" height="704" alt="" />
              </div>
              <div role="status">
                <h2>The Scout is in the stands</h2>
                <p>
                  Our Scout is watching this week’s matches and taking notes.
                  <br />
                  Check back closer to Gameweek {latest.data.weeks[0]} for the latest picks.
                </p>
              </div>
              <Link to="/fpl">Back to FPL</Link>
            </section>
          )
        ) : latest.data ? (
          <Board
            key={[manager, latest.data.season, latest.data.weeks[0], !!shared].join("-")}
            preferences={sync.preferences}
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
          !latest.error && <CalculationStatus>Loading Scout…</CalculationStatus>
        )}
      </div>
      {active &&
        archive &&
        (old.data ? (
          <Board
            key={old.data.revision}
            preferences={sync.preferences}
            previousSeason={old.data.season !== latest.data?.season}
            data={old.data}
            archive
            ready
            reload={() => setRefresh((v) => v + 1)}
          />
        ) : old.error ? (
          <p role="status">{old.error}</p>
        ) : (
          <CalculationStatus>Loading selection…</CalculationStatus>
        ))}
    </div>
  );
}
function Board({
  preferences: fantasyPreferences,
  previousSeason = false,
  active = true,
  data,
  archive,
  published,
  shared,
  share,
  ready,
  reload,
}: {
  preferences: ReturnType<typeof useFantasyPreferences>["preferences"];
  previousSeason?: boolean;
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
    [dialog, open] = useState<number | "edit" | "search" | "include" | "exclude">(),
    [selectedPlayers, setSelectedPlayers] = useState<number[]>([]),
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
  const [span, setSpan] = useState(3),
    [exact, setExact] = useState("auto"),
    [maxHit, setMaxHit] = useState(0),
    [wildcard, setWildcard] = useState("auto"),
    [chosen, choose] = useState<string>(),
    [sheet, setSheet] = useState<"Compare plans" | "Customise plan" | "Review plan">(),
    [preferences, prefer] = useState(emptyLocks),
    [personal, setPersonal] = useState(false),
    [compact, setCompact] = useState(false),
    [answer, setAnswer] = useState<{ key: string; value?: Advice; error?: string }>();
  const query = JSON.stringify({
    revision: data.revision,
    team,
    advice: true,
    horizon: span,
    maxHit,
    wildcard,
    exact: exact === "auto" ? undefined : Number(exact),
    ...preferences,
  });
  useEffect(() => {
    if (!team || archive || !ready) return;
    const controller = new AbortController();
    const timer = setTimeout(async () => {
      try {
        const fetchAdvice = async (quick: boolean) => {
          const response = await fetch(base + "/plan", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ ...JSON.parse(query), quick }),
            signal: controller.signal,
            cache: "no-store",
          });
          const value = await response.json();
          if (response.status === 409) reload();
          if (!response.ok || !value.rows || value.revision !== data.revision)
            throw Error(value.error || "Transfer comparisons are unavailable.");
          if (!controller.signal.aborted) setAnswer({ key: query, value });
          return value as Advice;
        };
        const initial = await fetchAdvice(true);
        if (initial.pending && !controller.signal.aborted) await fetchAdvice(false);
      } catch (e) {
        if (!controller.signal.aborted)
          setAnswer((old) => ({
            key: query,
            value: old?.key === query ? old.value : undefined,
            error: (e as Error).message,
          }));
      }
    }, 160);
    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  }, [query, archive, ready, attempt]);
  const response = answer?.key === query ? answer : undefined,
    advice = response?.value;
  const wanted =
    team?.active === "wildcard" || team?.active === "freehit"
      ? team.active
      : (chosen ?? (wildcard === "now" ? "wildcard" : exact === "auto" ? advice?.suggested : exact));
  const row =
    advice?.rows.find((r) => r.id === wanted) ?? advice?.rows.find((r) => r.id === advice.suggested);
  const suggested = row?.id === advice?.suggested;
  const period = "GW" + data.weeks[0] + ((advice?.span || 1) > 1 ? "–" + data.weeks[advice!.span - 1] : "");
  const closeSheet = () => setSheet(undefined);
  const valid = team && !waiting && plan?.revision === data.revision && !error ? plan : undefined;
  const scout = archive
    ? data.standard
    : custom || mode === "mine"
      ? plan?.revision === data.revision
        ? plan.picks
        : data.standard
      : data[mode === "unlimited" ? "unlimited" : "standard"];
  const choices: [string, Pick | undefined][] = [
    ["Scout picks", scout],
    ["Recommended changes", row?.pick],
    ["Your team", advice?.current ?? valid?.current],
    ["Best existing XI", advice?.best ?? valid?.best],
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
  const wildcardSetting = wildcard !== "auto" && (
    <div className="sc-controls">
      <strong>Custom setting · {wildcard === "save" ? "Save Wildcard" : "Use Wildcard now"}</strong>
      <button
        onClick={() => {
          setWildcard("auto");
          choose(undefined);
        }}
      >
        Remove Wildcard setting
      </button>
    </div>
  );
  const comparison = advice && (
    <section className="sc-block">
      <h3>Compare your options</h3>
      <small>{period} · Net vs rolling · No later transfers</small>
      <div className="sc-option">
        <span>This week</span>
        <span>Extra hit</span>
        <span>GW{data.weeks[0]}</span>
        <span>Total</span>
        <span>Gain</span>
      </div>
      {advice.rows.map((r) => (
        <button
          className="sc-option"
          key={r.id}
          aria-pressed={row === r}
          onClick={() => {
            choose(r.id);
            preview("Recommended changes");
            closeSheet();
          }}
        >
          <span>
            {r.label}
            {r.id === advice.suggested && <small>Suggested</small>}
            {!r.allowed && <small>Preview only</small>}
          </span>
          <span>{-r.extra}</span>
          <span>{r.pick.points.toFixed(1)}</span>
          <b>{r.total.toFixed(1)}</b>
          <b>{signed(r.gain)}</b>
        </button>
      ))}
      <p>{advice.reason}</p>
      <small>Best XI and captain each week · Current prices · Check availability before the deadline.</small>
    </section>
  );
  const squadPreferences = team ? preferences : locks;
  const activeLocks = personal ? preferences : locks;
  const changeLocks = (next: typeof locks) => {
    if (personal) {
      prefer(next);
      open(undefined);
    } else setLocks(next);
  };
  const scoutDetails = selected && (
    <section className="sc-block" aria-label="Scout forecast">
      <h3>Scout forecast</h3>
      <p>
        {selected.club} · {positions[selected.pos]} · {money(selected.price)} · {selected.confidence}{" "}
        confidence
      </p>
      <p>{playLabel(selected.weekly[0].play)}</p>
      <ul>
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
          <h3>{personal ? "Transfer preferences" : "Customise Scout picks"}</h3>
          <button onClick={() => setPersonal(!personal)}>
            {personal ? "Edit Scout picks" : "Edit transfer preferences"}
          </button>
          <div className="sc-controls">
            {(["locked", "start", "exclude"] as const).map((k) => (
              <button
                key={k}
                aria-pressed={activeLocks[k].includes(selected.id)}
                onClick={() => changeLocks({ ...activeLocks, [k]: toggle(activeLocks[k], selected.id) })}
              >
                {{ locked: "Lock in squad", start: "Lock in XI", exclude: "Exclude" }[k]}
              </button>
            ))}
            <button
              aria-pressed={activeLocks.captain === selected.id}
              onClick={() =>
                changeLocks({
                  ...activeLocks,
                  captain: activeLocks.captain === selected.id ? undefined : selected.id,
                })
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
    </section>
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
            {waiting && <CalculationStatus>Updating recommendations…</CalculationStatus>}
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
                  {choices
                    .filter(([title]) =>
                      [
                        "Scout picks",
                        view === "Your team" ? "Your team" : "Best existing XI",
                        "Recommended changes",
                      ].includes(title),
                    )
                    .map(([title, option]) => (
                      <button
                        key={title}
                        aria-pressed={
                          label === title || (title === "Recommended changes" && label === "Recommended transfers")
                        }
                        title={option ? lineupTabTitle(title) : "Enter squad details for " + lineupTabTitle(title)}
                        aria-label={
                          lineupTabTitle(title) +
                          (option
                            ? ", " + option.points.toFixed(1) + " projected points"
                            : ", enter squad details")
                        }
                        disabled={!option && (!ready || waiting || (!!team && title === "Recommended changes" && (!response || (advice?.pending && !response.error))))}
                        onClick={() => {
                          select(title);
                          if (!option) open("edit");
                        }}
                      >
                        <span>
                          {lineupTabTitle(title)}
                        </span>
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
                open={(id) => {
                  setPersonal(label !== "Scout picks");
                  open(id);
                }}
              />
              {(label === "Best existing XI" || label === "Your team") && (
                <button onClick={() => select(label === "Your team" ? "Best existing XI" : "Your team")}>
                  {label === "Your team" ? "Show best XI" : "Show submitted line-up"}
                </button>
              )}
              {pick.moves?.map((m) => (
                <p className="sc-change" key={m.in}>
                  ↑ {name(m.in)} in for {name(m.out)}
                </p>
              ))}

              {row?.pick.moves?.map((m) => (
                <section className="sc-block" key={m.in}>
                  <h3>Why {name(m.in)}?</h3>
                  {[m.out, m.in].map((id) => (
                    <p key={id}>
                      <b>{name(id)}</b> ·{" "}
                      {data.weeks
                        .slice(0, advice?.span)
                        .map(
                          (g, j) =>
                            "GW" +
                            g +
                            " " +
                            (player(id)
                              .details.filter((f) => f.gw === g)
                              .map((f) => f.opponent)
                              .join("/") || "Blank") +
                            " " +
                            player(id).weekly[j].points.toFixed(1),
                        )
                        .join(" · ")}
                    </p>
                  ))}
                </section>
              ))}
              {archive && <ScoreBreakdown pick={pick} />}
            </section>
            {!archive && (
              <aside className="sc-adviser">
                <div className="sc-line">
                  {team && (
                    <button
                      className="sc-compact"
                      aria-label={compact ? "Expand plan" : "Collapse plan"}
                      aria-expanded={!compact}
                      onClick={() => setCompact(!compact)}
                    >
                      {compact ? "▾" : "▴"}
                    </button>
                  )}
                  <strong>Your squad</strong>
                  <button onClick={() => open("edit")}>Edit squad</button>
                </div>
                <div className={compact ? "sc-wide" : ""}>
                  {!team && <Link to="/fpl/settings">Add my FPL team</Link>}
                  <small>{source || "Link your FPL team or enter your squad for transfer advice."}</small>
                  {team && (
                    <p>
                      {team.free ?? "?"} free {team.free === 1 ? "transfer" : "transfers"} ·{" "}
                      {team.bank == null ? "Check bank" : money(team.bank) + " in the bank"}
                    </p>
                  )}
                  {advice?.pending && !response?.error && <CalculationStatus>Checking Wildcard timing…</CalculationStatus>}
                  {team && !response && <CalculationStatus>Comparing transfers and chip timing…</CalculationStatus>}
                  {response?.error && (
                    <p role="alert">
                      {response.error}{" "}
                      <button
                        onClick={() => {
                          setAnswer(undefined);
                          retry((x) => x + 1);
                        }}
                      >
                        Retry
                      </button>
                    </p>
                  )}
                  {advice?.notes.map((note) => (
                    <p key={note}>{note}</p>
                  ))}
                  {row && (
                    <>
                      <div className="sc-line">
                        <div>
                          <small>
                            {suggested
                              ? wildcard === "save"
                                ? "SUGGESTED WITH YOUR WILDCARD SETTING"
                                : "SCOUT RECOMMENDS"
                              : "YOUR PREVIEW"}
                          </small>
                          <h2>{row.id === "0" ? "Make no more transfers this week" : row.label}</h2>
                        </div>
                        <div>
                          <strong className="sc-gain">{signed(row.gain)} pts</strong>
                        </div>
                      </div>
                      <p>
                        GW{data.weeks[0]} projection <strong>{row.pick.points.toFixed(1)} pts</strong>
                        {(advice?.span ?? 1) > 1 && (
                          <> · {period} total <strong>{row.total.toFixed(1)} pts</strong></>
                        )}
                      </p>
                      <p>
                        {signed(row.gain)} pts over {period} compared with keeping your current squad,
                        making no further transfers and choosing your best lineup each week.
                      </p>
                      {row.id === "0" && (
                        <p>
                          Keep your current players. You’ll have {row.next} free{" "}
                          {row.next === 1 ? "transfer" : "transfers"} next gameweek.
                        </p>
                      )}
                      {row.id === "0" && advice?.current && (
                        <small>
                          {row.pick.ids
                            .slice(0, 11)
                            .filter((id) => !advice.current.ids.slice(0, 11).includes(id))
                            .map((id) => "Start " + name(id))
                            .concat(
                              advice.current.ids
                                .slice(0, 11)
                                .filter((id) => !row.pick.ids.slice(0, 11).includes(id))
                                .map((id) => "Bench " + name(id)),
                            )
                            .join(" · ")}
                        </small>
                      )}
                      {row.id === "wildcard" && (
                        <p>
                          Your Wildcard uses your bank, selling prices and player preferences over {period}.
                          The default Scout picks use £100m for GW{data.weeks[0]} alone.
                        </p>
                      )}
                      {row.pick.moves?.map((m) => (
                        <div className="sc-swap" key={m.in}>
                          {[m.out, m.in].map((id, j) => (
                            <button
                              key={id}
                              onClick={() => {
                                setPersonal(true);
                                open(id);
                              }}
                            >
                              <PlayerPortrait player={{ code: player(id).code, web_name: name(id) }} />
                              <span>
                                <small>{j ? "IN" : "OUT"}</small>
                                <b>{name(id)}</b>
                                <small>
                                  {player(id).club} · {money(j ? m.buy : m.sale)}
                                </small>
                              </span>
                            </button>
                          ))}
                        </div>
                      ))}
                      <p>
                        {row.pick.moves?.length || 0} {row.pick.moves?.length === 1 ? "move" : "moves"} ·{" "}
                        {row.extra ? row.extra + "-point extra hit" : "No extra hit"}
                        {(row.pick.hit ?? 0) > row.extra &&
                          " · " + ((row.pick.hit ?? 0) - row.extra) + " points already deducted"}{" "}
                        · {money(row.pick.bank!)} left · {row.next} free next week
                      </p>
                      {suggested && <p className="sc-wide">{advice?.summary}</p>}
                      <small className={row.id === "0" ? "" : "sc-wide"}>
                        Captain {name(row.pick.captain)} · Vice {name(row.pick.vice)}
                      </small>
                      <div className="sc-controls sc-actions">
                        <button className="sc-primary sc-wide" onClick={() => preview("Recommended changes")}>
                          Preview on pitch
                        </button>
                        <button onClick={() => setSheet("Review plan")}>Review plan</button>
                      </div>
                    </>
                  )}
                  <div className="sc-controls">
                    {(["include", "exclude"] as const).map(action => (
                      <button key={action} disabled={!ready} onClick={() => {
                        setSelectedPlayers(squadPreferences[action === "include" ? "locked" : "exclude"]);
                        open(action);
                      }}>{action === "include" ? "Include players" : "Exclude players"}</button>
                    ))}
                  </div>
                  {!!squadPreferences.locked.length && (
                    <p>Must include: {squadPreferences.locked.map(name).join(", ")}</p>
                  )}
                  {!!squadPreferences.exclude.length && (
                    <p>Excluded: {squadPreferences.exclude.map(name).join(", ")}</p>
                  )}
                  <div className="sc-controls">
                    <button className="sc-compact sc-primary" onClick={() => setSheet("Compare plans")}>
                      Compare plans
                    </button>
                    <button onClick={() => setSheet("Customise plan")}>Customise</button>
                  </div>
                  <div className="sc-wide">{comparison}</div>
                </div>
                {compact && row && (
                  <button className="sc-compact" onClick={() => setSheet("Review plan")}>
                    {row.label} · {signed(row.gain)} pts
                  </button>
                )}
                {wildcardSetting}
                <strong className="sc-timing">{advice?.timing}</strong>
                {advice?.expiry && (
                  <p className="sc-expiry">
                    {advice.expiry === data.weeks[0] ? "Last chance · " : ""}Use by GW{advice.expiry}{" "}
                    {advice.deadline &&
                      new Date(advice.deadline).toLocaleString(undefined, {
                        dateStyle: "medium",
                        timeStyle: "short",
                      })}
                  </p>
                )}
                <small className="sc-wide">{advice?.detail}</small>
              </aside>
            )}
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
                  aria-pressed={
                    label === title || (title === "Recommended changes" && label === "Recommended transfers")
                  }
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
              <Link to="/fpl/settings" state={{ fromFpl: true }}>
                Team settings
              </Link>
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
              <button
                disabled={!ready}
                onClick={() => {
                  setPersonal(false);
                  open("search");
                }}
              >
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
                  {advice?.expiry && (
                    <p>
                      {advice.timing} · {advice.detail}
                    </p>
                  )}
                  {valid.chips
                    .filter((c) => c.chip !== "wildcard" || !advice?.expiry)
                    .map((c) => (
                      <div className="sc-block" key={c.chip}>
                        <button onClick={() => preview(chipName(c.chip))}>
                          {chipName(c.chip)} · {c.use ? "Use now" : "Save"} · {signed(c.gain)} over {c.span}{" "}
                          GW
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
      {sheet && (
        <Modal title={sheet} close={closeSheet}>
          {sheet === "Compare plans" && (
            <>
              {wildcardSetting}
              {comparison}
              <p>
                {advice?.timing} · {advice?.detail}
              </p>
              <button onClick={() => setSheet("Customise plan")}>Customise</button>
            </>
          )}
          {sheet === "Customise plan" && (
            <div className="sc-options">
              <label>
                Transfers this week{" "}
                <select
                  disabled={wildcard === "now"}
                  value={exact}
                  onChange={(e) => {
                    choose(undefined);
                    setExact(e.target.value);
                  }}
                >
                  <option value="auto">Auto</option>
                  {Array.from({ length: 16 }, (_, n) => (
                    <option key={n}>{n}</option>
                  ))}
                </select>
              </label>
              <label>
                Maximum extra hit{" "}
                <select
                  disabled={wildcard === "now"}
                  value={maxHit}
                  onChange={(e) => {
                    choose(undefined);
                    setMaxHit(+e.target.value);
                  }}
                >
                  {Array.from({ length: 16 }, (_, n) => (
                    <option key={n} value={4 * n}>
                      {n ? 4 * n + " points" : "No hits"}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                Wildcard{" "}
                <select
                  value={wildcard}
                  onChange={(e) => {
                    choose(undefined);
                    setWildcard(e.target.value);
                  }}
                >
                  <option value="auto">Auto</option>
                  <option value="save">Save</option>
                  <option value="now" disabled={!advice?.expiry}>
                    Use now
                  </option>
                </select>
              </label>
              <label>
                Compare over{" "}
                <select
                  value={span}
                  onChange={(e) => {
                    choose(undefined);
                    setSpan(+e.target.value);
                  }}
                >
                  {[1, 3, 5].map((n) => (
                    <option key={n} value={n}>
                      {n} GW
                    </option>
                  ))}
                </select>
              </label>
              <button
                onClick={() => {
                  closeSheet();
                  setPersonal(true);
                  open("search");
                }}
              >
                Keep, target or exclude players
              </button>
              <small>
                {preferences.locked
                  .map((id) => "Keep " + name(id))
                  .concat(
                    preferences.start.map((id) => "Start " + name(id)),
                    preferences.exclude.map((id) => "Exclude " + name(id)),
                    preferences.captain ? ["Captain " + name(preferences.captain)] : [],
                  )
                  .join(" · ")}
              </small>
              <button
                onClick={() => {
                  closeSheet();
                  open("edit");
                }}
              >
                Squad and budget
              </button>
              <button
                onClick={() => {
                  choose(undefined);
                  setExact("auto");
                  setMaxHit(0);
                  setWildcard("auto");
                  setSpan(3);
                  prefer(emptyLocks);
                }}
              >
                Reset to auto
              </button>
              {response?.error}
              {advice?.notes.join(" ")}
              {row && !row.allowed && (
                <p>
                  Preview only · {row.extra} extra points deducted. Adjust your hit limit or player
                  preferences to include this option.
                </p>
              )}
              <button
                disabled={!row || wanted !== row.id}
                onClick={() => {
                  preview("Recommended changes");
                  closeSheet();
                }}
              >
                {!response
                  ? <CalculationStatus>Comparing…</CalculationStatus>
                  : row && wanted === row.id
                    ? "Preview " + row.label
                    : "Choose another option"}
              </button>
            </div>
          )}
          {sheet === "Review plan" && row && (
            <>
              <h3>{row.label}</h3>
              {moves(row.pick)}
              <p>
                Captain {name(row.pick.captain)} · Vice {name(row.pick.vice)}
              </p>
              <p>Start {row.pick.ids.slice(0, 11).map(name).join(", ")}</p>
              <p>Bench in order · {row.pick.ids.slice(11).map(name).join(", ")}</p>
              <p>
                {row.next} free next week ·{" "}
                {row.weekly.map((n, j) => "GW" + data.weeks[j] + " " + n.toFixed(1)).join(" · ")}
              </p>
              <p>Check prices and confirm your moves in Fantasy Premier League.</p>
              <button
                onClick={() => {
                  preview("Recommended changes");
                  closeSheet();
                }}
              >
                View on pitch
              </button>{" "}
              <a href="https://fantasy.premierleague.com/transfers" target="_blank" rel="noreferrer">
                Open FPL ↗
              </a>
            </>
          )}
        </Modal>
      )}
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
              choose(undefined);
              edit(t);
              open(undefined);
            }}
          />
        </Modal>
      )}
      {(dialog === "include" || dialog === "exclude") && (
        <Modal title={dialog === "exclude" ? "Exclude players" : "Include players"} close={() => open(undefined)}>
          <p>{dialog === "exclude" ? "Choose players to leave out of the squad, including the bench." : "Choose players to keep in the 15-player squad."}</p>
          {selectedPlayers.length > 0 && (
            <div className="sc-controls">
              {selectedPlayers.map(id => (
                <button key={id} aria-label={"Remove " + name(id)} onClick={() => setSelectedPlayers(toggle(selectedPlayers, id))}>
                  {name(id)} ×
                </button>
              ))}
            </div>
          )}
          <Search players={data.players.filter(p => dialog === "exclude" || p.available || selectedPlayers.includes(p.id))}
            selected={selectedPlayers} choose={id => setSelectedPlayers(toggle(selectedPlayers, id))} />
          <button className="sc-primary" onClick={() => {
            const next = { ...squadPreferences };
            if (dialog === "exclude") {
              next.exclude = selectedPlayers;
              next.locked = next.locked.filter(id => !selectedPlayers.includes(id));
              next.start = next.start.filter(id => !selectedPlayers.includes(id));
              if (next.captain && selectedPlayers.includes(next.captain)) next.captain = undefined;
            } else {
              next.locked = selectedPlayers;
              next.exclude = next.exclude.filter(id => !selectedPlayers.includes(id));
            }
            if (team) {
              prefer(next);
              choose(undefined);
              preview("Recommended changes");
              open(undefined);
            } else setLocks(next);
          }}>Build squad</button>
        </Modal>
      )}
      {dialog === "search" && (
        <Modal title="Find a player" close={() => open(undefined)}>
          <Search players={data.players} choose={open} />
        </Modal>
      )}
      {selected && (previousSeason ? (
        <Modal key={selected.id} title={selected.full} close={() => open(undefined)}>{scoutDetails}</Modal>
      ) : (
        <ScoutPlayerPanel key={selected.id} id={selected.id} manager={fantasyPreferences.manager}
          rivalIDs={fantasyPreferences.rivals} event={archive ? data.weeks[0] : undefined} onClose={() => open(undefined)}>
          {scoutDetails}
        </ScoutPlayerPanel>
      ))}
    </>
  );
}
