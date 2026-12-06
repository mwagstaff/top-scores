// Mirror FantasyExpectedPointsEstimator on iOS. Official projections cover a whole
// gameweek, so divide them across its fixtures before blending with the match model.
export function projectedFixtures(bootstrap, player, summary) {
  const recent = summary.history.slice(-5);
  const minutes = recent.reduce((sum, h) => sum + h.minutes, 0);
  const average = recent.length ? minutes / recent.length : 75;
  const fallback = Math.max(0, Number(player.points_per_game || 0) * 0.65 + Number(player.form || 0) * 0.35);
  const observed = minutes ? (recent.reduce((sum, h) => sum + h.total_points, 0) * 90) / minutes : fallback;
  const teams = new Map(bootstrap.teams.map((t) => [t.id, t]));
  const current = bootstrap.events.find((e) => e.is_current)?.id;
  const next = bootstrap.events.find((e) => e.is_next)?.id;
  function strength(team, key, inverse) {
    const value = teams.get(team)?.[key];
    if (!(value > 0)) return 1;
    const values = bootstrap.teams.map((t) => t[key]).filter((v) => v > 0);
    const mean = values.reduce((a, b) => a + b, 0) / values.length;
    return Math.max(0.75, Math.min(1.25, inverse ? mean / value : value / mean));
  }
  const played = new Set(summary.history.map((h) => h.fixture));
  const scheduled = summary.fixtures
    .filter((f) => !f.finished && !played.has(f.id))
    .sort(
      (a, b) => (a.event || 99) - (b.event || 99) || (a.kickoff_time || '~').localeCompare(b.kickoff_time || '~'),
    );
  const rows = scheduled.map((f) => {
    const chance = f.event === current ? player.chance_of_playing_this_round : player.chance_of_playing_next_round;
    const multiplier =
      (Math.min(90, (average * (chance ?? 100)) / 100) / 90) *
      ([1, 0.92, 0.96, 1.05, 1.08][player.element_type] ?? 1) *
      ([1, 1.18, 1.09, 1, 0.92, 0.82][f.difficulty] ?? 1) *
      strength(player.team, f.is_home ? 'strength_attack_home' : 'strength_attack_away', false) *
      strength(
        f.is_home ? f.team_a : f.team_h,
        f.is_home ? 'strength_defence_away' : 'strength_defence_home',
        true,
      );
    const official = f.event === current ? player.ep_this : f.event === next ? player.ep_next : null;
    const count =
      scheduled.filter((other) => other.event === f.event).length +
      summary.history.filter((h) => h.round === f.event).length;
    return { f, multiplier, projection: official == null ? null : Number(official) / count };
  });
  return rows.map(({ f, multiplier, projection }, index) => {
    if (!f.event) return { ...f, xp: null };
    const anchor = rows
      .filter((r) => r.projection > 0 && r.multiplier > 0)
      .sort((a, b) => Math.abs(a.f.event - f.event) - Math.abs(b.f.event - f.event))[0];
    const baseline =
      !minutes && !fallback && projection == null && anchor
        ? anchor.projection / anchor.multiplier
        : [0, 3.2, 3.4, 3.8, 4][player.element_type];
    const model = Math.max(0, minutes || fallback ? observed : baseline) * multiplier;
    const estimate = projection == null ? model : 0.7 * projection + 0.3 * model;
    return {
      ...f,
      xp: Math.round(Math.min(20, Math.max(0, estimate * Math.max(0.85, 1 - index * 0.02))) * 10) / 10,
    };
  });
}
