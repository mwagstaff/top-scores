import CryptoKit
import Foundation
import Observation

@MainActor @Observable final class ScoutStore {
  var data: ScoutSnapshot?
  var archive: ScoutSnapshot?
  var history: ScoutHistory?
  var scores: [String: Int] = [:]
  var request = ScoutRequest()
  var preferences = ScoutRequest(advice: true, horizon: 3)
  var previewID: String?
  var adviceError = ""
  private var answer: ScoutAdvice?
  private var answered: ScoutRequest?
  var adviceInput: ScoutRequest {
    var input = preferences
    input.team = request.team
    input.revision = request.revision
    return input
  }
  var advice: ScoutAdvice? { answered == adviceInput ? answer : nil }
  var requestedID: String? {
    if let active = request.team?.active, ["wildcard", "freehit"].contains(active) {
      return active
    }
    return previewID
      ?? (preferences.wildcard == "now" ? "wildcard" : preferences.exact.map(String.init))
      ?? advice?.suggested
  }
  var preview: ScoutAdvice.Row? {
    advice?.rows.first { $0.id == requestedID } ?? advice?.rows.first { $0.id == advice?.suggested }
  }
  func accept(_ result: ScoutAdvice, for input: ScoutRequest) {
    guard input == adviceInput, result.revision == input.revision else { return }
    answer = result
    answered = input
  }
  func compare(_ base: String) async {
    let input = adviceInput
    adviceError = ""
    guard input.team != nil, data?.hasForecast == true else { return }
    do {
      try await Task.sleep(for: .milliseconds(160))
      for quick in [true, false] {
        var query = input
        query.quick = quick
        let result: ScoutAdvice = try await ScoutAPI.fetch(base, "/plan", plan: query)
        try Task.checkCancellation()
        accept(result, for: input)
        if result.pending != true { break }
      }
    } catch {
      if !Task.isCancelled && input == adviceInput { adviceError = error.localizedDescription }
    }
  }
  var plan: ScoutPlan?
  var source = ""
  var manual = false
  var message = ""
  var planError = ""
  var calculating = false
  var selection = "Scout picks"
  var retry = 0
  private var scope = ""
  private var restored = false
  private var lastRefresh = Date.distantPast
  private var completed: ScoutRequest?
  private var defaultComparison: (ScoutRequest, ScoutPlan)?
  private static func key(_ base: String, _ manager: Int?) -> String {
    SHA256.hash(data: Data("\(base)|\(manager ?? 0)".utf8)).map { String(format: "%02x", $0) }
      .joined()
  }
  func matches(_ base: String, _ manager: Int?) -> Bool { scope == Self.key(base, manager) }
  // Share the existing system refresh window. Only warm a previously used scope.
  static func backgroundRefresh(_ base: String) async {
    let manager = Int(UserDefaults.standard.string(forKey: "fantasy.managerEntryID") ?? "")
    guard await ScoutDisk.shared.contains(key(base, manager)), !Task.isCancelled else { return }
    let store = ScoutStore()
    await store.restore(base, manager: manager)
    guard !Task.isCancelled else { return }
    await store.refresh(base, manager: manager)
    guard !Task.isCancelled else { return }
    await store.calculate(base)
  }
  private func restore(_ base: String, manager: Int?) async {
    scope = Self.key(base, manager)
    if !restored {
      let saved = await ScoutDisk.shared.read(scope)
      guard !Task.isCancelled else { return }
      restored = true
      if data == nil, let saved {
        data = saved.data
        request.revision = saved.data.revision
        original = saved.team
        request.team = saved.team
        source = saved.source
        plan = saved.plan
        if let plan {
          completed = request
          defaultComparison = (request, plan)
        }
      }
    }
  }
  func warm(_ base: String, manager: Int?) async {
    await restore(base, manager: manager)
    while !Task.isCancelled {
      if Date().timeIntervalSince(lastRefresh) >= 115 { await refresh(base, manager: manager) }
      do { try await Task.sleep(for: .seconds(30)) } catch { return }
    }
  }
  private func save() async {
    guard let data, !scope.isEmpty else { return }
    var standard = ScoutRequest()
    standard.revision = data.revision
    standard.team = original
    if completed == standard, let plan { defaultComparison = (standard, plan) }
    let cached = defaultComparison?.0 == standard ? defaultComparison?.1 : nil
    await ScoutDisk.shared.write(
      ScoutSaved(data: data, team: original, source: source, plan: cached, saved: Date()), scope)
  }
  private var original: ScoutTeam?
  var current: ScoutSnapshot? { archive ?? data }
  func reset() {
    request.mode = "standard"
    request.locked = []
    request.start = []
    request.exclude = []
    request.captain = nil
    selection = "Scout picks"
  }
  func revert() {
    manual = false
    request.team = original
  }
  private func publishedManager(_ base: String, _ manager: Int?) async -> ScoutManager? {
    guard let manager else { return nil }
    return try? await ScoutAPI.fetch(base, "/manager/\(manager)")
  }
  func refresh(_ base: String, manager: Int?) async {
    defer { lastRefresh = Task.isCancelled ? .distantPast : Date() }
    message = ""
    async let published = publishedManager(base, manager)
    do {
      let new: ScoutSnapshot
      if var cached = data {
        let status: ScoutSnapshot.Status = try await ScoutAPI.fetch(base, "/status")
        if status.revision == cached.revision {
          cached.updated = status.updated
          cached.warnings = status.warnings
          cached.stale = status.stale
          new = cached
        } else {
          new = try await ScoutAPI.fetch(base)
        }
      } else {
        new = try await ScoutAPI.fetch(base)
      }
      try Task.checkCancellation()
      if data?.weeks.first != new.weeks.first || data?.season != new.season {
        preferences = ScoutRequest(advice: true, horizon: 3)
        previewID = nil
        request = ScoutRequest()
        manual = false
        plan = nil
        original = nil
        source = ""
        selection = "Scout picks"
      }
      data = new
      request.revision = new.revision
      if let manager, let gw = new.weeks.first {
        var input: ScoutTeam?
        if let auth = try? await FantasyAuthenticatedAPIClient().fetchCurrentTeam(entryID: manager),
          auth.entryID == manager,
          let t = auth.scout?.team(
            for: gw, prices: Dictionary(uniqueKeysWithValues: new.players.map { ($0.id, $0.price) })
          )
        {
          input = t
          source = "Current FPL squad"
          Task {
            await FantasyPreferenceSync.shared.publishScout(manager: manager, gameweek: gw, team: t)
          }
        }
        if let publicData = await published {
          scores = publicData.scores
          if input == nil {
            input = publicData.team
            source = "Published GW\(publicData.gw ?? 0) · Check changes and selling prices"
          }
        }
        try Task.checkCancellation()
        guard data?.revision == new.revision else { return }
        if input == nil, original != nil {
          throw ScoutAPI.Failure(error: "Could not refresh your team. Showing the saved squad.")
        }
        original = input
        if !manual { request.team = input }
      }
      await save()
    } catch {
      if !Task.isCancelled {
        message = error.localizedDescription
        scores = await published?.scores ?? scores
      }
    }
    do {
      let previous: ScoutHistory = try await ScoutAPI.fetch(base, "/history")
      try Task.checkCancellation()
      history = previous
      if let current = archive, let gw = current.weeks.first,
        let row = previous.rows.first(where: { $0.gw == gw && $0.season == current.season }),
        current.result == nil, row.score != nil
      {
        let updated: ScoutSnapshot = try await ScoutAPI.fetch(base, "/history/\(gw)")
        try Task.checkCancellation()
        if archive?.revision == current.revision { archive = updated }
      }
    } catch {
      if !Task.isCancelled && message.isEmpty {
        message = "Performance history is temporarily unavailable."
      }
    }
  }
  func show(_ row: ScoutHistory.Row, base: String) async {
    do {
      archive = try await ScoutAPI.fetch(base, "/history/\(row.gw)")
      selection = "Scout picks"
    } catch { message = error.localizedDescription }
  }
  func calculate(_ base: String) async {
    guard data?.hasForecast == true else { return }
    let input = request
    if input == completed, plan != nil, planError.isEmpty {
      calculating = false
      return
    }
    planError = ""
    if let (previous, value) = defaultComparison, previous == input {
      completed = input
      plan = value
      calculating = false
      return
    }
    guard !input.revision.isEmpty, input.team != nil || input.custom || input.mode == "mine" else {
      plan = nil
      calculating = false
      return
    }
    calculating = true
    defer { if !Task.isCancelled { calculating = false } }
    do {
      try await Task.sleep(for: .milliseconds(150))
      let value: ScoutPlan = try await ScoutAPI.fetch(base, "/plan", plan: input)
      try Task.checkCancellation()
      if input == request {
        plan = value
        completed = input
        await save()
      }
    } catch { if !Task.isCancelled { planError = error.localizedDescription } }
  }
}

