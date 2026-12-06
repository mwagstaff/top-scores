import Charts
import SwiftUI

private func pts(_ n: Double) -> String { String(format: "%.1f", n) }
private func gain(_ n: Double) -> String { String(format: "%+.1f", n) }
private func price(_ n: Int) -> String { "£" + pts(Double(n) / 10) + "m" }
private func pct(_ n: Double) -> String { "\(Int((n*100).rounded()))%" }
func scoutPlayLabel(_ p: Double) -> String {
  switch p {
  case 0.95...: "Almost certain to play"
  case 0.8...: "Very likely to play"
  case 0.6...: "Likely to play"
  case 0.4...: "May play"
  case ...0: "Not expected to play"
  default: "Unlikely to play"
  }
}
private func chip(_ code: String) -> String { FantasyChip(code: code).displayName }
private let codes = ["3xc", "bboost", "freehit", "wildcard"]
private func stamp(_ s: String) -> Date? {
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
}
private struct Choice: Identifiable {
  let id: String
  let pick: ScoutPick
  var week = 0
}
struct FantasyScoutView: View {
  let base: String
  let manager: Int?
  @Bindable var store: ScoutStore
  @State private var performance = false
  @State private var page: String?

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if !store.message.isEmpty { Text(store.message).foregroundStyle(.yellow) }
          if performance || store.archive != nil {
            ScoutPerformance(history: store.history, scores: store.scores) { row in
              Task {
                await store.show(row, base: base)
                performance = false
              }
            }
          }
          if !performance, let data = store.current {
            if store.archive == nil && (stamp(data.deadline) ?? .distantFuture) < Date() {
              Text("Deadline passed. Waiting for the next gameweek.")
            } else if store.archive == nil, !data.hasForecast, let week = data.weeks.first {
              if let deadline = stamp(data.deadline) {
                Text("Deadline " + deadline.formatted(date: .abbreviated, time: .shortened))
                  .font(.footnote).foregroundStyle(.secondary)
              }
              ScoutWaitingView(week: week)
            } else {
              ScoutBoard(
                store: store, data: data, archived: store.archive != nil,
                openSection: { page = $0 }
              ).id(data.deadline)
            }
          } else if !performance && store.message.isEmpty {
            ProgressView("Loading Scout…")
          }
        }.padding().frame(maxWidth: 740, alignment: .leading)
      }
      .scrollBounceBehavior(.always, axes: .vertical)
      .accessibilityAction(named: "Refresh") {
        Task { await store.refresh(base, manager: manager) }
      }
      .onChange(of: store.selection) { _, _ in proxy.scrollTo("scoutPitch", anchor: .top) }
        .onChange(of: store.archive?.revision) { _, value in
          if value != nil { proxy.scrollTo("scoutPitch", anchor: .top) }
        }
    }.background(FootballVisualStyle.pageBackground.ignoresSafeArea())
      .navigationTitle(store.current.map { "Scout · GW\($0.weeks.first ?? 0)" } ?? "Scout")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(performance || store.archive != nil ? "Upcoming" : "Performance") {
            performance = !performance && store.archive == nil
            store.archive = nil
            store.selection = "Scout picks"
          }
        }
      }
      .navigationDestination(item: $page) { title in
        ScrollView {
          if let current = store.data, current.hasForecast {
            ScoutBoard(store: store, data: current, archived: false, section: title)
              .padding().frame(maxWidth: 740, alignment: .leading)
          }
        }.background(FootballVisualStyle.pageBackground.ignoresSafeArea())
          .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
          .toolbar(.visible, for: .navigationBar)
      }
      .onChange(of: store.data?.hasForecast) { _, ready in if ready != true { page = nil } }
      .onChange(of: store.data?.deadline) { _, _ in page = nil }
      .refreshable { await store.refresh(base, manager: manager) }
      .task(id: store.retry) { if store.retry > 0 { await store.calculate(base) } }
  }
}
struct ScoutWaitingView: View {
  private static let artwork = UIImage(named: "scout-stands")
  let week: Int
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    VStack(spacing: 18) {
      if let artwork = Self.artwork {
        Image(uiImage: artwork).resizable().scaledToFit()
          .overlay {
            if !reduceMotion && scenePhase == .active {
              GeometryReader { bounds in
                let width = bounds.size.width
                let height = bounds.size.height
                lights([0.60, 0.69], y: 0.24, width: width, height: height,
                       diameter: 0.16, duration: 2.6, colour: .white)
                lights([0.18, 0.82], y: 0.51, width: width, height: height,
                       diameter: 0.22, duration: 3.7, colour: .mint.opacity(0.7))
              }
            }
          }
          .frame(maxWidth: 352).accessibilityHidden(true)
      }
      VStack(spacing: 8) {
        Text("The Scout is in the stands").font(.title2.bold())
          .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        Text("Our Scout is watching this week’s matches and taking notes. Check back closer to Gameweek \(week) for the latest picks.")
          .foregroundStyle(Color(red: 0.72, green: 0.78, blue: 0.86))
          .fixedSize(horizontal: false, vertical: true)
      }
      Button("Back to FPL") { dismiss() }.buttonStyle(.bordered).controlSize(.large)
    }
    .multilineTextAlignment(.center).padding(20).frame(maxWidth: .infinity)
    .background(Color(red: 0.039, green: 0.082, blue: 0.129))
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.12)))
    .environment(\.colorScheme, .dark)
  }

  // Positions are fractions of the illustration so the lights stay aligned on iPad and iPhone.
  private func lights(_ xs: [CGFloat], y: CGFloat, width: CGFloat, height: CGFloat,
                      diameter: CGFloat, duration: Double, colour: Color) -> some View {
    ZStack {
      ForEach(xs, id: \.self) { x in
        Circle().fill(RadialGradient(colors: [colour, .mint.opacity(0.32), .clear],
                                    center: .center, startRadius: 0, endRadius: width * diameter / 2))
          .frame(width: width * diameter, height: width * diameter)
          .position(x: width * x, y: height * y)
      }
    }
    .phaseAnimator([false, true]) { view, bright in
      view.opacity(bright ? 0.85 : 0)
    } animation: { _ in .easeInOut(duration: duration) }
  }
}

