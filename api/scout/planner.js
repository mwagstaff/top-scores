"use strict";
const { positions, minimum, round, sum } = require("./projection");
const { counts, legal, bestXI, lineup } = require("./score");
const chips = ["wildcard", "freehit", "bboost", "3xc"];
const fail = (message) => {
  throw Object.assign(new Error(message), { status: 422 });
};
const integer = (x, max = 9999) => Number.isInteger(x) && x >= 0 && x <= max;
const unique = (xs) => [...new Set(xs)];
const term = (coef, name) => [coef, name];
const expression = (terms) =>
  terms
    .filter(([n]) => n)
    .map(([n, v]) => (n < 0 ? "- " : "+ ") + Math.abs(round(n)) + " " + v)
    .join(" ");
let solver;
async function solve(
  players,
  {
    weeks = 1,
    cap = 1000,
    team = null,
    locks = [],
    starts = [],
    captain,
    chip = "",
    hits = false,
    offset = 0,
    pricing = team,
    chipWeek = 0,
    benchWeights = [0.035, 0.085],
    searchSeconds,
  } = {},
) {
  solver ||= require("highs")();
  const highs = await solver,
    owned = new Set(pricing?.ids || []),
    rebuild = ["wildcard", "freehit"].includes(chip);
  const eligible = (p, w) =>
    p.selectable == null ? p.available : p.selectable && p.weekly[w + offset]?.play > 0;
  // A blank is not an injury. Permit a blank player on the bench if needed.
  const mayBuy = (p, w) => eligible(p, w) || (p.selectable && p.weekly[w + offset]?.blank && !p.unavailable);
  const pool = players.filter(
    (p) => Array.from({ length: weeks }, (_, w) => w).some((w) => mayBuy(p, w)) || (team && owned.has(p.id)),
  );
  const objective = [],
    constraints = [],
    binary = [],
    bounds = [],
    generals = [];
  const add = (terms, op, value) => constraints.push(expression(terms) + " " + op + " " + value);
  const flag = (name) => {
    binary.push(name);
    return name;
  };
  const whole = (name, max) => {
    generals.push(name);
    bounds.push("0 <= " + name + " <= " + max);
    return name;
  };
  const sel = (w, p) => "s" + w + "p" + p.id;
  const map = (rows, f, coef = 1) => rows.map((p) => term(coef, f(p)));
  let previousFree = null;
  for (let w = 0; w < weeks; w++) {
    const active = w === chipWeek ? chip : "",
      s = (p) => sel(w, p),
      x = (p) => "x" + w + "p" + p.id,
      c = (p) => "c" + w + "p" + p.id;
    const buys = [],
      money = [],
      transfer = !!team && !(w === chipWeek && rebuild);
    for (const p of pool) {
      flag(s(p));
      flag(x(p));
      flag(c(p));
      const q = p.weekly[w + offset] || { points: 0, play: 0 };
      // Linear incentive for a playable bench. Exact automatic subs and vice
      // fallback are evaluated after solving, for all legal XIs and orders.
      const bench = active === "bboost" ? 1 : benchWeights[p.pos === 1 ? 0 : 1];
      objective.push(
        term(q.points * bench, s(p)),
        term(q.points * (1 - bench), x(p)),
        term(q.points * (active === "3xc" ? 2 : 1), c(p)),
      );
      add(
        [
          [1, x(p)],
          [-1, s(p)],
        ],
        "<=",
        0,
      );
      add(
        [
          [1, c(p)],
          [-1, x(p)],
        ],
        "<=",
        0,
      );
      const ownedNow = owned.has(p.id);
      if (!mayBuy(p, w)) {
        if (w)
          add(
            [
              [1, s(p)],
              [-1, sel(w - 1, p)],
            ],
            "<=",
            0,
          );
        else if (!ownedNow || !team) add([[1, s(p)]], "=", 0);
      }
      const discount = ownedNow ? p.price - pricing.sell[p.id] : 0;
      money.push(term(p.price, s(p)));
      // Once sold, a repurchase costs the current market price.
      if (discount) {
        const retained = flag("r" + w + "p" + p.id),
          last = "r" + (w - 1) + "p" + p.id;
        add(
          [
            [1, retained],
            [-1, s(p)],
          ],
          "<=",
          0,
        );
        if (w)
          add(
            [
              [1, retained],
              [-1, last],
            ],
            "<=",
            0,
          );
        money.push(term(-discount, retained));
      }
      if (transfer) {
        if (!w) {
          if (!ownedNow) buys.push([1, s(p)]);
        } else {
          const buy = flag("b" + w + "p" + p.id);
          add(
            [
              [1, s(p)],
              [-1, sel(w - 1, p)],
              [-1, buy],
            ],
            "<=",
            0,
          );
          buys.push([1, buy]);
        }
      }
    }
    if (cap != null) add(money, "<=", cap);
    for (let pos = 1; pos <= 4; pos++) {
      const group = pool.filter((p) => p.pos === pos);
      if (group.length < positions[pos]) fail("Too few eligible players in a position. Remove exclusions.");
      add(map(group, s), "=", positions[pos]);
      add(map(group, x), ">=", minimum[pos]);
      if (pos === 1) add(map(group, x), "=", 1);
    }
    add(map(pool, x), "=", 11);
    add(map(pool, c), "=", 1);
    for (const club of unique(pool.map((p) => p.team)))
      add(
        map(
          pool.filter((p) => p.team === club),
          s,
        ),
        "<=",
        3,
      );
    if (!w) {
      for (const id of locks) add([[1, "s0p" + id]], "=", 1);
      for (const id of starts) add([[1, "x0p" + id]], "=", 1);
      if (captain) add([[1, "c0p" + captain]], "=", 1);
    }
    if (!team) continue;
    const next = whole("free" + w, 5);
    if (!transfer) {
      if (previousFree)
        add(
          [
            [1, next],
            [-1, previousFree],
          ],
          "=",
          0,
        );
      else add([[1, next]], "=", Math.min(5, team.free + (team.used || 0)));
    } else {
      const paid = whole("paid" + w, hits ? 15 : 0);
      const allowance = previousFree ? [[-1, previousFree]] : [];
      const available = previousFree ? 0 : team.free;
      add([...buys, ...allowance, [-1, paid]], "<=", available);
      add([...buys, ...allowance, [-1, paid], [1, next]], "<=", available + 1);
      // A small value for flexibility breaks marginal ties towards rolling.
      objective.push([-4, paid], ...buys.map(([, v]) => [-0.18, v]));
    }
    objective.push([0.02, next]);
    previousFree = next;
  }
  const lp = [
    "Maximize",
    expression(objective),
    "Subject To",
    ...constraints,
    ...(bounds.length ? ["Bounds", ...bounds, "Generals", ...generals] : []),
    "Binary",
    ...binary,
    "End",
  ].join("\n");
  const result = highs.solve(lp, {
    output_flag: false,
    time_limit: searchSeconds ?? (weeks > 1 ? 3 : 1.5),
    mip_rel_gap: 0,
    random_seed: 1,
  });
  if (!result.Columns || !["Optimal", "Time limit reached", "Time limit"].includes(result.Status))
    fail("No feasible squad found within the search limit. Check your budget, club limits and locks.");
  let last = team?.ids || [],
    free = team?.free || 0;
  const retained = new Set(owned);
  const plans = [];
  for (let w = 0; w < weeks; w++) {
    const squad = pool.filter((p) => result.Columns[sel(w, p)]?.Primal > 0.5);
    const ids = squad.map((p) => p.id),
      bought = squad.filter((p) => !last.includes(p.id));
    const sold = players.filter((p) => last.includes(p.id) && !ids.includes(p.id));
    const price = (p) => (retained.has(p.id) ? pricing.sell[p.id] : p.price);
    const remaining = cap == null ? null : cap - sum(squad, price);
    const hit = team && !(w === chipWeek && rebuild) ? 4 * Math.max(0, bought.length - free) : 0;
    if (
      squad.length !== 15 ||
      remaining < 0 ||
      (!hits && hit) ||
      counts(squad).some((n, i) => n !== positions[i]) ||
      squad.some((p) => squad.filter((q) => p.team === q.team).length > 3) ||
      (!w && locks.some((id) => !ids.includes(id)))
    )
      fail("No legal squad found. Check the budget, locks and transfer limit.");
    bought.sort((a, b) => a.pos - b.pos);
    const moves = team
      ? sold
          .sort((a, b) => a.pos - b.pos)
          .map((p, i) => ({ out: p.id, in: bought[i].id, sale: price(p), buy: bought[i].price }))
      : [];
    sold.forEach((p) => retained.delete(p.id));
    const pick = bestXI(squad, w + offset, w === chipWeek ? chip : "", w ? [] : starts, w ? null : captain);
    for (const move of moves) {
      const incoming = players.find((p) => p.id === move.in),
        outgoing = players.find((p) => p.id === move.out);
      move.playerGain = round(incoming.weekly[w + offset].points - outgoing.weekly[w + offset].points);
      move.starts = pick.ids.slice(0, 11).includes(move.in);
    }
    const spent = w === 0 && team && !(rebuild && chipWeek === 0) ? team.spent || 0 : 0;
    pick.points = round(pick.points - hit - spent);
    pick.hit = hit + spent;
    pick.moves = moves;
    pick.bank = remaining;
    pick.free = free;
    pick.proven = result.Status === "Optimal";
    plans.push(pick);
    free =
      w === chipWeek && rebuild
        ? Math.min(5, free + (!w ? team?.used || 0 : 0))
        : Math.min(5, Math.max(0, free - bought.length) + 1);
    last = ids;
  }
  return plans;
}
function validateTeam(team, byID) {
  if (!team) return;
  if (
    !Array.isArray(team.ids) ||
    team.ids.length !== 15 ||
    unique(team.ids).length !== 15 ||
    team.ids.some((id) => !byID.has(id))
  )
    fail("Choose 15 different players from this season.");
  const squad = team.ids.map((id) => byID.get(id));
  if (counts(squad).some((n, i) => n !== positions[i]) || !legal(squad.slice(0, 11)) || squad[11].pos !== 1)
    fail("Check your formation and put the reserve goalkeeper first on the bench.");
  if (
    ![team.captain, team.vice].every((id) => team.ids.slice(0, 11).includes(id)) ||
    team.captain === team.vice
  )
    fail("Captain and vice-captain must be different starters.");
  if (
    (team.bank != null && !integer(team.bank)) ||
    (team.free != null && !integer(team.free, 5)) ||
    !integer(team.spent ?? 0) ||
    !integer(team.used ?? 0, 100)
  )
    fail("Check the bank, transfers and points deductions.");
  if (
    !Array.isArray(team.chips) ||
    team.chips.some((c) => !chips.includes(c)) ||
    (team.active && !chips.includes(team.active))
  )
    fail("Check available chips.");
  for (const p of squad)
    if (team.sell?.[p.id] != null && (!integer(team.sell[p.id], p.price) || !team.sell[p.id]))
      fail("A selling price must be positive and at most the market price.");
}
const total = (plans) => round(sum(plans, (p) => p.points));
async function plan(data, options = {}) {
  const { players, weeks } = data,
    byID = new Map(players.map((p) => [p.id, p]));
  const {
    team,
    mode = "standard",
    horizon = 1,
    hits = false,
    exclude = [],
    locked = [],
    start = [],
    captain,
  } = options;
  if (
    !["standard", "mine", "unlimited"].includes(mode) ||
    ![1, 3, 5].includes(horizon) ||
    typeof hits !== "boolean"
  )
    fail("Invalid planning settings.");
  for (const ids of [exclude, locked, start])
    if (!Array.isArray(ids) || ids.length > players.length || ids.some((id) => !byID.has(id)))
      fail("Check player selections.");
  validateTeam(team, byID);
  const starts = unique([...start, ...(captain ? [captain] : [])]),
    locks = unique([...locked, ...starts]);
  if (locks.some((id) => !byID.get(id)?.available || exclude.includes(id)))
    fail("A locked player is unavailable or excluded.");
  if (locks.length > 15 || starts.length > 11) fail("Too many locked players.");
  if (locks.some((id) => locks.filter((j) => byID.get(j).team === byID.get(id).team).length > 3))
    fail("A maximum of three players per club can be locked.");
  if (counts(locks.map((id) => byID.get(id))).some((n, i) => n > positions[i]))
    fail("Too many players locked in one position.");
  const posLocks = counts(starts.map((id) => byID.get(id)));
  if (posLocks[1] > 1 || sum([1, 2, 3, 4], (i) => Math.max(posLocks[i], minimum[i])) > 11)
    fail("These starting locks leave no valid formation. Release a starter.");
  const funds =
    team && team.bank != null && team.ids.every((id) => team.sell?.[id] != null)
      ? team.bank + sum(team.ids, (id) => team.sell[id])
      : null;
  if (mode === "mine" && funds == null) fail("Enter your bank balance and all selling prices for My budget.");
  const pool = players.filter((p) => !exclude.includes(p.id));
  const cap = mode === "unlimited" ? null : mode === "mine" ? funds : 1000;
  if (cap != null) {
    const cost = (p) => (mode === "mine" && team.ids.includes(p.id) ? team.sell[p.id] : p.price);
    const floor = sum([1, 2, 3, 4], (pos) => {
      const required = pool.filter((p) => p.pos === pos && locks.includes(p.id));
      const rest = pool
        .filter((p) => p.pos === pos && p.available && !locks.includes(p.id))
        .sort((a, b) => cost(a) - cost(b));
      if (required.length + rest.length < positions[pos])
        fail("Exclusions leave too few players in a position.");
      return sum(required, cost) + sum(rest.slice(0, positions[pos] - required.length), cost);
    });
    if (floor > cap)
      fail(
        "These locks need at least £" +
          (floor / 10).toFixed(1) +
          "m. Increase the budget or release a player.",
      );
  }
  const constraints = { locks, starts, captain };
  const standard = !locks.length && !exclude.length && mode !== "mine" && data[mode];
  const picks =
    standard || (await solve(pool, { ...constraints, cap, pricing: mode === "mine" ? team : null }))[0];
  const result = { revision: data.revision, gw: weeks[0], picks, chips: [], plans: [], warnings: [], funds };
  if (!team) return result;
  if (team.previousFreeHit)
    result.warnings.push("Last week’s Free Hit was temporary. Check that the restored squad is selected.");
  const squad = team.ids.map((id) => byID.get(id)),
    active = team.active || "",
    n = Math.min(horizon, weeks.length);
  result.current = lineup(squad.slice(0, 11), squad.slice(11), 0, active, team.captain, team.vice, true);
  const hold = Array.from({ length: n }, (_, i) => bestXI(squad, i, i ? "" : active));
  result.current.hit = hold[0].hit = team.spent || 0;
  result.current.points = round(result.current.points - result.current.hit);
  hold[0].points = round(hold[0].points - hold[0].hit);
  result.best = hold[0];
  result.holdTotal = total(hold);
  if (active && data.expiry && Object.keys(data.expiry).length && !data.expiry[active])
    fail("This chip is outside its availability window.");
  if (active === "freehit" && (weeks[0] === 1 || team.previousFreeHit))
    fail("Free Hit is unavailable in this gameweek.");
  if (funds == null || team.free == null) {
    result.warnings.push("Confirm bank, selling prices and free transfers to calculate affordable moves.");
    return result;
  }
  if (active === "freehit" && n > 1)
    result.warnings.push(
      "Free Hit lasts one week. Resume longer planning when your permanent squad returns.",
    );
  const base = { team, cap: funds, weeks: active === "freehit" ? 1 : n, hits, chip: active };
  if (active === "freehit") result.holdTotal = hold[0].points;
  const plans = await solve(players, base);
  result.plans = plans;
  if (
    total(plans) <= total(hold) + 0.18 * plans[0].moves.length &&
    !["freehit", "wildcard"].includes(active)
  ) {
    let free = team.free;
    result.plans = hold.map((p) => ({
      ...p,
      moves: [],
      bank: team.bank,
      free: Math.min(5, free++),
      hit: p.hit || 0,
    }));
  }
  result.total = total(result.plans);
  if (active || options.includeChips === false) return result;
  // Compare a permanent rebuild over at least three weeks, even when
  // ordinary transfer suggestions are scoped to the next deadline.
  const window = Math.min(weeks.length, Math.max(n, 3));
  let ordinary;
  const futureBaselines = new Map();
  for (const chip of unique(team.chips)) {
    if (data.expiry && Object.keys(data.expiry).length && !data.expiry[chip]) continue;
    const expiry = data.expiry?.[chip] ?? weeks.at(-1);
    if (expiry < weeks[0] || (chip === "freehit" && (weeks[0] === 1 || team.previousFreeHit))) continue;
    const temporary = chip === "freehit";
    const future = weeks.map((g, i) => ({ g, i })).filter((x) => x.i && x.g <= expiry);
    const permanent = chip === "wildcard";
    const span = permanent ? window : temporary ? 1 : n;
    const now = await solve(players, { ...base, chip, weeks: span });
    let baseline = result.total;
    if (permanent) {
      ordinary ||= window === n ? result.plans : await solve(players, { ...base, weeks: window });
      baseline = total(ordinary);
    }
    // A Free Hit comparison is explicitly for this week only. Its temporary
    // team is never fed into a following week's transfer plan.
    const gain = round(total(now) - (temporary ? result.plans[0].points : baseline));
    let later = null;
    for (const { g, i } of future) {
      let value;
      if (permanent) {
        if (i >= window) continue;
        const delayed = await solve(players, { ...base, chip, chipWeek: i, weeks: window });
        value = round(total(delayed) - baseline);
      } else {
        const projected = result.plans[Math.min(i, result.plans.length - 1)];
        const futureSquad = projected.ids.map((id) => byID.get(id));
        if (!futureBaselines.has(i)) futureBaselines.set(i, bestXI(futureSquad, i));
        const alternative = temporary
          ? (await solve(players, { ...base, offset: i, weeks: 1, chip }))[0]
          : bestXI(futureSquad, i, chip);
        value = round(alternative.points - futureBaselines.get(i).points);
      }
      if (!later || value > later.gain) later = { gw: g, gain: value };
    }
    result.chips.push({
      chip,
      pick: now[0],
      gain,
      span,
      later,
      expiry,
      use: gain > 0 && (!later || gain >= later.gain),
    });
  }
  result.chips.sort((a, b) => b.gain - a.gain);
  let chosen = false;
  for (const c of result.chips) {
    c.use = c.use && !chosen;
    chosen ||= c.use;
  }
  return result;
}
module.exports = { solve, plan, validateTeam, chips };
