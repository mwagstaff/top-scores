import Foundation
import SwiftUI
import Testing
import XCTest

@testable import Top_Scores

struct FantasyScoutTests {
  @MainActor @Test func friendlyAvailability() {
    #expect(scoutPlayLabel(1) == "Almost certain to play")
    #expect(scoutPlayLabel(0) == "Not expected to play")
    #expect(scoutPlayLabel(0.5) == "May play")
  }
  @Test func cachedPlansRespectManagerAndDeadline() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let disk = ScoutDisk(directory: directory)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let deadline = ISO8601DateFormatter().string(from: now.addingTimeInterval(86400))
    let pick = ScoutPick(
      ids: [1, 2], captain: 1, vice: 2, cost: 90, points: 10, benchPoints: 1, captainPoints: 4,
      formation: "3-5-2", hit: nil, bank: nil, free: nil, moves: nil, proven: nil)
    let data = ScoutSnapshot(
      season: "2026", revision: "r", updated: deadline, deadline: deadline, weeks: [14],
      warnings: [], players: [], standard: pick, unlimited: pick, result: nil, stale: false)
    let plan = ScoutPlan(
      revision: "r", picks: pick, current: pick, best: pick, plans: [pick], total: 10,
      holdTotal: 10, chips: [], warnings: [])
    let team = ScoutTeam(ids: [1, 2], captain: 1, vice: 2)
    await disk.write(
      ScoutSaved(data: data, team: team, source: "Test", plan: plan, saved: now), "first")
    let restored = await disk.read("first", now: now)
    #expect(restored?.plan?.current?.points == 10)
    #expect(restored?.team == team)
    let other = await disk.read("second", now: now)
    #expect(other == nil)
    let stale = await disk.read("first", now: now.addingTimeInterval(22000))
    #expect(stale?.team == nil && stale?.plan == nil && stale?.data.stale == true)
    let expired = await disk.read("first", now: now.addingTimeInterval(86400))
    #expect(expired == nil)
  }
  @Test func privateInputsRespectSellingPricesAndChipWindows() throws {
    let picks = (1...15).reversed().map { i in
      #"{"element":\#(i),"position":\#(i),"selling_price":54,"purchase_price":50,"is_captain":\#(i == 2),"is_vice_captain":\#(i == 4)}"#
    }.joined(separator: ",")
    let json = """
      {"picks":[\(picks)],"transfers":{"bank":7,"limit":4,"made":1,"cost":0},
       "chips":[{"name":"wildcard","status_for_entry":"available","start_event":20,"stop_event":38},
                {"name":"3xc","status_for_entry":"available","start_event":1,"stop_event":19}]}
      """
    let input = try JSONDecoder().decode(ScoutPrivateInput.self, from: Data(json.utf8))
    let team = try #require(input.team(for: 14))
    #expect(team.ids == Array(1...15))
    #expect(team.free == 3)
    #expect(team.bank == 7)
    #expect(team.sell["1"] == 54)
    let fallbackJSON = json.replacingOccurrences(of: "\"selling_price\":54,", with: "")
    let fallback = try JSONDecoder().decode(ScoutPrivateInput.self, from: Data(fallbackJSON.utf8))
    let derived = try #require(fallback.team(for: 14, prices: [1: 53, 2: 47]))
    #expect(derived.sell["1"] == 51 && derived.sell["2"] == 47 && derived.sell["3"] == nil)
    #expect(team.chips == ["3xc"])
    #expect(team.captain == 2 && team.vice == 4)
    let encoded = String(decoding: try JSONEncoder().encode(team), as: UTF8.self)
    #expect(!encoded.contains("purchase_price"))
  }

  @Test func editsSwapSlotsAndForgetOldSellingPrices() {
    var team = ScoutTeam(ids: Array(1...15), captain: 2, vice: 4, sell: ["2": 51])
    team.replace(1, with: 18)
    #expect(team.captain == 18 && team.sell["2"] == nil)
    team.replace(3, with: 13)
    #expect(team.ids[12] == 4 && team.vice == 13)
    #expect(Set(team.ids).count == 15)
    #expect(team.free == nil)
  }

  @Test func decodesPersonalPreviewAndMoves() throws {
    let pick =
      #"{"ids":[1,2],"captain":1,"vice":2,"cost":990,"points":65.4,"benchPoints":1,"captainPoints":7.1,"formation":"3-4-3","moves":[{"out":3,"in":2,"sale":50,"buy":51}]}"#
    let data = Data(
      #"{"revision":"test","picks":\#(pick),"plans":[\#(pick)],"chips":[],"warnings":[]}"#.utf8)
    let plan = try JSONDecoder().decode(ScoutPlan.self, from: data)
    #expect(plan.plans.first?.moves?.first?.incoming == 2)
    #expect(plan.picks.points == 65.4)
  }
}

