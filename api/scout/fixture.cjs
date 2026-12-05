exports.sample = (n = 60) => {
  const players = Array.from({ length: n }, (_, i) => ({
    id: i + 1,
    code: i + 1,
    name: "Player " + (i + 1),
    full: "Sample " + (i + 1),
    club: "T" + (i % 19),
    team: i % 19,
    pos: [1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4, 1][i % 15],
    price: 40 + (i % 54),
    available: true,
    weekly: Array.from({ length: 5 }, (_, w) => ({ points: 2 + ((i * 13 + w) % 24) / 5, play: 0.92 })),
    details: [],
    confidence: "Medium",
    reasons: ["Sample"],
    baselines: {},
  }));
  return {
    players,
    weeks: [15, 16, 17, 18, 19],
    revision: "test",
    deadline: "2026-12-12T12:00:00Z",
    updated: "2026-12-04T12:00:00Z",
    season: "2026",
    warnings: [],
  };
};
