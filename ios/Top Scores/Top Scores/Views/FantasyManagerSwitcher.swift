import SwiftUI

/// Manager identity and live points share one stable, horizontally scrolling row.
struct FantasyManagerSwitcher: View {
    let entries: [FantasyLeagueTableEntry]
    let selectedEntryID: Int?
    let gameweekID: Int?
    let staleEntryIDs: Set<Int>
    var liveEntryIDs: Set<Int> = []
    var scoutLive = false
    var hidesScores = false
    var comparison: (own: Int, scout: Int)?
    var scoutSelected = false
    var selectScout: () -> Void = {}
    let select: (Int) -> Void
    let addRival: () -> Void

    @ScaledMetric(relativeTo: .caption) private var scaledBadgeSize = 44.0
    private var badgeSize: CGFloat { min(scaledBadgeSize, 76) }

    static func scoutPredecessor(in entries: [FantasyLeagueTableEntry], points: Int) -> Int? {
        // Keep the manager first and preserve saved rival order on ties.
        entries.last { $0.isUser || ($0.currentGameweekScore ?? Int.min) >= points }?.entryID
    }

    var body: some View {
        let predecessor = comparison.flatMap { Self.scoutPredecessor(in: entries, points: $0.scout) }
        HStack(alignment: .top, spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(entries) { entry in
                            managerButton(entry)
                                .padding(.trailing, entry.isUser ? 10 : 0)
                                .overlay(alignment: .trailing) {
                                    if entry.isUser {
                                        Rectangle().fill(.secondary.opacity(0.2)).frame(width: 1)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .id(entry.entryID)
                            if entry.entryID == predecessor, let comparison {
                                scoutButton(points: comparison.scout).id("scout")
                            }
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.top, 9)
                    .padding(.bottom, 6)
                }
                .scrollIndicators(.hidden)
                .onChange(of: entries.map(\.entryID)) { _, _ in
                    if scoutSelected { proxy.scrollTo("scout", anchor: .center) }
                    else if let selectedEntryID { proxy.scrollTo(selectedEntryID, anchor: .center) }
                }
                .onChange(of: predecessor) { _, _ in
                    if scoutSelected { proxy.scrollTo("scout", anchor: .center) }
                }
                .onChange(of: selectedEntryID) { _, entryID in
                    if !scoutSelected, let entryID {
                        proxy.scrollTo(entryID, anchor: .center)
                    }
                }
            }

            Button(action: addRival) {
                VStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.title2.weight(.medium))
                        .frame(width: badgeSize, height: badgeSize)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3])))
                    Text("Add")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.accentColor)
                .padding(.top, 9)
                .padding(.leading, 10)
                .padding(.bottom, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(FantasyManagerPillButtonStyle())
            .overlay(alignment: .leading) { Rectangle().fill(.secondary.opacity(0.2)).frame(width: 1) }
            .accessibilityLabel("Add rival")
        }
    }

    private func scoreBadge(_ score: Int?, stale: Bool, live: Bool) -> some View {
        Text(score.map(String.init) ?? "—")
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(live ? Color.white : Color(.systemBackground))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(live ? Color.inPlayStatus : stale ? Color.yellow : Color(.label), in: Capsule())
            .overlay(Capsule().stroke(Color(.systemBackground), lineWidth: 2))
            .overlay {
                if live && !hidesScores { LivePulseBorder(shape: Capsule()).allowsHitTesting(false) }
            }
            .fixedSize()
            .offset(x: 7, y: -5)
            .opacity(hidesScores ? 0 : 1)
    }

    private func scoutButton(points: Int) -> some View {
        Button(action: selectScout) {
            VStack(spacing: 10) {
                Image(systemName: "binoculars.fill")
                    .font(.title3)
                    .foregroundStyle(.black)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(Color.mint, in: Circle())
                    .overlay {
                        if scoutSelected { Circle().stroke(Color.accentColor, lineWidth: 2).padding(-4) }
                    }
                    .overlay(alignment: .topTrailing) { scoreBadge(points, stale: false, live: scoutLive) }
                Text("Scout").font(.caption.weight(.semibold)).foregroundStyle(.mint)
            }
            .frame(minWidth: badgeSize + 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(FantasyManagerPillButtonStyle())
        .accessibilityLabel("Scout")
        .accessibilityValue("\(points) points" + (scoutLive ? ", live" : ""))
        .accessibilityAddTraits(scoutSelected ? .isSelected : [])
        .accessibilityHint("Shows the Scout’s team for this gameweek")
    }

    private func managerButton(_ entry: FantasyLeagueTableEntry) -> some View {
        let selected = !scoutSelected && entry.entryID == selectedEntryID
        let initials = fantasyManagerInitials(entry.managerName)
        let stale = staleEntryIDs.contains(entry.entryID) && displayedScore(entry) != nil
        let live = !stale && displayedScore(entry) != nil && liveEntryIDs.contains(entry.entryID)
        return Button { select(entry.entryID) } label: {
            VStack(spacing: 10) {
                FantasyManagerBadge(entryID: entry.entryID, source: entry.clubBadgeSrc, size: badgeSize)
                .overlay {
                    if selected {
                        Circle().stroke(Color.accentColor, lineWidth: 2)
                            .padding(-4)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    scoreBadge(displayedScore(entry), stale: stale, live: live)
                }
                Text(initials)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
            }
            .frame(minWidth: badgeSize + 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(FantasyManagerPillButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.managerName), \(entry.teamName)\(entry.isUser ? ", your team" : "")")
        .accessibilityValue(hidesScores ? "" : scoreAccessibilityValue(entry, stale: stale) + (live ? ", live" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Shows this manager’s team")
    }

    private func displayedScore(_ entry: FantasyLeagueTableEntry) -> Int? {
        if entry.isUser, let comparison { return comparison.own }
        return entry.squad?.scorePhase == .expected ? nil : entry.currentGameweekScore
    }

    private func scoreAccessibilityValue(_ entry: FantasyLeagueTableEntry, stale: Bool) -> String {
        let week = gameweekID.map { "Gameweek \($0), " } ?? ""
        let score = displayedScore(entry).map { "\($0) points" } ?? "Score unavailable"
        return week + score + (stale ? ", saved score, refreshing" : "")
    }
}

struct FantasyManagerBadge: View {
    let entryID: Int
    let source: String?
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(.secondarySystemGroupedBackground))
            badge
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white.opacity(0.15), lineWidth: 1))
    }

    @ViewBuilder
    private var badge: some View {
        if let source, let url = URL(string: source) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                } else {
                    fallbackBadge(entryID)
                }
            }
        } else {
            fallbackBadge(entryID)
        }
    }

    private func fallbackBadge(_ entryID: Int) -> some View {
        let hue = Double((entryID.magnitude &* 137) % 360) / 360
        return Circle()
            .fill(Color(hue: hue, saturation: 0.4, brightness: 0.45))
            .overlay {
                Image(systemName: "tshirt.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(Color(hue: hue, saturation: 0.22, brightness: 0.95))
            }
    }

}

