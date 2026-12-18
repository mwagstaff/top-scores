import Foundation
import SwiftUI
import Testing
import XCTest

@testable import Top_Scores

struct FantasyScoutTests {
  @MainActor @Test func sharedMidfieldersKeepTheirPitchSlots() {
    // Groß, Rudoni, Wirtz and Barnes stay put when Dango enters for Fernandes.
    #expect(alignScoutRow([6, 1, 2, 3, 5], previous: [1, 2, 3, 4, 5]) == [1, 2, 3, 6, 5])
    #expect(alignScoutRow([8, 3, 1], previous: [1, 2, 3, 4, 5]) == [1, 3, 8])
  }

  @Test func lockedPitchUsesOnlyMatchingDeadlineAndKeepsBenchOrder() throws {
    let team = ScoutPitchSelection(gw: 14, deadline: "2026-12-05T11:00:00.000Z",
                                   ids: Array(1...15), captain: 9, vice: 4, cost: 998)
    func week(_ year: Int) -> FantasyGameweek {
      FantasyGameweek(id: 14, name: nil, isCurrent: true, isNext: false, finished: false,
                      deadlineTime: "\(year)-12-05T11:00:00Z")
    }
    #expect(team.picks(for: week(2025)) == nil)
    let picks = try #require(team.picks(for: week(2026)))
    #expect(picks.picks[8].multiplier == 2)
    #expect(picks.picks[3].isViceCaptain)
    #expect(picks.picks.suffix(4).map(\.element) == [12, 13, 14, 15])
    #expect(picks.picks.suffix(4).allSatisfy { $0.multiplier == 0 })
    #expect(picks.entryHistory.teamValue == 998)
    #expect(ScoutPitchSelection.comparison(own: 9, scout: 16) == "The Scout leads you by 7 points")
    #expect(ScoutPitchSelection.comparison(own: 1, scout: 0) == "You lead the Scout by 1 point")
    #expect(ScoutPitchSelection.comparison(own: -1, scout: -1) == "You and the Scout are level")
  }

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
  @MainActor func testShortScoutScreenSupportsPullToRefresh() async throws {
    let store = ScoutStore()
    let host = UIHostingController(rootView: NavigationStack {
      FantasyScoutView(base: "http://127.0.0.1:1", manager: nil, store: store)
    })
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = host
    window.isHidden = false
    defer { window.isHidden = true }
    func refreshScroll(_ view: UIView) -> UIScrollView? {
      if let scroll = view as? UIScrollView, scroll.refreshControl != nil { return scroll }
      for child in view.subviews {
        if let scroll = refreshScroll(child) { return scroll }
      }
      return nil
    }
    for _ in 0..<30 where refreshScroll(host.view) == nil {
      try await Task.sleep(for: .milliseconds(50))
    }
    let scroll = try XCTUnwrap(refreshScroll(host.view))
    XCTAssertTrue(scroll.alwaysBounceVertical)
    let control = try XCTUnwrap(scroll.refreshControl)
    control.beginRefreshing()
    control.sendActions(for: .valueChanged)
    for _ in 0..<40 where store.message.isEmpty {
      try await Task.sleep(for: .milliseconds(50))
    }
    // The deliberately closed loopback port proves the refresh reached the store.
    XCTAssertFalse(store.message.isEmpty)
  }

