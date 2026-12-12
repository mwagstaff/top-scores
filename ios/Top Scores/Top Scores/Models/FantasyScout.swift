import Foundation

nonisolated struct ScoutTeam: Codable, Equatable {
  var ids: [Int]
  var captain: Int
  var vice: Int
  var bank: Int?
  var free: Int?
  var spent: Int?
  var used: Int?
  var sell: [String: Int] = [:]
  var chips: [String] = []
  var active: String?
  var previousFreeHit: Bool?
  mutating func replace(_ index: Int, with id: Int) {
    let old = ids[index]
    if let other = ids.firstIndex(of: id) { ids[other] = old } else { sell[String(old)] = nil }
    ids[index] = id
    if index < 11 && captain == old { captain = id }
    if index < 11 && vice == old { vice = id }
  }
}
nonisolated struct ScoutPrivateInput: Decodable {
  struct Pick: Codable {
    let element, position: Int
    let selling_price, purchase_price: Int?
    let is_captain, is_vice_captain: Bool
  }
  struct Transfers: Decodable { let bank, limit, made, cost: Int? }
  struct Chip: Codable {
    let name: String
    let status_for_entry: String?
    let start_event, stop_event: Int?
    let played_by_entry: [Int]?
  }
  let picks: [Pick]
  let transfers: Transfers?
  let chips: [Chip]?
  func team(for gw: Int, prices: [Int: Int] = [:]) -> ScoutTeam? {
    guard picks.count == 15, Set(picks.map(\.element)).count == 15,
      let captain = picks.first(where: { $0.is_captain }),
      let vice = picks.first(where: { $0.is_vice_captain })
    else { return nil }
    let relevant = (chips ?? []).filter {
      ($0.start_event ?? 1) <= gw && ($0.stop_event ?? 38) >= gw
    }
    let available = relevant.filter { $0.status_for_entry == "available" }.map(\.name)
    let active = relevant.first {
      ["active", "pending"].contains($0.status_for_entry ?? "")
        || $0.played_by_entry?.contains(gw) == true
    }?.name
    let free = transfers?.limit.map { min(5, max(0, $0 - (transfers?.made ?? 0))) }
    var sell = [String: Int]()
    for p in picks {
      if let sale = p.selling_price {
        sell[String(p.element)] = sale
      } else if let purchase = p.purchase_price, let market = prices[p.element] {
        sell[String(p.element)] = market - max(0, market - purchase + 1) / 2
      }
    }
    return ScoutTeam(
      ids: picks.sorted { $0.position < $1.position }.map(\.element), captain: captain.element,
      vice: vice.element, bank: transfers?.bank, free: free, spent: transfers?.cost,
      used: transfers?.made, sell: sell, chips: available, active: active,
      previousFreeHit: chips?.contains {
        $0.name == "freehit" && $0.played_by_entry?.contains(gw - 1) == true
      })
  }
}
nonisolated struct ScoutPlayer: Codable, Identifiable {
  struct Week: Codable { let points, play: Double }
  struct Fixture: Codable {
    let gw, minutes: Int
    let opponent, form, opposition, role: String
    let points, clean: Double
    let win: Double?
    let forecast, fallback: Bool
    var difficulty: Int? = nil
  }
  let id, code, pos, price: Int
  let name, full, club, confidence: String
  let available: Bool
  let reasons: [String]
  let weekly: [Week]
  let details: [Fixture]
}
nonisolated struct ScoutPick: Codable {
  struct Move: Codable {
    let out, sale, buy: Int
    let incoming: Int
    let playerGain: Double?
    let starts: Bool?
    enum CodingKeys: String, CodingKey {
      case out, sale, buy, playerGain, starts
      case incoming = "in"
    }
  }
  let ids: [Int]
  let captain, vice, cost: Int
  let points, benchPoints, captainPoints: Double
  let formation: String
  let hit, bank, free: Int?
  let moves: [Move]?
  let proven: Bool?
}
nonisolated struct ScoutSnapshot: Codable {
  struct Result: Codable {
    let score, captain: Int
    let actual: [String: Int]
    let used: [Int]
  }
  struct Status: Decodable {
    let revision, updated: String
    let warnings: [String]
    let stale: Bool
  }
  let season, revision: String
  var updated: String
  let deadline: String
  let weeks: [Int]
  var warnings: [String]
  let players: [ScoutPlayer]
  let standard, unlimited: ScoutPick
  let result: Result?
  var stale: Bool?

  var hasForecast: Bool {
    guard let gw = weeks.first else { return false }
    return players.contains { player in
      player.details.contains { $0.gw == gw && $0.forecast }
    }
  }
}
nonisolated struct ScoutPlan: Codable {
  struct Chip: Codable, Identifiable {
    struct Later: Codable {
      let gw: Int
      let gain: Double
    }
    let chip: String
    let gain: Double
    let span: Int
    let expiry: Int
    let use: Bool
    let pick: ScoutPick
    let later: Later?
    var id: String { chip }
  }
  let revision: String
  let picks: ScoutPick
  let current, best: ScoutPick?
  let plans: [ScoutPick]
  let total, holdTotal: Double?
  let chips: [Chip]
  let warnings: [String]
}
nonisolated struct ScoutRequest: Encodable, Equatable {
  var revision = ""
  var team: ScoutTeam?
  var mode = "standard"
  var quick = false
  var advice = false
  var exact: Int?
  var maxHit = 0
  var wildcard = "auto"
  var horizon = 1
  var hits = false
  var locked: [Int] = []
  var start: [Int] = []
  var exclude: [Int] = []
  var captain: Int?
  var custom: Bool { !locked.isEmpty || !start.isEmpty || !exclude.isEmpty || captain != nil }
}
nonisolated struct ScoutHistory: Decodable {
  struct Comparison: Codable {
    let scout, expert: Int?
    let retrospective: Bool
  }
  struct Total: Decodable {
    let scout, expert, weeks, retrospective: Int
  }
  let expertTotals: [String: Total]?

  struct Row: Codable, Identifiable {
    struct Accuracy: Codable {
      let n: Int
      let mae: Double?
    }
    let season: String
    let gw: Int
    let projected: Double
    let score, average, captainScore: Int?
    let errors: [String: Accuracy]?
    let experts: [String: Comparison]?
    var id: Int { gw }
  }
  let rows: [Row]
}
nonisolated struct ScoutManager: Decodable {
  let scores: [String: Int]
  let gw: Int?
  let team: ScoutTeam?
}