final class ScoutRenderingTests: XCTestCase {
  @MainActor func testCompactPitchAndAccessibleList() throws {
    let positions = [1, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 1, 2, 2, 4]
    let names = [
      "Raya", "Gabriel", "Van Hecke", "Van Dijk", "Palmer", "Gibbs-White", "Rogers", "Wirtz",
      "Saka", "Haaland", "Watkins", "Sels", "Hall", "Thomas", "Barnes",
    ]
    let players = positions.indices.map { i in
      ScoutPlayer(
        id: i, code: 0, pos: positions[i], price: 60, name: names[i], full: names[i], club: "FC",
        confidence: "Medium", available: true, reasons: ["Five recent matches"],
        weekly: [.init(points: 4.5, play: 0.9)],
        details: [
          .init(
            gw: 15, minutes: 74, opponent: "NEW (H)", form: "WWDLW", opposition: "WDLDW", role: "",
            points: 4.5, clean: 0.34, win: 0.51, forecast: true, fallback: false,
            difficulty: 2 + i % 4)
        ])
    }
    let pick = ScoutPick(
      ids: Array(positions.indices), captain: 9, vice: 8, cost: 900, points: 55.1, benchPoints: 1.1,
      captainPoints: 4.5, formation: "3-5-2", hit: 0, bank: nil, free: nil, moves: nil, proven: true
    )
    let data = ScoutSnapshot(
      season: "2026", revision: "test", updated: "2026-12-04T12:00:00Z",
      deadline: "2026-12-05T11:00:00Z", weeks: [15], warnings: [], players: players, standard: pick,
      unlimited: pick, result: nil, stale: false)
    for (size, section) in [
      (DynamicTypeSize.large, nil as String?), (.accessibility2, nil), (.large, "Projected points"),
    ] {
      let store = ScoutStore()
      let transfer = ScoutPick(
        ids: pick.ids, captain: 9, vice: 8, cost: 900, points: 54.2, benchPoints: 1,
        captainPoints: 4.5, formation: "3-5-2", hit: 0, bank: 10, free: 1,
        moves: [.init(out: 12, sale: 55, buy: 55, incoming: 4, playerGain: 2, starts: true)],
        proven: true)
      store.plan = ScoutPlan(
        revision: "test", picks: pick, current: pick, best: pick, plans: [transfer], total: 54.2,
        holdTotal: 52, chips: [], warnings: [])
      store.request.team = ScoutTeam(ids: pick.ids, captain: 9, vice: 8)
      store.selection = "Recommended transfers"
      let view = ScoutBoard(store: store, data: data, archived: false, section: section)
        .padding(16).frame(width: 375).background(Color.black)
        .environment(\.colorScheme, .dark).environment(\.dynamicTypeSize, size)
      // Host UIKit-backed pickers and toggles so they appear in the attachment.
      let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
      let previous = scene.keyWindow
      let controller = UIHostingController(rootView: view)
      controller.safeAreaRegions = []
      controller.overrideUserInterfaceStyle = .dark
      let bounds = controller.sizeThatFits(in: CGSize(width: 375, height: 9000))
      let window = UIWindow(windowScene: scene)
      window.frame = CGRect(origin: .zero, size: bounds)
      window.rootViewController = controller
      window.makeKeyAndVisible()
      controller.view.frame = window.bounds
      controller.view.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      let image = UIGraphicsImageRenderer(size: bounds, format: format).image { _ in
        controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
      }
      window.isHidden = true
      previous?.makeKeyAndVisible()
      XCTAssertEqual(image.size.width, 375, accuracy: 1)
      XCTAssertGreaterThan(image.size.height, section == nil ? 600 : 400)
      let attachment = XCTAttachment(image: image)
      attachment.name = section ?? "Scout \(size)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }
}