  @MainActor func testExpertComparisonsAndLegacyHistory() throws {
    let json = #"""
      {"rows":[{"season":"2026","gw":14,"projected":61,"score":63,"experts":{
        "FFScout":{"scout":44,"expert":0,"retrospective":true},"PL":{"retrospective":false}}}],
       "expertTotals":{"FFScout":{"weeks":1,"scout":44,"expert":0,"retrospective":1}}}
      """#
    let history = try JSONDecoder().decode(ScoutHistory.self, from: Data(json.utf8))
    let weekly = try XCTUnwrap(history.rows.first?.experts)
    XCTAssertEqual(weekly["FFScout"]?.expert, 0)
    XCTAssertNil(weekly["PL"]?.expert)
    XCTAssertEqual(history.expertTotals?["FFScout"]?.weeks, 1)
    let old = #"{"rows":[{"season":"2026","gw":14,"projected":61}]}"#
    XCTAssertNil(try JSONDecoder().decode(ScoutHistory.self, from: Data(old.utf8)).expertTotals)
    for size in [DynamicTypeSize.large, .accessibility2] {
      let view = VStack {
        ScoutExpertScores(totals: history.expertTotals)
        Divider()
        ScoutExpertScores(weekly: weekly)
      }.padding().frame(width: 320).background(Color(uiColor: .systemBackground))
        .environment(\.colorScheme, size.isAccessibilitySize ? .dark : .light)
        .environment(\.dynamicTypeSize, size)
      let image = try XCTUnwrap(ImageRenderer(content: view).uiImage)
      XCTAssertEqual(image.size.width, 320, accuracy: 1)
      let attachment = XCTAttachment(image: image)
      attachment.name = "Expert comparisons \(size)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }

  @MainActor func testWaitingArtworkAndDynamicType() throws {
    XCTAssertNotNil(UIImage(named: "scout-stands"))
    for size in [DynamicTypeSize.large, .accessibility2] {
      let view = ScoutWaitingView(week: 15).frame(width: 343)
        .environment(\.dynamicTypeSize, size)
      let image = try XCTUnwrap(ImageRenderer(content: view).uiImage)
      XCTAssertEqual(image.size.width, 343, accuracy: 1)
      XCTAssertGreaterThan(image.size.height, 360)
      // A bundled PNG can load in UIKit yet be missing from the rendered SwiftUI card.
      // The top 200 points must contain bright blue artwork above the heading.
      let card = try XCTUnwrap(CIImage(image: image))
      let art = CGRect(x: 20, y: card.extent.maxY - 210, width: 303, height: 190)
      let brightest = card.applyingFilter("CIAreaMaximum", parameters: [kCIInputExtentKey: CIVector(cgRect: art)])
      var pixel = [UInt8](repeating: 0, count: 4)
      CIContext().render(brightest, toBitmap: &pixel, rowBytes: 4, bounds: brightest.extent,
                         format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
      XCTAssertGreaterThan(pixel[2], 180)
      let attachment = XCTAttachment(image: image)
      attachment.name = "Waiting \(size)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }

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
    XCTAssertTrue(data.hasForecast)
    let later = ScoutSnapshot(
      season: data.season, revision: "later", updated: data.updated, deadline: data.deadline,
      weeks: [14, 15], warnings: [], players: players, standard: pick, unlimited: pick, result: nil)
    XCTAssertFalse(later.hasForecast)
    for (size, section, width) in [
      (DynamicTypeSize.large, nil as String?, CGFloat(375)), (.accessibility2, nil, 375), (.large, "Projected points", 375), (.large, nil, 1100),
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
      store.request.revision = data.revision
      let row = ScoutAdvice.Row(id:"1",label:"1 transfer",pick:transfer,next:1,extra:0,
        weekly:[54.2],total:54.2,gain:2,allowed:true)
      let advice = ScoutAdvice(revision:data.revision,span:1,rows:[row],current:pick,best:pick,
        pending:nil,suggested:"1",timing:"Hold and reassess",detail:nil,deadline:nil,reason:nil,summary:nil,expiry:19,notes:[])
      let original = store.adviceInput
      store.preferences.horizon = 5
      store.accept(advice,for:original)
      XCTAssertNil(store.preview)
      store.accept(advice,for:store.adviceInput)
      XCTAssertEqual(store.preview?.pick.moves?.first?.incoming,4)
      store.selection = "Recommended changes"
      let view = ScoutBoard(store: store, data: data, archived: false, section: section)
        .padding(16).frame(width: width)
        .environment(\.horizontalSizeClass, width > 800 ? .regular : .compact).background(Color.black)
        .environment(\.colorScheme, .dark).environment(\.dynamicTypeSize, size)
      // Host UIKit-backed pickers and toggles so they appear in the attachment.
      let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
      let previous = scene.keyWindow
      let controller = UIHostingController(rootView: view)
      controller.safeAreaRegions = []
      controller.overrideUserInterfaceStyle = .dark
      let bounds = controller.sizeThatFits(in: CGSize(width: width, height: 9000))
      let window = UIWindow(windowScene: scene)
      window.frame = CGRect(origin: .zero, size: bounds)
      window.rootViewController = controller
      window.makeKeyAndVisible()
      controller.view.frame = window.bounds
      controller.view.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      let image = UIGraphicsImageRenderer(size: bounds, format: format).image { context in
        // Tall accessibility snapshots can exceed the simulator window backing surface.
        controller.view.layer.render(in: context.cgContext)
      }
      window.isHidden = true
      previous?.makeKeyAndVisible()
      XCTAssertEqual(image.size.width, width, accuracy: 1)
      XCTAssertGreaterThan(image.size.height, section == nil ? 600 : 400)
      let attachment = XCTAttachment(image: image)
      attachment.name = section ?? "Scout \(size) \(width)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }
}