#Preview("Scout waiting") { ScoutWaitingView(week: 15).padding() }

struct ScoutBoard: View {
  @Bindable var store: ScoutStore
  let data: ScoutSnapshot
  let archived: Bool
  var openSection: (String) -> Void = { _ in }
  var section: String? = nil
  @Environment(\.dismiss) private var dismiss
  @State private var detail: ScoutPlayer?
  @State private var searching = false
  @State private var pendingDetail: ScoutPlayer?
  @State private var editing = false
  @State private var table = false

  private func choose(_ title: String) {
    store.selection = title
    if section != nil { dismiss() }
  }
  private var primary: [Choice] {
    choices.filter {
      ["Scout picks", "Your team", "Best existing XI", "Recommended transfers"].contains($0.id)
    }
  }
  private func short(_ id: String) -> String {
    [
      "Scout picks": "Scout", "Your team": "Mine", "Best existing XI": "Best XI",
      "Recommended transfers": "Transfers",
    ][id] ?? id
  }
  @Environment(\.dynamicTypeSize) private var size
  private var plan: ScoutPlan? {
    archived || !store.planError.isEmpty || store.plan?.revision != data.revision ? nil : store.plan
  }
  private var players: [Int: ScoutPlayer] {
    Dictionary(uniqueKeysWithValues: data.players.map { ($0.id, $0) })
  }
  private func name(_ id: Int) -> String { data.players.first { $0.id == id }?.name ?? "Unknown" }
  private var scout: ScoutPick {
    if archived { return data.standard }
    if store.request.custom || store.request.mode == "mine" { return plan?.picks ?? data.standard }
    return store.request.mode == "unlimited" ? data.unlimited : data.standard
  }
  private var choices: [Choice] {
    var list = [Choice(id: "Scout picks", pick: scout)]
    if let p = plan {
      if let current = p.current { list.append(Choice(id: "Your team", pick: current)) }
      if let best = p.best { list.append(Choice(id: "Best existing XI", pick: best)) }
      for (i, item) in p.plans.enumerated() {
        list.append(
          Choice(id: i == 0 ? "Recommended transfers" : "GW\(data.weeks[i])", pick: item, week: i))
      }
      for c in p.chips { list.append(Choice(id: chip(c.chip), pick: c.pick)) }
    }
    return list
  }
  private var selected: Choice { choices.first { $0.id == store.selection } ?? choices[0] }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let section {
        switch section {
        case "Projected points": comparison
        case "Transfer planner": transfers
        case "Captain and chips":
          captains
          chipSection
        default: controls
        }
      } else {
        if !archived && primary.count > 1 {
          if size.isAccessibilitySize {
            Picker("Line-up", selection: $store.selection) {
              ForEach(choices) { Text($0.id).tag($0.id) }
            }.pickerStyle(.menu)
          } else {
            HStack(spacing: 3) {
              ForEach(primary) { option in
                Button {
                  choose(option.id)
                } label: {
                  VStack(spacing: 2) {
                    Text(short(option.id)).font(.caption.bold()).lineLimit(1).minimumScaleFactor(
                      0.75)
                    Text(pts(option.pick.points)).font(.headline.monospacedDigit())
                  }.frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(selected.id == option.id ? Color.black : .white)
                    .background(
                      selected.id == option.id ? Color.mint : Color.white.opacity(0.11),
                      in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).accessibilityLabel(
                  option.id + ", " + pts(option.pick.points) + " projected points"
                ).accessibilityAddTraits(selected.id == option.id ? .isSelected : [])
              }
            }
          }
        }
        pitch
        if let r = data.result {
          Text("Actual \(r.score) · Scoring captain \(name(r.captain)) · ✓ Counted")
        }
        if !archived {
          if !store.planError.isEmpty {
            Text(store.planError).foregroundStyle(.yellow)
            Button("Retry") { store.retry += 1 }
          }
          if data.stale == true {
            Text("Saved forecast · Refresh for the latest picks").foregroundStyle(.yellow)
          }
          if !data.warnings.isEmpty || !(plan?.warnings.isEmpty ?? true) {
            Button("Review planning notes", systemImage: "exclamationmark.triangle") {
              openSection("Squad settings")
            }
          }
          if store.request.team == nil {
            Button("Add your squad to compare", systemImage: "person.badge.plus") { editing = true }
              .buttonStyle(.bordered)
          }
          VStack(spacing: 0) {
            destination("Projected points", "chart.bar.fill")
            Divider()
            destination("Transfer planner", "arrow.left.arrow.right")
            Divider()
            destination("Captain and chips", "star.fill")
            Divider()
            destination("Squad settings", "slider.horizontal.3")
          }.padding(.horizontal).background(
            .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        }
        if let date = stamp(data.deadline) {
          Text(
            (archived ? "Locked " : "Deadline ")
              + date.formatted(date: .abbreviated, time: .shortened)
          ).font(.footnote)
        }
        if let date = stamp(data.updated) {
          Text("Updated " + date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }.id("scoutPitch")

      .sheet(item: $detail) { p in
        ScoutAnalysis(player: p, players: data.players, archived: archived, store: store)
      }
      .sheet(
        isPresented: $searching,
        onDismiss: {
          detail = pendingDetail
          pendingDetail = nil
        }
      ) {
        NavigationStack {
          ScoutSearch(players: data.players) { p in
            pendingDetail = p
            searching = false
          }.navigationTitle("Find player").toolbar { Button("Close") { searching = false } }
        }
      }
      .sheet(isPresented: $editing) {
        ScoutEditor(
          players: data.players,
          team: store.request.team
            ?? ScoutTeam(
              ids: data.standard.ids, captain: data.standard.captain, vice: data.standard.vice)
        ) { team in
          store.manual = true
          store.request.team = team
        }
      }
  }
  @ViewBuilder var controls: some View {
    Picker("Scout budget", selection: $store.request.mode) {
      Text("£100m").tag("standard")
      Text("My budget").tag("mine")
      Text("Unlimited").tag("unlimited")
    }.pickerStyle(.segmented).onChange(of: store.request.mode) { _, _ in
      store.selection = "Scout picks"
    }
    HStack {
      Button("Find player", systemImage: "magnifyingglass") { searching = true }
      Spacer()
      Button("Reset Scout picks") { store.reset() }
    }
    if store.request.custom {
      let r = store.request
      Text(
        (r.locked.map { "Keep " + name($0) } + r.start.map { "Start " + name($0) }
          + r.exclude.map { "Exclude " + name($0) }
          + (r.captain.map { ["Captain " + name($0)] } ?? [])).joined(separator: " · ")
      ).font(.caption)
    }
    if data.stale == true { Text("Showing the last available forecast.").foregroundStyle(.yellow) }
    ForEach(data.warnings + (plan?.warnings ?? []), id: \.self) {
      Text($0).font(.footnote).foregroundStyle(.secondary)
    }
    if store.calculating {
      HStack {
        ProgressView()
        Text("Updating recommendations…").font(.footnote)
      }
    }
    if !store.planError.isEmpty {
      Text(store.planError + " Showing the last available selection.").foregroundStyle(.yellow)
      Button("Retry") { store.retry += 1 }
    }
    Text(
      store.manual
        ? "Manual preview"
        : store.source.isEmpty
          ? "Enter a squad or link an FPL team for personal recommendations." : store.source
    ).font(.footnote)
    HStack {
      Button("Edit planning inputs") { editing = true }
      if store.manual { Button("Discard edits") { store.revert() } }
    }
  }
  func destination(_ title: String, _ icon: String) -> some View {
    Button {
      openSection(title)
    } label: {
      HStack {
        Image(systemName: icon).foregroundStyle(.mint).frame(width: 24)
        Text(title)
        Spacer()
        Image(systemName: "chevron.right").foregroundStyle(.secondary)
      }
      .frame(minHeight: 50).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  @ViewBuilder var comparison: some View {
    let maximum = max(1, primary.map { $0.pick.points }.max() ?? 1)
    if plan?.current == nil { Button("Edit your squad to compare") { editing = true } }
    ForEach(primary) { option in
      let delta = option.pick.points - (plan?.current?.points ?? option.pick.points)
      let color: Color = option.id == "Scout picks" ? .mint : .cyan
      Button {
        choose(option.id)
      } label: {
        VStack(alignment: .leading, spacing: 9) {
          HStack {
            Text(option.id).font(.headline)
            Spacer()
            Image(systemName: "chevron.right").font(.caption)
          }
          HStack(alignment: .firstTextBaseline) {
            Text(pts(option.pick.points)).font(
              .system(.largeTitle, design: .rounded, weight: .bold)
            ).foregroundStyle(color)
            Text("pts").foregroundStyle(.secondary)
            Spacer()
            if plan?.current != nil && option.id != "Your team" {
              Text(gain(delta) + " vs you").font(.subheadline.bold()).foregroundStyle(
                delta < 0 ? Color.orange : .mint)
            }
          }.monospacedDigit()
          ProgressView(value: max(0, option.pick.points), total: maximum).tint(color)
          Text(option.pick.formation + " · Captain " + name(option.pick.captain)).font(.caption)
            .foregroundStyle(.secondary)
        }.padding().background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
      }.buttonStyle(.plain)
    }
    Text("Selected line-up · " + selected.id).font(.headline)
    let p = selected.pick
    LabeledContent("Extra captain points", value: pts(p.captainPoints))
    LabeledContent("Expected bench points", value: pts(p.benchPoints))
    LabeledContent("Transfer deductions", value: String(p.hit ?? 0))
    Text("Totals include captain fallback and automatic substitutions.").font(.footnote)
      .foregroundStyle(.secondary)
    if p.proven == false {
      Text("Best feasible squad found within the search time.").font(.caption)
    }
  }
  @ViewBuilder var pitch: some View {
    let p = selected.pick
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text(selected.id).font(.headline)
        Text(p.formation + " · " + price(p.cost)).font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      Button {
        openSection("Projected points")
      } label: {
        Text(pts(p.points) + " pts").font(.headline.monospacedDigit()).foregroundStyle(.mint)
      }.disabled(archived)
      if store.calculating && !archived { ProgressView().controlSize(.small) }
      if !size.isAccessibilitySize {
        Button(table ? "Pitch" : "Table", systemImage: table ? "sportscourt" : "list.bullet") {
          table.toggle()
        }.labelStyle(.iconOnly).frame(minWidth: 36, minHeight: 44)
      }
    }
    ScoutPitch(
      data: data, choice: selected, players: players, table: table || size.isAccessibilitySize
    ) { detail = $0 }
    if let changes = p.moves, !changes.isEmpty {
      ForEach(changes, id: \.out) { move in
        Label(
          name(move.incoming) + " in for " + name(move.out), systemImage: "arrow.up.circle.fill"
        ).foregroundStyle(.mint).font(.subheadline.bold())
      }
    }
  }
  @ViewBuilder func moves(_ p: ScoutPick) -> some View {
    if let moves = p.moves, !moves.isEmpty {
      ForEach(moves, id: \.out) { m in
        HStack {
          Button(name(m.out) + " " + price(m.sale)) { detail = players[m.out] }
          Image(systemName: "arrow.right")
          Button(name(m.incoming) + " " + price(m.buy)) { detail = players[m.incoming] }
        }
        if let change = m.playerGain {
          Text(
            (m.starts == true ? "Starts" : "Bench") + " · " + gain(change)
              + " individual projected points before captaincy and transfer costs"
          ).font(.caption)
        }
      }
    } else {
      Text("Keep your squad and roll any available transfer.")
    }
    Text("\(p.free ?? 0) free · \(p.hit ?? 0) points deducted · " + price(p.bank ?? 0) + " left")
      .font(.footnote)
  }
  @ViewBuilder var transfers: some View {
    Button("Edit squad, budget and free transfers") { editing = true }
    if store.calculating { ProgressView() }
    Picker("Planning horizon", selection: $store.request.horizon) {
      ForEach([1, 3, 5], id: \.self) { Text("\($0) GW").tag($0) }
    }.pickerStyle(.segmented)
    Toggle("Allow points deductions", isOn: $store.request.hits)
    if let p = plan, let total = p.total {
      Text(
        pts(total) + " net · " + gain(total - (p.holdTotal ?? total))
          + " vs keeping the squad over \(p.plans.count) GW. Future prices held constant.")
      ForEach(p.plans.indices, id: \.self) { i in
        let pick = p.plans[i]
        Button("GW\(data.weeks[i]) · " + pts(pick.points) + " pts · View pitch") {
          choose(i == 0 ? "Recommended transfers" : "GW\(data.weeks[i])")
        }
        moves(pick)
      }
    }
    Link(
      "Make transfers on FPL ↗",
      destination: URL(string: "https://fantasy.premierleague.com/transfers")!)
  }
  @ViewBuilder var captains: some View {
    let w = selected.week
    let index = players
    let candidates = selected.pick.ids.prefix(11).compactMap { index[$0] }.sorted {
      $0.weekly[w].points > $1.weekly[w].points
    }
    Divider()
    Text("Captain options").font(.headline)
    ForEach(Array(candidates.prefix(3))) { p in
      Button {
        detail = p
      } label: {
        VStack(alignment: .leading) {
          Text(
            p.name + " · " + pts(p.weekly[w].points) + " extra · "
              + scoutPlayLabel(p.weekly[w].play))
          Text(
            p.details.filter { $0.gw == data.weeks[w] }.map(\.opponent).joined(separator: " · ")
              + " · " + (p.reasons.first ?? "")
          ).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }
  @ViewBuilder var chipSection: some View {
    Divider()
    Text("Chips").font(.headline)
    if let active = store.request.team?.active, !active.isEmpty {
      Text(chip(active) + " active")
    } else if let p = plan, !p.chips.isEmpty {
      Text(
        "Gains include transfer costs. Wildcard compares permanent rebuilds, Free Hit lasts one week, and later chip gains are estimates for known fixtures."
      ).font(.caption)
      ForEach(p.chips) { c in
        Button(
          chip(c.chip) + " · " + (c.use ? "Use now" : "Save") + " · " + gain(c.gain)
            + " over \(c.span) GW"
        ) {
          choose(chip(c.chip))
        }
        if let later = c.later {
          Text("Later estimate · GW\(later.gw) " + gain(later.gain)).font(.caption)
        }
        Text("Available through GW\(c.expiry)").font(.caption)
        if c.pick.moves?.isEmpty == false { moves(c.pick) }
      }
    } else {
      Text("Confirm available chips and transfer details in planning inputs.")
    }
  }
}
private struct ScoutPitch: View {
  let data: ScoutSnapshot
  let choice: Choice
  let players: [Int: ScoutPlayer]
  let table: Bool
  let open: (ScoutPlayer) -> Void
  @State private var width: CGFloat = 340
  var body: some View {
    VStack(spacing: 10) {
      VStack(spacing: 10) {
        ForEach(1...4, id: \.self) { pos in
          row(choice.pick.ids.prefix(11).filter { players[$0]?.pos == pos })
        }
      }.padding(6).background { if !table { FantasyPitchBackground() } }.clipShape(
        RoundedRectangle(cornerRadius: 14))
      VStack(spacing: 6) {
        Text("Bench").font(.subheadline.bold())
        row(Array(choice.pick.ids.suffix(4)))
      }.padding(6).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }.frame(maxWidth: .infinity).onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: {
      width = $0
    }
  }
  func row(_ ids: [Int]) -> some View {
    let layout = table ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 4))
    let cardWidth = min(
      84, max(40, (width - 12 - CGFloat(ids.count - 1) * 4) / CGFloat(max(ids.count, 1))))
    return layout {
      ForEach(ids, id: \.self) { id in
        if let p = players[id] { card(p, width: cardWidth) }
      }
    }.frame(maxWidth: .infinity)
  }
  func card(_ p: ScoutPlayer, width: CGFloat) -> some View {
    let pick = choice.pick
    let role = p.id == pick.captain ? "C" : p.id == pick.vice ? "VC" : ""
    let gw = data.weeks[choice.week]
    let player = p.display(gw, week: choice.week, role: role)
    let move = pick.moves?.first { $0.incoming == p.id }
    let transfer = move.map { "Transferred in for " + (players[$0.out]?.name ?? "") } ?? ""
    let actual =
      data.result.map {
        String($0.actual[String(p.id)] ?? 0) + " actual" + ($0.used.contains(p.id) ? " ✓" : "")
      } ?? ""
    let points = pts(p.weekly[choice.week].points)
    let opponent = player.upcomingOpponentDisplay ?? ""
    return Button {
      open(p)
    } label: {
      if table {
        HStack {
          VStack(alignment: .leading) {
            Text(p.full + " " + role).bold()
            Text(opponent).font(.caption)
            if move != nil { Text(transfer).foregroundStyle(.mint) }
          }
          Spacer()
          VStack {
            Text(points).bold()
            if !actual.isEmpty { Text(actual).font(.caption) }
          }
        }.frame(minHeight: 44).contentShape(Rectangle())
      } else {
        VStack(spacing: 2) {
          FantasyPlayerCard(
            player: player, width: width, detailMode: .opponent, scorePhase: .expected,
            isTripleCaptain: role == "C" && choice.id == chip("3xc")
          )
          .overlay {
            if move != nil { RoundedRectangle(cornerRadius: 10).stroke(.mint, lineWidth: 2) }
          }
          .overlay(alignment: .bottomLeading) {
            if move != nil {
              Text("↑ IN").font(.caption2.bold()).foregroundStyle(.black).padding(.horizontal, 4)
                .background(.mint, in: Capsule()).offset(y: -44)
            }
          }
          if !actual.isEmpty { Text(actual).font(.caption2) }
        }
      }
    }.buttonStyle(.plain).accessibilityLabel(
      [p.full, p.club, role, opponent, points + " projected points", actual, transfer].filter {
        !$0.isEmpty
      }.joined(separator: ", "))
  }
}

private struct ScoutSearch: View {
  let players: [ScoutPlayer]
  let choose: (ScoutPlayer) -> Void
  @State private var query = ""
  var body: some View {
    List(
      players.filter {
        query.isEmpty
          || ($0.full + " " + $0.name + " " + $0.club).localizedCaseInsensitiveContains(query)
      }.sorted { $0.weekly[0].points > $1.weekly[0].points }
    ) { p in
      Button {
        choose(p)
      } label: {
        VStack(alignment: .leading) {
          Text(p.full)
          Text(p.club + " · " + price(p.price) + " · " + pts(p.weekly[0].points) + " pts").font(
            .caption)
        }
      }
    }.searchable(text: $query, prompt: "Player or club")
  }
}
private struct ScoutAnalysis: View {
  let player: ScoutPlayer
  let players: [ScoutPlayer]
  let archived: Bool
  @Bindable var store: ScoutStore
  @Environment(\.dismiss) private var dismiss
  @State private var alternative: ScoutPlayer?
  @State private var alternatives = false
  @State private var profile = false
  @EnvironmentObject private var preferences: PreferencesStore
  @EnvironmentObject private var fantasy: FantasyViewModel
  var p: ScoutPlayer { alternative ?? player }
  func action(_ label: String, _ key: WritableKeyPath<ScoutRequest, [Int]>) -> some View {
    let active = store.request[keyPath: key].contains(p.id)
    return Button((active ? "Remove · " : "") + label) {
      if active {
        store.request[keyPath: key].removeAll { $0 == p.id }
      } else {
        store.request[keyPath: key].append(p.id)
      }
      store.selection = "Scout picks"
      dismiss()
    }
  }
  var body: some View {
    NavigationStack {
      List {
        Section(p.club + " · " + price(p.price) + " · " + p.confidence + " confidence") {
          Text(scoutPlayLabel(p.weekly[0].play))
          ForEach(p.reasons.filter { !$0.hasSuffix(" availability estimate") }, id: \.self) {
            Text($0)
          }
        }
        ForEach(p.details.indices, id: \.self) { i in
          let f = p.details[i]
          Section("GW\(f.gw) · " + f.opponent + " · " + pts(f.points) + " pts") {
            Text("\(f.minutes) expected minutes · " + pct(f.clean) + " team clean sheet")
            if let win = f.win { Text(pct(win) + " win probability") }
            if !f.role.isEmpty { Text(f.role) }
            Text("Form " + f.form + " vs " + f.opposition)
            Text(f.fallback ? "FPL estimate" : f.forecast ? "BSD forecast" : "Team form estimate")
              .font(.caption)
          }
        }
        if !archived {
          Section("Customise Scout picks") {
            action("Lock in squad", \.locked)
            action("Lock in XI", \.start)
            action("Exclude", \.exclude)
            Button(store.request.captain == p.id ? "Remove captain lock" : "Make captain") {
              store.request.captain = store.request.captain == p.id ? nil : p.id
              store.selection = "Scout picks"
              dismiss()
            }
            Button("View alternatives") { alternatives = true }
            Button("Full FPL player details") { profile = true }
          }
        }
      }.navigationDestination(isPresented: $alternatives) {
        ScoutSearch(players: players.filter { $0.pos == p.pos && $0.available && $0.id != p.id }) {
          alternative = $0
          alternatives = false
        }
      }.sheet(isPresented: $profile) {
        if let gw = store.data?.weeks.first {
          FantasyPlayerDetailsSheet(
            selection: FantasySelectedPlayerSelection(player: p.display(gw), gameweekID: gw),
            apiBaseURL: preferences.apiBaseURL, fantasyViewModel: fantasy)
        }
      }.navigationTitle(p.full).navigationBarTitleDisplayMode(.inline).toolbar {
        Button("Done") { dismiss() }
      }
    }
  }
}
private struct ScoutEditor: View {
  let players: [ScoutPlayer]
  @State var team: ScoutTeam
  let save: (ScoutTeam) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var slot: Int?
  private func name(_ id: Int) -> String { players.first { $0.id == id }?.name ?? "Choose player" }
  private func amount(_ title: String, _ value: Binding<Int?>, money: Bool = false) -> some View {
    ScoutAmount(title: title, value: value, money: money)
  }
  var body: some View {
    NavigationStack {
      Form {
        Section("Upcoming squad · preview only") {
          Text(
            "Top Scores calculates plans using your squad and transfer details. Scout never submits changes. Tap a player to replace or swap them."
          ).font(.footnote)
          LabeledContent("Bank (£m)") { amount("Bank", $team.bank, money: true) }
          LabeledContent("Free transfers left") { amount("Free", $team.free) }
          LabeledContent("Transfers made") { amount("Made", $team.used) }
          LabeledContent("Points deducted") { amount("Cost", $team.spent) }
        }
        Section("Tap to replace or swap · selling price (£m)") {
          ForEach(team.ids.indices, id: \.self) { i in
            let id = team.ids[i]
            HStack {
              Button((i < 11 ? "\(i+1)" : i == 11 ? "GK" : "Sub \(i-11)") + " · " + name(id)) {
                slot = i
              }
              Spacer()
              amount(
                "Sell",
                Binding(get: { team.sell[String(id)] }, set: { team.sell[String(id)] = $0 }),
                money: true)
            }
          }
        }
        Section("Captaincy") {
          Picker("Captain", selection: $team.captain) {
            ForEach(Array(team.ids.prefix(11)), id: \.self) { Text(name($0)).tag($0) }
          }
          Picker("Vice-captain", selection: $team.vice) {
            ForEach(Array(team.ids.prefix(11)), id: \.self) { Text(name($0)).tag($0) }
          }
        }
        Section("Available chips") {
          ForEach(codes, id: \.self) { c in
            Toggle(
              chip(c),
              isOn: Binding(
                get: { team.chips.contains(c) },
                set: { value in
                  team.chips.removeAll { $0 == c }
                  if value { team.chips.append(c) }
                }))
          }
          Picker(
            "Active", selection: Binding(get: { team.active ?? "" }, set: { team.active = $0 })
          ) {
            Text("None").tag("")
            ForEach(codes, id: \.self) { Text(chip($0)).tag($0) }
          }
          Toggle(
            "Played Free Hit last week",
            isOn: Binding(
              get: { team.previousFreeHit ?? false }, set: { team.previousFreeHit = $0 }))
        }
      }.navigationTitle("Planning inputs").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Preview") {
              save(team)
              dismiss()
            }
          }
        }
        .navigationDestination(
          isPresented: Binding(get: { slot != nil }, set: { if !$0 { slot = nil } })
        ) {
          ScoutSearch(players: players) { p in
            if let slot { team.replace(slot, with: p.id) }
            slot = nil
          }
        }
    }
  }
}
struct ScoutExpertScores: View {
  var totals: [String: ScoutHistory.Total]?
  var weekly: [String: ScoutHistory.Comparison]?
  @Environment(\.dynamicTypeSize) private var size
  private let names = ["FFScout": "Fantasy Football Scout", "PL": "Premier League Scout"]

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(["FFScout", "PL"], id: \.self) { key in
        let total = totals?[key]
        let week = weekly?[key]
        VStack(alignment: .leading, spacing: 3) {
          Text(names[key] ?? key).font(.subheadline.weight(.semibold))
          if let scout = total?.scout ?? week?.scout, let expert = total?.expert ?? week?.expert {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
              : AnyLayout(HStackLayout(spacing: 16))
            layout {
              Text("Top Scores **\(scout)**")
              Text("Expert **\(expert)**")
            }.monospacedDigit().font(.subheadline)
          } else {
            Text(week != nil ? "Awaiting final points" : weekly == nil
              ? "No shared results yet" : "No selection recorded").font(.caption).foregroundStyle(.secondary)
          }
          if let total {
            Text("\(total.weeks) shared \(total.weeks == 1 ? "week" : "weeks")"
              + (total.retrospective > 0 ? " · \(total.retrospective) captured after deadline" : ""))
              .font(.caption).foregroundStyle(.secondary)
          } else if week?.retrospective == true {
            Text("Captured after deadline").font(.caption).foregroundStyle(.secondary)
          }
        }.fixedSize(horizontal: false, vertical: true)
          .accessibilityElement(children: .combine)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
      .multilineTextAlignment(.leading)
  }
}

private struct ScoutPerformance: View {
  let history: ScoutHistory?
  private var rows: [ScoutHistory.Row] { history?.rows ?? [] }
  let scores: [String: Int]
  let open: (ScoutHistory.Row) -> Void
  private struct Point: Identifiable {
    let gw: Int
    let label: String
    let value: Double
    var id: String { label + String(gw) }
  }
  private var series: [Point] {
    let done = rows.reversed().filter { $0.score != nil }
    var points = [Point]()
    var actual = 0.0
    var expected = 0.0
    var mine = 0.0
    let compare = done.allSatisfy { scores[String($0.gw)] != nil }
    for row in done {
      actual += Double(row.score ?? 0)
      expected += row.projected
      mine += Double(scores[String(row.gw)] ?? 0)
      points.append(Point(gw: row.gw, label: "Scout", value: actual))
      points.append(Point(gw: row.gw, label: "Projected", value: expected))
      if compare { points.append(Point(gw: row.gw, label: "You", value: mine)) }
    }
    return points
  }
  var body: some View {
    Text("Scout performance").font(.title2.bold())
    Text(
      "£100m rebuilt each week without chips. Your official scores include chips and deductions."
    ).font(.footnote)
    if history == nil { Text("Waiting for performance history.") }
    else if rows.isEmpty { Text("No deadline selections recorded yet.") }
    let done = rows.filter { $0.score != nil }
    if !done.isEmpty {
      let count = Double(done.count)
      let total = done.reduce(0) { $0 + ($1.score ?? 0) }
      let error = done.reduce(0.0) { $0 + abs(Double($1.score ?? 0) - $1.projected) }
      Text(
        "\(total) points · " + pts(Double(total) / count) + " per week · " + pts(error / count)
          + " mean absolute error")
      Chart(series) { p in
        LineMark(x: .value("Gameweek", p.gw), y: .value("Points", p.value)).foregroundStyle(
          by: .value("Team", p.label)
        ).symbol(.circle)
      }.frame(height: 180)
    }
    if let totals = history?.expertTotals, !rows.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        Text("Expert comparisons").font(.headline)
        Text("Season totals include only weeks with both teams recorded. We count the starting XI without captain bonuses or substitutions.")
          .font(.footnote).foregroundStyle(.secondary)
        ScoutExpertScores(totals: totals)
      }.padding().background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
    }
    ForEach(rows) { r in
      Button {
        open(r)
      } label: {
        VStack(alignment: .leading) {
          Text(
            "GW\(r.gw) · " + pts(r.projected) + " projected · "
              + (r.score.map { "Scout " + String($0) } ?? "Pending")).font(.headline).padding(.trailing, 20)
          if let score = r.score {
            Text("Average \(r.average ?? 0) · Captain \(r.captainScore ?? 0)").font(.caption)
            if let mine = scores[String(r.gw)] {
              Text("You \(mine) · Scout " + gain(Double(score - mine))).font(.caption)
            }
            if let mae = r.errors?["scout"]?.mae {
              Text("Mean player error " + pts(mae)).font(.caption)
            }
          }
          if let experts = r.experts {
            Divider().padding(.vertical, 4)
            Text("Starting XI").font(.caption.weight(.semibold))
            ScoutExpertScores(weekly: experts)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
          .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
          .overlay(alignment: .topTrailing) {
            Image(systemName: "chevron.right").font(.caption).padding(12).accessibilityHidden(true)
          }
      }.buttonStyle(.plain)
    }
  }
}

extension ScoutPlayer {
  fileprivate func display(_ gw: Int, week: Int = 0, role: String = "") -> FantasyDisplayPlayer {
    let fixtures = details.filter { $0.gw == gw }
    return FantasyDisplayPlayer(
      elementID: id, pickPosition: 0,
      positionType: FantasyPositionType(rawValue: pos) ?? .midfielder,
      displayName: name, fullName: full, teamName: club,
      profileImageURL: URL(
        string:
          "https://resources.premierleague.com/premierleague25/photos/players/110x140/\(code).png"),
      nowCostMillions: Double(price) / 10, hasStartedCurrentSeason: true, ownershipPercent: nil,
      ownershipCount: nil, form: nil, pointsPerMatch: nil, totalPoints: nil, averageMinutes: nil,
      rawPoints: 0, appliedPoints: 0, displayPoints: 0, multiplier: role == "C" ? 2 : 1,
      isCaptain: role == "C",
      isViceCaptain: role == "VC", isPlayingNow: false, isUnavailable: !available,
      isDefinitelyUnavailable: !available,
      hasAnyFixtureThisGameweek: !fixtures.isEmpty,
      hasUpcomingFixtureThisGameweek: !fixtures.isEmpty, hasActiveFixtureThisGameweek: false,
      hasFutureAvailabilityIssue: false, futureAvailabilityIssueGameweek: nil,
      minutesPlayed: 0, upcomingOpponentDisplay: fixtures.map(\.opponent).joined(separator: " · "),
      fixtureDifficulty: fixtures.compactMap(\.difficulty).min(), nextFiveFixtureDifficulties: [],
      expectedPointsThisGameweek: weekly[week].points,
      officialExpectedPointsNextGameweek: nil, goalsScored: 0, assists: 0, yellowCards: 0,
      redCards: 0, hasParticipationData: false)
  }
}
private struct ScoutAmount: View {
  let title: String
  @Binding var value: Int?
  let money: Bool
  @State private var text = ""
  @FocusState private var focused: Bool
  private var formatted: String { value.map { money ? pts(Double($0) / 10) : String($0) } ?? "" }
  var body: some View {
    TextField(title, text: $text).keyboardType(money ? .decimalPad : .numberPad)
      .multilineTextAlignment(.trailing).frame(maxWidth: 90).accessibilityLabel(title)
      .focused($focused).onAppear { text = formatted }
      .onChange(of: formatted) { _, v in if !focused { text = v } }
      .onChange(of: focused) { _, v in if !v { text = formatted } }
      .onChange(of: text) { _, s in
        guard focused else { return }
        if let n = Double(s.replacingOccurrences(of: ",", with: ".")), n.isFinite, n >= 0, n < 10000
        {
          value = Int((n * (money ? 10 : 1)).rounded())
        } else {
          value = nil
        }
      }
  }
}