nonisolated enum ScoutAPI {
  struct Failure: Decodable, LocalizedError {
    let error: String
    var errorDescription: String? { error }
  }
  static func fetch<T: Decodable & Sendable>(
    _ base: String, _ path: String = "", plan: ScoutRequest? = nil
  ) async throws -> T {
    guard let url = URL(string: base)?.appendingPathComponent("fantasy/scout" + path) else {
      throw URLError(.badURL)
    }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 65)
    if let plan {
      request.httpMethod = "POST"
      request.httpBody = try JSONEncoder().encode(plan)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    try Task.checkCancellation()
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw (try? JSONDecoder().decode(Failure.self, from: data))
        ?? Failure(error: "Scout is temporarily unavailable.")
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
}

nonisolated struct ScoutPitchSelection: Decodable {
  let gw: Int
  let deadline: String
  let ids: [Int]
  let captain: Int
  let vice: Int
  let cost: Int

  func picks(for week: FantasyGameweek) -> FantasyPicksResponse? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    func date(_ text: String) -> Date? {
      fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
    guard gw == week.id, let locked = date(deadline), locked == week.deadlineTime.flatMap(date),
          ids.count == 15, Set(ids).count == 15, captain != vice,
          ids.prefix(11).contains(captain), ids.prefix(11).contains(vice) else { return nil }
    return FantasyPicksResponse(
      picks: ids.enumerated().map { index, id in
        FantasyPick(element: id, position: index + 1, multiplier: index >= 11 ? 0 : (id == captain ? 2 : 1),
                    isCaptain: id == captain, isViceCaptain: id == vice, elementType: nil)
      },
      entryHistory: FantasyEntryHistory(event: gw, points: 0, rank: nil, overallRank: nil,
                                        eventTransfersCost: 0, pointsOnBench: nil, teamValue: cost))
  }

  static func comparison(own: Int, scout: Int) -> String {
    let gap = abs(own - scout)
    if gap == 0 { return "You and the Scout are level" }
    return "\(own > scout ? "You lead the Scout" : "The Scout leads you") by \(gap) point\(gap == 1 ? "" : "s")"
  }
}

nonisolated struct ScoutAdvice: Decodable {
  struct Row: Decodable, Identifiable {
    let id, label: String
    let pick: ScoutPick
    let next, extra: Int
    let weekly: [Double]
    let total, gain: Double
    let allowed: Bool
  }
  let revision: String
  let span: Int
  let rows: [Row]
  let current, best: ScoutPick
  let pending: Bool?
  let suggested, timing, detail, deadline, reason, summary: String?
  let expiry: Int?
  let notes: [String]
}