// Only persist the default comparison. Manual scenarios and browser grants
// never enter the on-device cache. Each API and manager has its own file.
nonisolated struct ScoutSaved: Codable {
  var data: ScoutSnapshot
  var team: ScoutTeam?
  var source: String
  var plan: ScoutPlan?
  let saved: Date
}
actor ScoutDisk {
  static let shared = ScoutDisk()
  let directory: URL
  init(directory: URL = .cachesDirectory) { self.directory = directory }
  private func file(_ key: String) -> URL {
    directory.appendingPathComponent("scout-v1-" + key + ".json")
  }
  func contains(_ key: String) -> Bool { FileManager.default.fileExists(atPath: file(key).path) }
  func write(_ value: ScoutSaved, _ key: String) {
    try? JSONEncoder().encode(value).write(
      to: file(key), options: [.atomic, .completeFileProtection])
  }
  func read(_ key: String, now: Date = Date()) -> ScoutSaved? {
    guard let bytes = try? Data(contentsOf: file(key)),
      var saved = try? JSONDecoder().decode(ScoutSaved.self, from: bytes)
    else { return nil }
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard
      let deadline = parser.date(from: saved.data.deadline)
        ?? ISO8601DateFormatter().date(from: saved.data.deadline), deadline > now
    else {
      try? FileManager.default.removeItem(at: file(key))
      return nil
    }
    let age = now.timeIntervalSince(saved.saved)
    if age > 900 { saved.data.stale = true }
    if age > 21600 {
      saved.team = nil
      saved.plan = nil
      saved.source = ""
    }
    if saved.plan?.revision != saved.data.revision { saved.plan = nil }
    return saved
  }
}