private struct FantasyManagerPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.65 : 1)
    }
}

func fantasyManagerInitials(_ name: String) -> String {
    let parts = name.split { $0.isWhitespace || $0 == "-" }
    guard !parts.isEmpty else { return "?" }
    if parts.count == 1 {
        return String(parts[0].prefix(2)).uppercased()
    }
    return parts.prefix(3).compactMap(\.first).map(String.init).joined().uppercased()
}

func fantasyManagerSwitcherEntries(
    _ entries: [FantasyLeagueTableEntry],
    rivalEntryIDs: [Int]
) -> [FantasyLeagueTableEntry] {
    let ownTeam = entries.filter(\.isUser)
    var seen = Set(ownTeam.map(\.entryID))
    let rivals: [FantasyLeagueTableEntry] = rivalEntryIDs.compactMap { entryID in
        guard seen.insert(entryID).inserted else { return nil }
        return entries.first { $0.entryID == entryID && !$0.isUser }
    }
    let savedOrder = Dictionary(uniqueKeysWithValues: rivals.enumerated().map { ($0.element.entryID, $0.offset) })
    return ownTeam + rivals.sorted { lhs, rhs in
        let left = lhs.currentGameweekScore
        let right = rhs.currentGameweekScore
        if left != right {
            if let left, let right { return left > right }
            return left != nil
        }
        return savedOrder[lhs.entryID, default: 0] < savedOrder[rhs.entryID, default: 0]
    }
}
