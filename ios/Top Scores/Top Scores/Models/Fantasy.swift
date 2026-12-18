import Foundation

struct FantasySeasonStatus: Codable, Hashable {
    let active: Bool
    let checkedAt: String?
}

nonisolated struct FantasyGameweek: Codable, Hashable {
    let id: Int
    let name: String?
    let isCurrent: Bool?
    let isNext: Bool?
    let finished: Bool?
    let dataChecked: Bool?
    let averageEntryScore: Int?
    let deadlineTime: String?

    init(
        id: Int,
        name: String?,
        isCurrent: Bool?,
        isNext: Bool?,
        finished: Bool?,
        dataChecked: Bool? = nil,
        averageEntryScore: Int? = nil,
        deadlineTime: String?
    ) {
        self.id = id
        self.name = name
        self.isCurrent = isCurrent
        self.isNext = isNext
        self.finished = finished
        self.dataChecked = dataChecked
        self.averageEntryScore = averageEntryScore
        self.deadlineTime = deadlineTime
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case isCurrent = "is_current"
        case isNext = "is_next"
        case finished
        case dataChecked = "data_checked"
        case averageEntryScore = "average_entry_score"
        case deadlineTime = "deadline_time"
    }
}

nonisolated struct FantasyBootstrapLookup: Codable, Hashable {
    let updatedAt: String?
    let totalPlayers: Int?
    let elements: [FantasyBootstrapElement]
    let teams: [FantasyBootstrapTeam]
    let elementTypes: [FantasyBootstrapElementType]
    let events: [FantasyGameweek]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case totalPlayers = "total_players"
        case elements
        case teams
        case elementTypes = "element_types"
        case events
    }

    init(
        updatedAt: String?,
        totalPlayers: Int? = nil,
        elements: [FantasyBootstrapElement],
        teams: [FantasyBootstrapTeam],
        elementTypes: [FantasyBootstrapElementType],
        events: [FantasyGameweek]
    ) {
        self.updatedAt = updatedAt
        self.totalPlayers = totalPlayers
        self.elements = elements
        self.teams = teams
        self.elementTypes = elementTypes
        self.events = events
    }
}

nonisolated struct FantasyBootstrapElement: Codable, Hashable {
    let id: Int
    let code: Int?
    let webName: String
    let firstName: String
    let secondName: String
    let team: Int
    let elementType: Int
    let photo: String?
    let status: String?
    let news: String?
    let nowCost: Int?
    let form: String?
    let expectedPointsThisGameweek: String?
    let expectedPointsNextGameweek: String?
    let pointsPerGame: String?
    let eventPoints: Int?
    let totalPoints: Int?
    let minutes: Int?
    let starts: Int?
    let bonus: Int?
    let ictIndex: String?
    let selectedByPercent: String?
    let chanceOfPlayingThisRound: Int?
    let chanceOfPlayingNextRound: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case code
        case webName = "web_name"
        case firstName = "first_name"
        case secondName = "second_name"
        case team
        case elementType = "element_type"
        case photo
        case status
        case news
        case nowCost = "now_cost"
        case form
        case expectedPointsThisGameweek = "ep_this"
        case expectedPointsNextGameweek = "ep_next"
        case pointsPerGame = "points_per_game"
        case eventPoints = "event_points"
        case totalPoints = "total_points"
        case minutes
        case starts
        case bonus
        case ictIndex = "ict_index"
        case selectedByPercent = "selected_by_percent"
        case chanceOfPlayingThisRound = "chance_of_playing_this_round"
        case chanceOfPlayingNextRound = "chance_of_playing_next_round"
    }
}

enum FantasyPlayerProfileImageURL {
    nonisolated static func make(fromPlayerCode code: Int?) -> URL? {
        guard let code, code > 0 else { return nil }
        return URL(
            string: "https://resources.premierleague.com/premierleague25/photos/players/110x140/\(code).png"
        )
    }
}

extension FantasyBootstrapElement {
    nonisolated var playerCode: Int? {
        if let code, code > 0 {
            return code
        }

        let photoCode = photo?
            .split(separator: ".", maxSplits: 1)
            .first
            .flatMap { Int($0) }
        return photoCode.flatMap { $0 > 0 ? $0 : nil }
    }

    nonisolated func expectedPoints(for gameweek: FantasyGameweek) -> Double? {
        let currentProjection = expectedPointsThisGameweek.flatMap(Double.init)
        let nextProjection = expectedPointsNextGameweek.flatMap(Double.init)

        if gameweek.isCurrent == true {
            return currentProjection
        }
        if gameweek.isNext == true {
            return nextProjection
        }
        return nextProjection ?? currentProjection
    }
}

nonisolated struct FantasyBootstrapTeam: Codable, Hashable {
    let id: Int
    let name: String
    let shortName: String
    let strengthAttackHome: Int?
    let strengthAttackAway: Int?
    let strengthDefenceHome: Int?
    let strengthDefenceAway: Int?

    init(
        id: Int,
        name: String,
        shortName: String,
        strengthAttackHome: Int? = nil,
        strengthAttackAway: Int? = nil,
        strengthDefenceHome: Int? = nil,
        strengthDefenceAway: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.strengthAttackHome = strengthAttackHome
        self.strengthAttackAway = strengthAttackAway
        self.strengthDefenceHome = strengthDefenceHome
        self.strengthDefenceAway = strengthDefenceAway
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case strengthAttackHome = "strength_attack_home"
        case strengthAttackAway = "strength_attack_away"
        case strengthDefenceHome = "strength_defence_home"
        case strengthDefenceAway = "strength_defence_away"
    }
}

nonisolated struct FantasyBootstrapElementType: Codable, Hashable {
    let id: Int
    let singularName: String
    let singularNameShort: String

    enum CodingKeys: String, CodingKey {
        case id
        case singularName = "singular_name"
        case singularNameShort = "singular_name_short"
    }
}

struct FantasyChip: Hashable, Sendable {
    let code: String

    nonisolated init(code: String) {
        self.code = code
    }

    private nonisolated var normalizedCode: String {
        code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    nonisolated var displayName: String {
        switch normalizedCode {
        case "bboost":
            return "Bench Boost"
        case "3xc":
            return "Triple Captain"
        case "freehit":
            return "Free Hit"
        case "manager", "assistant_manager", "assistantmanager", "am":
            return "Assistant Manager"
        default:
            if normalizedCode.hasPrefix("wildcard") {
                return "Wildcard"
            }

            let cleaned = normalizedCode
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return "Unknown chip" }

            return cleaned
                .split(whereSeparator: \.isWhitespace)
                .map { fragment in
                    let raw = String(fragment)
                    let prefix = raw.prefix(1).uppercased()
                    let suffix = raw.dropFirst()
                    return prefix + suffix
                }
                .joined(separator: " ")
        }
    }

    nonisolated var isBenchBoost: Bool {
        normalizedCode == "bboost"
    }

    nonisolated var badgeExplanation: String {
        if isWildcard { return "Make unlimited transfers to rebuild your entire squad." }
        switch normalizedCode {
        case "freehit": return "Change your squad for one Gameweek only, then return to your previous squad."
        case "bboost": return "Score points from all 15 players in your squad for one Gameweek."
        case "3xc": return "Your captain scores triple points instead of double."
        default: return ""
        }
    }

    nonisolated var badgeAssetName: String? {
        if normalizedCode == "freehit" { return "FPLFreeHitBadge" }
        if isBenchBoost { return "FPLBenchBoostBadge" }
        if isWildcard { return "FPLWildcardBadge" }
        if isTripleCaptain { return "FPLTripleCaptainBadge" }
        return nil
    }

    nonisolated var isTripleCaptain: Bool {
        normalizedCode == "3xc"
    }

    nonisolated var isWildcard: Bool {
        normalizedCode.hasPrefix("wildcard")
    }
}

nonisolated struct FantasyPicksResponse: Codable, Hashable {
    let picks: [FantasyPick]
    let entryHistory: FantasyEntryHistory
    let activeChipCodes: [String]
    var automaticSubs: [FantasyAutomaticSubstitution]? = nil

    enum CodingKeys: String, CodingKey {
        case picks
        case entryHistory = "entry_history"
        case activeChipCodes = "active_chip"
        case automaticSubs = "automatic_subs"
    }

    init(
        picks: [FantasyPick],
        entryHistory: FantasyEntryHistory,
        activeChipCodes: [String] = [],
        automaticSubs: [FantasyAutomaticSubstitution]? = nil
    ) {
        self.picks = picks
        self.entryHistory = entryHistory
        self.activeChipCodes = activeChipCodes
        self.automaticSubs = automaticSubs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        picks = try container.decode([FantasyPick].self, forKey: .picks)
        entryHistory = try container.decode(FantasyEntryHistory.self, forKey: .entryHistory)
        automaticSubs = try container.decodeIfPresent([FantasyAutomaticSubstitution].self, forKey: .automaticSubs)

        if let code = try? container.decodeIfPresent(String.self, forKey: .activeChipCodes) {
            let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
            activeChipCodes = trimmed.isEmpty ? [] : [trimmed]
        } else if let codes = try? container.decodeIfPresent([String].self, forKey: .activeChipCodes) {
            activeChipCodes = codes
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } else {
            activeChipCodes = []
        }
    }

    /// FPL moves confirmed substitutes onto the pitch. Restore the submitted
    /// bench slots so historical sheets can show both ends of each substitution.
    nonisolated var picksBeforeAutomaticSubstitutions: [FantasyPick] {
        var positions = Dictionary(uniqueKeysWithValues: picks.map { ($0.element, $0.position) })
        for substitution in automaticSubs ?? [] {
            guard let incomingPosition = positions[substitution.elementIn], incomingPosition <= 11,
                  let outgoingPosition = positions[substitution.elementOut], outgoingPosition > 11 else { continue }
            positions[substitution.elementIn] = outgoingPosition
            positions[substitution.elementOut] = incomingPosition
        }
        return picks.map { pick in
            FantasyPick(element: pick.element, position: positions[pick.element] ?? pick.position,
                        multiplier: pick.multiplier, isCaptain: pick.isCaptain,
                        isViceCaptain: pick.isViceCaptain, elementType: pick.elementType)
        }.sorted { $0.position < $1.position }
    }

    nonisolated var activeChips: [FantasyChip] {
        activeChipCodes.map(FantasyChip.init(code:))
    }
}

struct FantasyCurrentTeamResponse: Codable, Hashable {
    let picks: [FantasyPick]

    func asPicksResponse(eventID: Int, activeChip: String? = nil) -> FantasyPicksResponse {
        FantasyPicksResponse(
            picks: picks,
            entryHistory: FantasyEntryHistory(
                event: eventID,
                points: 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: nil
            ),
            activeChipCodes: activeChip.map { [$0] } ?? []
        )
    }
}

nonisolated struct FantasyAutomaticSubstitution: Codable, Hashable {
    let elementIn: Int
    let elementOut: Int

    enum CodingKeys: String, CodingKey {
        case elementIn = "element_in"
        case elementOut = "element_out"
    }
}

nonisolated struct FantasyBenchContribution: Identifiable {
    let incoming: FantasyDisplayPlayer
    let outgoing: FantasyDisplayPlayer?
    let confirmed: Bool

    var id: Int { incoming.elementID }
    var points: Int { incoming.rawPoints }
    var explanation: String {
        if let outgoing {
            return "\(incoming.displayName) → \(outgoing.displayName): \(points) \(points == 1 ? "pt" : "pts") included; \(outgoing.displayName) did not play."
        }
        return "\(incoming.displayName): \(points) \(points == 1 ? "pt" : "pts") included through Bench Boost."
    }
}

nonisolated enum FantasyAutoSubResolver {
    static func resolve(
        starters: [FantasyDisplayPlayer], bench: [FantasyDisplayPlayer],
        benchBoost: Bool, official: [FantasyAutomaticSubstitution]? = nil,
        isFinal: Bool = false
    ) -> [FantasyBenchContribution] {
        if benchBoost {
            return bench.map { FantasyBenchContribution(incoming: $0, outgoing: nil, confirmed: isFinal) }
        }
        // An explicitly empty final response means no substitutions, not missing data.
        if let official, isFinal || !official.isEmpty {
            let players = Dictionary(uniqueKeysWithValues: (starters + bench).map { ($0.elementID, $0) })
            return official.compactMap { sub in
                guard let incoming = players[sub.elementIn], let outgoing = players[sub.elementOut] else { return nil }
                return FantasyBenchContribution(incoming: incoming, outgoing: outgoing, confirmed: true)
            }.sorted { $0.incoming.pickPosition < $1.incoming.pickPosition }
        }
        var result: [FantasyBenchContribution] = []
        if let goalkeeper = starters.first(where: { $0.positionType == .goalkeeper && $0.shouldAutoSubAsNonParticipant }),
           let replacement = bench.first(where: { $0.positionType == .goalkeeper && $0.isEligibleAutoSubReplacement }) {
            result.append(FantasyBenchContribution(incoming: replacement, outgoing: goalkeeper, confirmed: false))
        }
        let minimumFormation: [FantasyPositionType: Int] = [
            .defender: 3,
            .midfielder: 2,
            .forward: 1
        ]
        var activeOutfieldCounts: [FantasyPositionType: Int] = [.defender: 0, .midfielder: 0, .forward: 0]
        for player in starters where player.positionType != .goalkeeper {
            activeOutfieldCounts[player.positionType, default: 0] += 1
        }

        var nonPlayingOutfieldStarters = starters
            .filter { $0.positionType != .goalkeeper && $0.shouldAutoSubAsNonParticipant }
            .sorted { $0.pickPosition < $1.pickPosition }
        let playedOutfieldBench = bench
            .filter { $0.positionType != .goalkeeper && $0.isEligibleAutoSubReplacement }
            .sorted { $0.pickPosition < $1.pickPosition }

        for benchPlayer in playedOutfieldBench {
            guard !nonPlayingOutfieldStarters.isEmpty else { break }

            let replacementIndex = nonPlayingOutfieldStarters.firstIndex { starter in
                var simulatedCounts = activeOutfieldCounts
                simulatedCounts[starter.positionType, default: 0] -= 1
                simulatedCounts[benchPlayer.positionType, default: 0] += 1
                let defendersOK = (simulatedCounts[.defender] ?? 0) >= (minimumFormation[.defender] ?? 0)
                let midfieldersOK = (simulatedCounts[.midfielder] ?? 0) >= (minimumFormation[.midfielder] ?? 0)
                let forwardsOK = (simulatedCounts[.forward] ?? 0) >= (minimumFormation[.forward] ?? 0)
                return defendersOK && midfieldersOK && forwardsOK
            }

            guard let replacementIndex else { continue }
            let replacedStarter = nonPlayingOutfieldStarters.remove(at: replacementIndex)

            activeOutfieldCounts[replacedStarter.positionType, default: 0] -= 1
            activeOutfieldCounts[benchPlayer.positionType, default: 0] += 1

            result.append(FantasyBenchContribution(incoming: benchPlayer, outgoing: replacedStarter, confirmed: false))
        }
        return result.sorted { $0.incoming.pickPosition < $1.incoming.pickPosition }
    }
}

nonisolated struct FantasyPick: Codable, Hashable {
    let element: Int
    let position: Int
    let multiplier: Int
    let isCaptain: Bool
    let isViceCaptain: Bool
    let elementType: Int?

    enum CodingKeys: String, CodingKey {
        case element
        case position
        case multiplier
        case isCaptain = "is_captain"
        case isViceCaptain = "is_vice_captain"
        case elementType = "element_type"
    }
}

nonisolated struct FantasyEntryHistory: Codable, Hashable {
    let event: Int
    let points: Int
    let totalPoints: Int?
    let rank: Int?
    let overallRank: Int?
    let eventTransfersCost: Int?
    let pointsOnBench: Int?
    let teamValue: Int?

    enum CodingKeys: String, CodingKey {
        case event
        case points
        case totalPoints = "total_points"
        case rank
        case overallRank = "overall_rank"
        case eventTransfersCost = "event_transfers_cost"
        case pointsOnBench = "points_on_bench"
        case teamValue = "value"
    }

    init(
        event: Int,
        points: Int,
        rank: Int?,
        overallRank: Int?,
        eventTransfersCost: Int?,
        pointsOnBench: Int?,
        teamValue: Int? = nil,
        totalPoints: Int? = nil
    ) {
        self.event = event
        self.points = points
        self.totalPoints = totalPoints
        self.rank = rank
        self.overallRank = overallRank
        self.eventTransfersCost = eventTransfersCost
        self.pointsOnBench = pointsOnBench
        self.teamValue = teamValue
    }
}

enum FantasyTeamGameweekResolver {
    // FPL gives completion flags and kick-off, but no final-whistle timestamp.
    static func pitchRollover(after fixtures: [FantasyFixture]) -> Date? {
        guard !fixtures.isEmpty, fixtures.allSatisfy({ $0.finished == true || $0.finishedProvisional == true }) else { return nil }
        let starts = fixtures.compactMap { parseISO8601Date($0.kickoffTime) }
        guard starts.count == fixtures.count, let last = starts.max() else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let finishDay = calendar.startOfDay(for: last.addingTimeInterval(7200))
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: finishDay) else { return nil }
        return calendar.date(bySettingHour: 6, minute: 0, second: 0, of: tomorrow)
    }

    static func publishedWeek(_ events: [FantasyGameweek], at now: Date = Date()) -> FantasyGameweek? {
        events.filter { (parseISO8601Date($0.deadlineTime) ?? .distantFuture) <= now }.max { $0.id < $1.id }
    }

    static func isLiveScoringGameweek(
        _ gameweek: FantasyGameweek,
        at now: Date = Date()
    ) -> Bool {
        guard gameweek.dataChecked != true else { return false }
        if gameweek.isCurrent == true { return true }
        guard let deadline = parseISO8601Date(gameweek.deadlineTime) else { return false }
        return deadline <= now
    }

    static func currentTeamGameweek(from events: [FantasyGameweek]) -> FantasyGameweek? {
        if let current = events.first(where: {
            $0.isCurrent == true && $0.dataChecked != true
        }) {
            return current
        }

        if let next = events
            .filter({ $0.isNext == true })
            .min(by: { $0.id < $1.id }) {
            return next
        }

        return events
            .filter({ $0.dataChecked != true })
            .min(by: { $0.id < $1.id })
    }

    static func previousTeamGameweek(from events: [FantasyGameweek]) -> FantasyGameweek? {
        events
            .filter({ $0.dataChecked == true })
            .max(by: { $0.id < $1.id })
    }

    static func latestPublicTeamGameweek(
        from events: [FantasyGameweek],
        at now: Date = Date()
    ) -> FantasyGameweek? {
        if let current = events.first(where: {
            $0.isCurrent == true && $0.dataChecked != true
        }) {
            return current
        }

        if let deadlinePassed = events
            .filter({ isLiveScoringGameweek($0, at: now) })
            .max(by: { $0.id < $1.id }) {
            return deadlinePassed
        }

        return previousTeamGameweek(from: events)
    }

    private static func parseISO8601Date(_ value: String?) -> Date? {
        guard let value else { return nil }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

/// FPL can update `total_points` and the current gameweek's `points` at different
/// times. Replace the reported gameweek component with the locally resolved score.
nonisolated func fantasySeasonTotalPoints(
    reportedSeasonPoints: Int?,
    reportedCurrentGameweekPoints: Int,
    resolvedCurrentGameweekPoints: Int
) -> Int? {
    guard let reportedSeasonPoints else { return nil }
    return reportedSeasonPoints
        - reportedCurrentGameweekPoints
        + resolvedCurrentGameweekPoints
}

/// Reconciles the picks, live, and profile feeds when FPL publishes them at
/// different times. The picks feed provides the stable pre-gameweek baseline;
/// whichever current-gameweek feed has advanced beyond it supplies this round.
nonisolated func fantasyReconciledSeasonTotalPoints(
    squadSeasonPoints: Int?,
    reportedCurrentGameweekPoints: Int,
    resolvedCurrentGameweekPoints: Int,
    gameweekID: Int,
    profileCurrentGameweekID: Int?,
    profileCurrentGameweekPoints: Int?,
    profileSeasonPoints: Int?
) -> Int? {
    guard let squadSeasonPoints else { return profileSeasonPoints }

    let completedGameweeksPoints = squadSeasonPoints - resolvedCurrentGameweekPoints
    let currentGameweekPoints: Int
    if resolvedCurrentGameweekPoints != reportedCurrentGameweekPoints {
        currentGameweekPoints = resolvedCurrentGameweekPoints
    } else if profileCurrentGameweekID == gameweekID,
              let profileCurrentGameweekPoints,
              let profileSeasonPoints,
              profileCurrentGameweekPoints != reportedCurrentGameweekPoints,
              profileSeasonPoints > squadSeasonPoints {
        currentGameweekPoints = profileCurrentGameweekPoints
    } else {
        currentGameweekPoints = resolvedCurrentGameweekPoints
    }

    return completedGameweeksPoints + currentGameweekPoints
}

/// FPL's edge-merged profile response can briefly alternate between old and new
/// score snapshots. Keep the newest observed total while a gameweek is live,
/// then accept the authoritative response once FPL marks the round as checked.
nonisolated func fantasyStableEntryProfile(
    existing: FantasyEntryProfile?,
    candidate: FantasyEntryProfile?,
    gameweekDataChecked: Bool
) -> FantasyEntryProfile? {
    guard let candidate else { return existing }
    guard !gameweekDataChecked,
          let existing,
          existing.id == candidate.id,
          existing.currentEvent == candidate.currentEvent,
          let existingSeasonPoints = existing.summaryOverallPoints,
          let candidateSeasonPoints = candidate.summaryOverallPoints,
          candidateSeasonPoints < existingSeasonPoints else {
        return candidate
    }

    return existing
}

nonisolated struct FantasyEventLiveResponse: Codable, Hashable {
    let elements: [FantasyLiveElement]
}

struct FantasyElementSummaryResponse: Codable, Hashable {
    let fixtures: [FantasyElementSummaryFixture]
    let history: [FantasyElementSummaryHistory]

    enum CodingKeys: String, CodingKey {
        case fixtures
        case history
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fixtures = (try? container.decode([FantasyElementSummaryFixture].self, forKey: .fixtures)) ?? []
        history = (try? container.decode([FantasyElementSummaryHistory].self, forKey: .history)) ?? []
    }
}

struct FantasyElementSummaryFixture: Codable, Hashable {
    let fixtureID: Int?
    let event: Int?
    let opponentTeam: Int?
    let teamH: Int?
    let teamA: Int?
    let isHome: Bool?
    let difficulty: Int?
    let kickoffTime: String?
    let finished: Bool?

    enum CodingKeys: String, CodingKey {
        case fixtureID = "id"
        case event
        case opponentTeam = "opponent_team"
        case teamH = "team_h"
        case teamA = "team_a"
        case isHome = "is_home"
        case difficulty
        case kickoffTime = "kickoff_time"
        case finished
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fixtureID = Self.decodeFlexibleInt(container: container, key: .fixtureID)
        event = Self.decodeFlexibleInt(container: container, key: .event)
        opponentTeam = Self.decodeFlexibleInt(container: container, key: .opponentTeam)
        teamH = Self.decodeFlexibleInt(container: container, key: .teamH)
        teamA = Self.decodeFlexibleInt(container: container, key: .teamA)
        difficulty = Self.decodeFlexibleInt(container: container, key: .difficulty)
        kickoffTime = try? container.decode(String.self, forKey: .kickoffTime)
        finished = try? container.decode(Bool.self, forKey: .finished)

        if let value = try? container.decode(Bool.self, forKey: .isHome) {
            isHome = value
        } else if let value = Self.decodeFlexibleInt(container: container, key: .isHome) {
            isHome = value != 0
        } else {
            isHome = nil
        }
    }

    private static func decodeFlexibleInt(
        container: KeyedDecodingContainer<CodingKeys>,
        key: CodingKeys
    ) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if let intValue = Int(trimmed) {
                return intValue
            }
            if let doubleValue = Double(trimmed) {
                return Int(doubleValue)
            }
            return nil
        }
        if let value = try? container.decode(Double.self, forKey: key) {
            return Int(value)
        }
        return nil
    }

}

struct FantasyElementSummaryHistory: Codable, Hashable {
    let fixtureID: Int?
    let homeScore: Int?
    let awayScore: Int?
    let expectedAssists: String?
    let round: Int
    let opponentTeam: Int
    let wasHome: Bool
    let totalPoints: Int
    let starts: Int
    let minutes: Int
    let goalsScored: Int
    let assists: Int
    let cleanSheets: Int
    let goalsConceded: Int
    let ownGoals: Int
    let penaltiesSaved: Int
    let penaltiesMissed: Int
    let yellowCards: Int
    let redCards: Int
    let saves: Int
    let bonus: Int
    let defensiveContribution: Int
    let expectedGoals: String?
    let kickoffTime: String?

    enum CodingKeys: String, CodingKey {
        case fixtureID = "fixture"
        case homeScore = "team_h_score"
        case awayScore = "team_a_score"
        case expectedAssists = "expected_assists"
        case round
        case opponentTeam = "opponent_team"
        case wasHome = "was_home"
        case totalPoints = "total_points"
        case starts
        case minutes
        case goalsScored = "goals_scored"
        case assists
        case cleanSheets = "clean_sheets"
        case goalsConceded = "goals_conceded"
        case ownGoals = "own_goals"
        case penaltiesSaved = "penalties_saved"
        case penaltiesMissed = "penalties_missed"
        case yellowCards = "yellow_cards"
        case redCards = "red_cards"
        case saves
        case bonus
        case defensiveContribution = "defensive_contribution"
        case expectedGoals = "expected_goals"
        case kickoffTime = "kickoff_time"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fixtureID = Self.decodeFlexibleInt(container: container, key: .fixtureID)
        homeScore = Self.decodeFlexibleInt(container: container, key: .homeScore)
        awayScore = Self.decodeFlexibleInt(container: container, key: .awayScore)
        expectedAssists = try? container.decode(String.self, forKey: .expectedAssists)
        round = Self.decodeFlexibleInt(container: container, key: .round) ?? 0
        opponentTeam = Self.decodeFlexibleInt(container: container, key: .opponentTeam) ?? 0
        totalPoints = Self.decodeFlexibleInt(container: container, key: .totalPoints) ?? 0
        starts = Self.decodeFlexibleInt(container: container, key: .starts) ?? 0
        minutes = Self.decodeFlexibleInt(container: container, key: .minutes) ?? 0
        goalsScored = Self.decodeFlexibleInt(container: container, key: .goalsScored) ?? 0
        assists = Self.decodeFlexibleInt(container: container, key: .assists) ?? 0
        cleanSheets = Self.decodeFlexibleInt(container: container, key: .cleanSheets) ?? 0
        goalsConceded = Self.decodeFlexibleInt(container: container, key: .goalsConceded) ?? 0
        ownGoals = Self.decodeFlexibleInt(container: container, key: .ownGoals) ?? 0
        penaltiesSaved = Self.decodeFlexibleInt(container: container, key: .penaltiesSaved) ?? 0
        penaltiesMissed = Self.decodeFlexibleInt(container: container, key: .penaltiesMissed) ?? 0
        yellowCards = Self.decodeFlexibleInt(container: container, key: .yellowCards) ?? 0
        redCards = Self.decodeFlexibleInt(container: container, key: .redCards) ?? 0
        saves = Self.decodeFlexibleInt(container: container, key: .saves) ?? 0
        bonus = Self.decodeFlexibleInt(container: container, key: .bonus) ?? 0
        defensiveContribution = Self.decodeFlexibleInt(container: container, key: .defensiveContribution) ?? 0
        kickoffTime = try? container.decode(String.self, forKey: .kickoffTime)

        if let value = try? container.decode(Bool.self, forKey: .wasHome) {
            wasHome = value
        } else if let value = Self.decodeFlexibleInt(container: container, key: .wasHome) {
            wasHome = value != 0
        } else {
            wasHome = false
        }

        if let value = try? container.decode(String.self, forKey: .expectedGoals) {
            expectedGoals = value
        } else if let value = try? container.decode(Double.self, forKey: .expectedGoals) {
            expectedGoals = String(format: "%.2f", value)
        } else if let value = try? container.decode(Int.self, forKey: .expectedGoals) {
            expectedGoals = String(format: "%.2f", Double(value))
        } else {
            expectedGoals = nil
        }
    }

    private static func decodeFlexibleInt(
        container: KeyedDecodingContainer<CodingKeys>,
        key: CodingKeys
    ) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if let intValue = Int(trimmed) {
                return intValue
            }
            if let doubleValue = Double(trimmed) {
                return Int(doubleValue)
            }
            return nil
        }
        if let value = try? container.decode(Double.self, forKey: key) {
            return Int(value)
        }
        return nil
    }
}

nonisolated struct FantasyLiveElement: Codable, Hashable {
    let id: Int
    let stats: FantasyLiveStats
    let explain: [FantasyLiveFixtureExplanation]

    init(
        id: Int,
        stats: FantasyLiveStats,
        explain: [FantasyLiveFixtureExplanation] = []
    ) {
        self.id = id
        self.stats = stats
        self.explain = explain
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        stats = try container.decode(FantasyLiveStats.self, forKey: .stats)
        explain = try container.decodeIfPresent(
            [FantasyLiveFixtureExplanation].self,
            forKey: .explain
        ) ?? []
    }

    func points(forFixtureID fixtureID: Int) -> Int? {
        guard let fixture = explain.first(where: { $0.fixture == fixtureID }) else {
            return nil
        }
        return fixture.stats.reduce(0) {
            $0 + $1.points + ($1.pointsModification ?? 0)
        }
    }

    func statValue(_ identifier: String, forFixtureID fixtureID: Int) -> Int? {
        guard let fixture = explain.first(where: { $0.fixture == fixtureID }) else {
            return nil
        }
        let matchingStats = fixture.stats.filter { $0.identifier == identifier }
        guard !matchingStats.isEmpty else { return nil }
        return matchingStats.reduce(0) { $0 + ($1.value ?? 0) }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case stats
        case explain
    }
}

nonisolated struct FantasyLiveFixtureExplanation: Codable, Hashable {
    let fixture: Int
    let stats: [FantasyLiveFixtureStat]
}

nonisolated struct FantasyLiveFixtureStat: Codable, Hashable {
    let identifier: String?
    let points: Int
    let value: Int?
    let pointsModification: Int?

    init(
        identifier: String? = nil,
        points: Int,
        value: Int? = nil,
        pointsModification: Int?
    ) {
        self.identifier = identifier
        self.points = points
        self.value = value
        self.pointsModification = pointsModification
    }

    enum CodingKeys: String, CodingKey {
        case identifier
        case points
        case value
        case pointsModification = "points_modification"
    }
}

nonisolated struct FantasyLiveStats: Codable, Hashable {
    let totalPoints: Int
    let minutes: Int?
    let goalsScored: Int?
    let assists: Int?
    let cleanSheets: Int?
    let goalsConceded: Int?
    let ownGoals: Int?
    let penaltiesSaved: Int?
    let penaltiesMissed: Int?
    let yellowCards: Int?
    let redCards: Int?
    let saves: Int?
    let bonus: Int?
    let bps: Int?
    let defensiveContribution: Int?

    init(
        totalPoints: Int,
        minutes: Int?,
        goalsScored: Int?,
        assists: Int?,
        yellowCards: Int?,
        redCards: Int?,
        cleanSheets: Int? = nil,
        goalsConceded: Int? = nil,
        ownGoals: Int? = nil,
        penaltiesSaved: Int? = nil,
        penaltiesMissed: Int? = nil,
        saves: Int? = nil,
        bonus: Int? = nil,
        bps: Int? = nil,
        defensiveContribution: Int? = nil
    ) {
        self.totalPoints = totalPoints
        self.minutes = minutes
        self.goalsScored = goalsScored
        self.assists = assists
        self.cleanSheets = cleanSheets
        self.goalsConceded = goalsConceded
        self.ownGoals = ownGoals
        self.penaltiesSaved = penaltiesSaved
        self.penaltiesMissed = penaltiesMissed
        self.yellowCards = yellowCards
        self.redCards = redCards
        self.saves = saves
        self.bonus = bonus
        self.bps = bps
        self.defensiveContribution = defensiveContribution
    }

    enum CodingKeys: String, CodingKey {
        case totalPoints = "total_points"
        case minutes
        case goalsScored = "goals_scored"
        case assists
        case cleanSheets = "clean_sheets"
        case goalsConceded = "goals_conceded"
        case ownGoals = "own_goals"
        case penaltiesSaved = "penalties_saved"
        case penaltiesMissed = "penalties_missed"
        case yellowCards = "yellow_cards"
        case redCards = "red_cards"
        case saves
        case bonus
        case bps
        case defensiveContribution = "defensive_contribution"
    }
}

nonisolated struct FantasyFixture: Codable, Hashable {
    let id: Int
    let event: Int?
    let teamH: Int
    let teamA: Int
    let teamHDifficulty: Int?
    let teamADifficulty: Int?
    let kickoffTime: String?
    let started: Bool?
    let finished: Bool?
    let finishedProvisional: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case event
        case teamH = "team_h"
        case teamA = "team_a"
        case teamHDifficulty = "team_h_difficulty"
        case teamADifficulty = "team_a_difficulty"
        case kickoffTime = "kickoff_time"
        case started
        case finished
        case finishedProvisional = "finished_provisional"
    }

    init(
        id: Int,
        event: Int?,
        teamH: Int,
        teamA: Int,
        teamHDifficulty: Int? = nil,
        teamADifficulty: Int? = nil,
        kickoffTime: String?,
        started: Bool?,
        finished: Bool?,
        finishedProvisional: Bool?
    ) {
        self.id = id
        self.event = event
        self.teamH = teamH
        self.teamA = teamA
        self.teamHDifficulty = teamHDifficulty
        self.teamADifficulty = teamADifficulty
        self.kickoffTime = kickoffTime
        self.started = started
        self.finished = finished
        self.finishedProvisional = finishedProvisional
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            event: try container.decodeIfPresent(Int.self, forKey: .event),
            teamH: try container.decode(Int.self, forKey: .teamH),
            teamA: try container.decode(Int.self, forKey: .teamA),
            teamHDifficulty: try container.decodeIfPresent(Int.self, forKey: .teamHDifficulty),
            teamADifficulty: try container.decodeIfPresent(Int.self, forKey: .teamADifficulty),
            kickoffTime: try container.decodeIfPresent(String.self, forKey: .kickoffTime),
            started: try container.decodeIfPresent(Bool.self, forKey: .started),
            finished: try container.decodeIfPresent(Bool.self, forKey: .finished),
            finishedProvisional: try container.decodeIfPresent(Bool.self, forKey: .finishedProvisional)
        )
    }

    nonisolated func difficulty(forTeamID teamID: Int) -> Int? {
        if teamID == teamH {
            return teamHDifficulty
        }
        if teamID == teamA {
            return teamADifficulty
        }
        return nil
    }
}

struct FantasyEntryProfile: Codable, Hashable {
    let id: Int
    let name: String
    let playerFirstName: String
    let playerLastName: String
    let summaryOverallPoints: Int?
    let clubBadgeSrc: String?
    let currentEvent: Int?
    let summaryEventPoints: Int?
    let leagues: FantasyEntryLeagues?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case playerFirstName = "player_first_name"
        case playerLastName = "player_last_name"
        case summaryOverallPoints = "summary_overall_points"
        case clubBadgeSrc = "club_badge_src"
        case currentEvent = "current_event"
        case summaryEventPoints = "summary_event_points"
        case leagues
    }
}

struct FantasyEntryLeagues: Codable, Hashable {
    let classic: [FantasyEntryClassicLeague]
}

struct FantasyEntryClassicLeague: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let shortName: String?
    let leagueType: String?
    let rankCount: Int?
    let entryRank: Int?
    let entryLastRank: Int?
    let activePhases: [FantasyEntryLeagueActivePhase]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case leagueType = "league_type"
        case rankCount = "rank_count"
        case entryRank = "entry_rank"
        case entryLastRank = "entry_last_rank"
        case activePhases = "active_phases"
    }

    var summaryPhase: FantasyEntryLeagueActivePhase? {
        if let overallPhase = activePhases.first(where: { $0.phase == 1 }) {
            return overallPhase
        }
        return activePhases.first
    }

    var resolvedEntryRank: Int? {
        entryRank ?? summaryPhase?.rank
    }

    var resolvedEntryLastRank: Int? {
        entryLastRank ?? summaryPhase?.lastRank
    }

    var resolvedTotalPoints: Int? {
        summaryPhase?.total
    }

    var isPlayerCreated: Bool {
        leagueType?.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("x") == .orderedSame
    }

    var resolvedMemberCount: Int? {
        rankCount ?? summaryPhase?.rankCount
    }
}

struct FantasyEntryLeagueActivePhase: Codable, Hashable, Identifiable {
    let phase: Int
    let rank: Int?
    let lastRank: Int?
    let total: Int?
    let rankCount: Int?

    var id: Int {
        phase
    }

    enum CodingKeys: String, CodingKey {
        case phase
        case rank
        case lastRank = "last_rank"
        case total
        case rankCount = "rank_count"
    }
}

struct FantasyLeagueStandingsResponse: Codable, Hashable {
    let newEntries: FantasyLeagueNewEntries?
    let lastUpdatedData: String?
    let league: FantasyClassicLeague
    let standings: FantasyClassicLeagueStandings

    enum CodingKeys: String, CodingKey {
        case newEntries = "new_entries"
        case lastUpdatedData = "last_updated_data"
        case league
        case standings
    }
}

struct FantasyLeagueNewEntries: Codable, Hashable {
    let hasNext: Bool?
    let page: Int?
    let results: [FantasyClassicLeagueStandingEntry]?

    enum CodingKeys: String, CodingKey {
        case hasNext = "has_next"
        case page
        case results
    }
}

struct FantasyClassicLeague: Codable, Hashable {
    let id: Int
    let name: String
}

struct FantasyClassicLeagueStandings: Codable, Hashable {
    let hasNext: Bool
    let page: Int
    let results: [FantasyClassicLeagueStandingEntry]

    enum CodingKeys: String, CodingKey {
        case hasNext = "has_next"
        case page
        case results
    }
}

struct FantasyClassicLeagueStandingEntry: Codable, Hashable, Identifiable {
    let eventTotal: Int
    let playerName: String
    let rank: Int
    let lastRank: Int?
    let total: Int
    let entry: Int
    let entryName: String
    let clubBadgeSrc: String?

    var id: Int {
        entry
    }

    enum CodingKeys: String, CodingKey {
        case eventTotal = "event_total"
        case playerName = "player_name"
        case rank
        case lastRank = "last_rank"
        case total
        case entry
        case entryName = "entry_name"
        case clubBadgeSrc = "club_badge_src"
    }
}

struct FantasyTeamShortNameMappingsResponse: Codable, Hashable {
    let updatedAt: String?
    let mappings: [String: String]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case mappings
    }
}

struct FantasyLoadingMessagesResponse: Codable, Hashable {
    let updatedAt: String?
    let messages: [String]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case messages
    }
}

struct FantasyAssistantManagerPhrasesResponse: Codable, Hashable {
    let updatedAt: String?
    let phrases: [String]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case phrases
    }
}

struct FantasyAssistantManagerResponse: Codable, Hashable {
    struct SyncStatus: Codable, Hashable {
        let state: String?
        let lastSeenAt: String?
        let lastRefreshStartedAt: String?
        let lastRefreshCompletedAt: String?
        let lastRefreshTrigger: String?
        let lastError: String?

        enum CodingKeys: String, CodingKey {
            case state
            case lastSeenAt = "last_seen_at"
            case lastRefreshStartedAt = "last_refresh_started_at"
            case lastRefreshCompletedAt = "last_refresh_completed_at"
            case lastRefreshTrigger = "last_refresh_trigger"
            case lastError = "last_error"
        }
    }

    struct SquadSummary: Codable, Hashable {
        let playersCount: Int
        let currentSquadValueMillions: Double
        let reportedTeamValueMillions: Double
        let bankMillions: Double
        let effectiveBudgetMillions: Double
        let teamValueCapMillions: Double
        let transferOptionsConsidered: Int

        enum CodingKeys: String, CodingKey {
            case playersCount = "players_count"
            case currentSquadValueMillions = "current_squad_value_millions"
            case reportedTeamValueMillions = "reported_team_value_millions"
            case bankMillions = "bank_millions"
            case effectiveBudgetMillions = "effective_budget_millions"
            case teamValueCapMillions = "team_value_cap_millions"
            case transferOptionsConsidered = "transfer_options_considered"
        }
    }

    struct TransferMove: Codable, Hashable, Identifiable {
        let outElementID: Int
        let outPlayerName: String
        let outTeamName: String?
        let outTeamShortName: String?
        let outPriceMillions: Double
        let inElementID: Int
        let inPlayerName: String
        let inTeamName: String?
        let inTeamShortName: String?
        let inPriceMillions: Double
        let priceChangeMillions: Double
        let projectedGainNextGameweek: Double
        let projectedGainNext3Gameweeks: Double
        let projectedScoreDelta: Double
        let reasons: [String]

        enum CodingKeys: String, CodingKey {
            case outElementID = "out_element_id"
            case outPlayerName = "out_player_name"
            case outTeamName = "out_team_name"
            case outTeamShortName = "out_team_short_name"
            case outPriceMillions = "out_price_millions"
            case inElementID = "in_element_id"
            case inPlayerName = "in_player_name"
            case inTeamName = "in_team_name"
            case inTeamShortName = "in_team_short_name"
            case inPriceMillions = "in_price_millions"
            case priceChangeMillions = "price_change_millions"
            case projectedGainNextGameweek = "projected_gain_next_gameweek"
            case projectedGainNext3Gameweeks = "projected_gain_next3_gameweeks"
            case projectedScoreDelta = "projected_score_delta"
            case reasons
        }

        var id: String {
            "\(outElementID)-\(inElementID)"
        }
    }

    struct TransferPlan: Codable, Hashable {
        let title: String?
        let summary: String?
        let projectedGainNextGameweek: Double
        let projectedGainNext3Gameweeks: Double
        let projectedScoreDelta: Double
        let reasons: [String]
        let transfers: [TransferMove]

        enum CodingKeys: String, CodingKey {
            case title
            case summary
            case projectedGainNextGameweek = "projected_gain_next_gameweek"
            case projectedGainNext3Gameweeks = "projected_gain_next3_gameweeks"
            case projectedScoreDelta = "projected_score_delta"
            case reasons
            case transfers
        }
    }

    struct CaptainRecommendation: Codable, Hashable, Identifiable {
        let elementID: Int
        let playerName: String
        let teamName: String?
        let teamShortName: String?
        let opponentLabel: String
        let availability: String
        let expectedPointsNextGameweek: Double
        let expectedPointsNext3Gameweeks: Double
        let reasons: [String]

        enum CodingKeys: String, CodingKey {
            case elementID = "element_id"
            case playerName = "player_name"
            case teamName = "team_name"
            case teamShortName = "team_short_name"
            case opponentLabel = "opponent_label"
            case availability
            case expectedPointsNextGameweek = "expected_points_next_gameweek"
            case expectedPointsNext3Gameweeks = "expected_points_next3_gameweeks"
            case reasons
        }

        var id: Int {
            elementID
        }
    }

    struct CaptainRecommendations: Codable, Hashable {
        let summary: String?
        let captain: [CaptainRecommendation]

        enum CodingKeys: String, CodingKey {
            case summary
            case captain
        }
    }

    struct ExpectedPointsPlayer: Codable, Hashable, Identifiable {
        let elementID: Int
        let pickPosition: Int
        let isStarter: Bool
        let playerName: String
        let teamName: String
        let teamShortName: String?
        let opponentTeamName: String
        let opponentLabel: String
        let difficulty: Int?
        let expectedPointsNextGameweek: Double
        let isBlank: Bool

        enum CodingKeys: String, CodingKey {
            case elementID = "element_id"
            case pickPosition = "pick_position"
            case isStarter = "is_starter"
            case playerName = "player_name"
            case teamName = "team_name"
            case teamShortName = "team_short_name"
            case opponentTeamName = "opponent_team_name"
            case opponentLabel = "opponent_label"
            case difficulty
            case expectedPointsNextGameweek = "expected_points_next_gameweek"
            case isBlank = "is_blank"
        }

        var id: String {
            "\(elementID)-\(pickPosition)"
        }
    }

    struct ExpectedPointsSection: Codable, Hashable {
        let starters: [ExpectedPointsPlayer]
        let bench: [ExpectedPointsPlayer]

        var startersExpectedPointsNextGameweek: Double {
            starters.reduce(0) { sum, player in
                sum + player.expectedPointsNextGameweek
            }
        }

        var benchExpectedPointsNextGameweek: Double {
            bench.reduce(0) { sum, player in
                sum + player.expectedPointsNextGameweek
            }
        }

        var selectedTeamExpectedPointsNextGameweek: Double {
            startersExpectedPointsNextGameweek + benchExpectedPointsNextGameweek
        }
    }

    struct IdealSquadPlayer: Codable, Hashable, Identifiable {
        let elementID: Int
        let pickPosition: Int
        let playerName: String
        let teamID: Int
        let teamName: String
        let teamShortName: String?
        let positionID: Int
        let position: String
        let nowCostMillions: Double
        let expectedPointsNextGameweek: Double
        let expectedPointsNext3Gameweeks: Double
        let assistantRankScore: Double
        let rawPoints: Int
        let appliedPoints: Int
        let multiplier: Int
        let isCaptain: Bool
        let isViceCaptain: Bool
        let isPlayingNow: Bool
        let isUnavailable: Bool
        let isDefinitelyUnavailable: Bool
        let hasAnyFixtureThisGameweek: Bool
        let hasUpcomingFixtureThisGameweek: Bool
        let hasActiveFixtureThisGameweek: Bool
        let hasFutureAvailabilityIssue: Bool
        let futureAvailabilityIssueGameweek: Int?
        let minutesPlayed: Int
        let upcomingOpponentDisplay: String?
        let goalsScored: Int
        let assists: Int
        let yellowCards: Int
        let redCards: Int

        enum CodingKeys: String, CodingKey {
            case elementID = "element_id"
            case pickPosition = "pick_position"
            case playerName = "player_name"
            case teamID = "team_id"
            case teamName = "team_name"
            case teamShortName = "team_short_name"
            case positionID = "position_id"
            case position
            case nowCostMillions = "now_cost_millions"
            case expectedPointsNextGameweek = "expected_points_next_gameweek"
            case expectedPointsNext3Gameweeks = "expected_points_next3_gameweeks"
            case assistantRankScore = "assistant_rank_score"
            case rawPoints = "raw_points"
            case appliedPoints = "applied_points"
            case multiplier
            case isCaptain = "is_captain"
            case isViceCaptain = "is_vice_captain"
            case isPlayingNow = "is_playing_now"
            case isUnavailable = "is_unavailable"
            case isDefinitelyUnavailable = "is_definitely_unavailable"
            case hasAnyFixtureThisGameweek = "has_any_fixture_this_gameweek"
            case hasUpcomingFixtureThisGameweek = "has_upcoming_fixture_this_gameweek"
            case hasActiveFixtureThisGameweek = "has_active_fixture_this_gameweek"
            case hasFutureAvailabilityIssue = "has_future_availability_issue"
            case futureAvailabilityIssueGameweek = "future_availability_issue_gameweek"
            case minutesPlayed = "minutes_played"
            case upcomingOpponentDisplay = "upcoming_opponent_display"
            case goalsScored = "goals_scored"
            case assists
            case yellowCards = "yellow_cards"
            case redCards = "red_cards"
        }

        var id: Int { elementID }
    }

    struct IdealSquadStarters: Codable, Hashable {
        let goalkeepers: [IdealSquadPlayer]
        let defenders: [IdealSquadPlayer]
        let midfielders: [IdealSquadPlayer]
        let forwards: [IdealSquadPlayer]
    }

    struct IdealSquad: Codable, Hashable {
        let title: String?
        let summary: String?
        let reasons: [String]?
        let formation: String?
        let totalValueMillions: Double
        let expectedPointsNextGameweek: Double
        let displayedTotalPoints: Int
        let displayedBenchPoints: Int
        let hasActiveFixtures: Bool
        let hasStartedFixturesInGameweek: Bool
        let hasFixturesPlayedToday: Bool
        let starters: IdealSquadStarters
        let bench: [IdealSquadPlayer]

        enum CodingKeys: String, CodingKey {
            case title
            case summary
            case reasons
            case formation
            case totalValueMillions = "total_value_millions"
            case expectedPointsNextGameweek = "expected_points_next_gameweek"
            case displayedTotalPoints = "displayed_total_points"
            case displayedBenchPoints = "displayed_bench_points"
            case hasActiveFixtures = "has_active_fixtures"
            case hasStartedFixturesInGameweek = "has_started_fixtures_in_gameweek"
            case hasFixturesPlayedToday = "has_fixtures_played_today"
            case starters
            case bench
        }
    }

    let entryID: Int
    let currentEventID: Int?
    let currentEventName: String?
    let ready: Bool
    let stale: Bool?
    let source: String?
    let generatedAt: String?
    let algorithmSummary: String?
    let squadSummary: SquadSummary?
    let topSingleTransfer: TransferPlan?
    let topDoubleTransfers: TransferPlan?
    let topTripleTransfers: TransferPlan?
    let moneyNoObjectTransfers: TransferPlan?
    let idealSquad: IdealSquad?
    let captainRecommendations: CaptainRecommendations?
    let expectedPoints: ExpectedPointsSection?
    let syncStatus: SyncStatus?

    enum CodingKeys: String, CodingKey {
        case entryID = "entry_id"
        case currentEventID = "current_event_id"
        case currentEventName = "current_event_name"
        case ready
        case stale
        case source
        case generatedAt = "generated_at"
        case algorithmSummary = "algorithm_summary"
        case squadSummary = "squad_summary"
        case topSingleTransfer = "top_single_transfer"
        case topDoubleTransfers = "top_double_transfers"
        case topTripleTransfers = "top_triple_transfers"
        case moneyNoObjectTransfers = "money_no_object_transfers"
        case idealSquad = "ideal_squad"
        case captainRecommendations = "captain_recommendations"
        case expectedPoints = "expected_points"
        case syncStatus = "sync_status"
    }
}

struct FantasyTransferRecommendationsResponse: Codable, Hashable {
    struct Criteria: Codable, Hashable {
        let elementID: Int
        let playerName: String
        let positionID: Int
        let position: String
        let valueMillions: Double
        let valueWindowMillions: Double
        let budgetDiscountFraction: Double
        let budgetMaxValueMillions: Double
        let limit: Int

        enum CodingKeys: String, CodingKey {
            case elementID = "element_id"
            case playerName = "player_name"
            case positionID = "position_id"
            case position
            case valueMillions = "value_millions"
            case valueWindowMillions = "value_window_millions"
            case budgetDiscountFraction = "budget_discount_fraction"
            case budgetMaxValueMillions = "budget_max_value_millions"
            case limit
        }
    }

    let source: String?
    let updatedAt: String?
    let ageSeconds: Int?
    let stale: Bool?
    let criteria: Criteria?
    let similarValue: [FantasyTransferRecommendation]
    let budget: [FantasyTransferRecommendation]

    enum CodingKeys: String, CodingKey {
        case source
        case updatedAt = "updated_at"
        case ageSeconds = "age_seconds"
        case stale
        case criteria
        case similarValue = "similar_value"
        case budget
    }
}

struct FantasyTransferRecommendation: Codable, Hashable, Identifiable {
    struct Fixture: Codable, Hashable, Identifiable {
        let gameweek: Int
        let opponentTeamID: Int
        let opponentShortName: String
        let isHome: Bool
        let difficulty: Int?
        let label: String?
        let isBlank: Bool

        init(
            gameweek: Int,
            opponentTeamID: Int,
            opponentShortName: String,
            isHome: Bool,
            difficulty: Int?,
            label: String?,
            isBlank: Bool
        ) {
            self.gameweek = gameweek
            self.opponentTeamID = opponentTeamID
            self.opponentShortName = opponentShortName
            self.isHome = isHome
            self.difficulty = difficulty
            self.label = label
            self.isBlank = isBlank
        }

        enum CodingKeys: String, CodingKey {
            case gameweek
            case opponentTeamID = "opponent_team_id"
            case opponentShortName = "opponent_short_name"
            case isHome = "is_home"
            case difficulty
            case label
            case isBlank = "is_blank"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                gameweek: try container.decode(Int.self, forKey: .gameweek),
                opponentTeamID: try container.decode(Int.self, forKey: .opponentTeamID),
                opponentShortName: try container.decode(String.self, forKey: .opponentShortName),
                isHome: try container.decode(Bool.self, forKey: .isHome),
                difficulty: try container.decodeIfPresent(Int.self, forKey: .difficulty),
                label: try container.decodeIfPresent(String.self, forKey: .label),
                isBlank: try container.decodeIfPresent(Bool.self, forKey: .isBlank) ?? false
            )
        }

        static func blank(gameweek: Int) -> Self {
            .init(
                gameweek: gameweek,
                opponentTeamID: 0,
                opponentShortName: "No game",
                isHome: false,
                difficulty: nil,
                label: "No game",
                isBlank: true
            )
        }

        var id: String {
            "gw\(gameweek)-opp\(opponentTeamID)-\(isHome ? "h" : "a")-\(isBlank ? "blank" : "fixture")"
        }

        var displayLabel: String {
            if isBlank {
                return "No game"
            }
            if let label {
                let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
            return "\(opponentShortName) (\(isHome ? "H" : "A"))"
        }
    }

    struct ScoreBreakdown: Codable, Hashable {
        let formScore: Double
        let fixtureScore: Double
        let pointsPerGameScore: Double
        let valueEfficiencyScore: Double
        let availabilityPenalty: Double

        enum CodingKeys: String, CodingKey {
            case formScore = "form_score"
            case fixtureScore = "fixture_score"
            case pointsPerGameScore = "points_per_game_score"
            case valueEfficiencyScore = "value_efficiency_score"
            case availabilityPenalty = "availability_penalty"
        }
    }

    let elementID: Int
    let playerCode: Int?
    let webName: String
    let playerName: String
    let teamID: Int
    let teamName: String
    let teamShortName: String?
    let positionID: Int
    let position: String
    let nowCostMillions: Double
    let valueDeltaMillions: Double
    let form: Double
    let formLast5ProxyPoints: Double
    let pointsPerGame: Double
    let selectedByPercent: Double?
    let epNext: Double
    let totalPoints: Int
    let eventPoints: Int
    let status: String
    let chanceOfPlayingNextRound: Int
    let chanceOfPlayingThisRound: Int
    let news: String
    let availability: String
    let projectedNext5Difficulty: Int
    let projectedNext5Ease: Double
    let nextFixture: Fixture?
    let nextFiveFixtures: [Fixture]?
    let recommendationScore: Double
    let scoreBreakdown: ScoreBreakdown?

    enum CodingKeys: String, CodingKey {
        case elementID = "element_id"
        case playerCode = "player_code"
        case webName = "web_name"
        case playerName = "player_name"
        case teamID = "team_id"
        case teamName = "team_name"
        case teamShortName = "team_short_name"
        case positionID = "position_id"
        case position
        case nowCostMillions = "now_cost_millions"
        case valueDeltaMillions = "value_delta_millions"
        case form
        case formLast5ProxyPoints = "form_last5_proxy_points"
        case pointsPerGame = "points_per_game"
        case selectedByPercent = "selected_by_percent"
        case epNext = "ep_next"
        case totalPoints = "total_points"
        case eventPoints = "event_points"
        case status
        case chanceOfPlayingNextRound = "chance_of_playing_next_round"
        case chanceOfPlayingThisRound = "chance_of_playing_this_round"
        case news
        case availability
        case projectedNext5Difficulty = "projected_next5_difficulty"
        case projectedNext5Ease = "projected_next5_ease"
        case nextFixture = "next_fixture"
        case nextFiveFixtures = "next_five_fixtures"
        case recommendationScore = "recommendation_score"
        case scoreBreakdown = "score_breakdown"
    }

    var id: Int { elementID }

    var profileImageURL: URL? {
        FantasyPlayerProfileImageURL.make(fromPlayerCode: playerCode)
    }

    var upcomingFixtures: [Fixture] {
        if let nextFiveFixtures, !nextFiveFixtures.isEmpty {
            return nextFiveFixtures
        }
        if let nextFixture {
            return [nextFixture]
        }
        return []
    }
}

enum FantasyAvailabilityPresentation {
    nonisolated static func hasIssue(
        status: String? = nil,
        availability: String? = nil,
        chanceOfPlaying: Int? = nil
    ) -> Bool {
        if let chanceOfPlaying, chanceOfPlaying < 100 { return true }
        let normalizedStatus = status?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["i", "d", "s", "u", "injured", "doubtful", "suspended", "unavailable"].contains(normalizedStatus) {
            return true
        }
        let normalizedAvailability = availability?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ![nil, "", "a", "available"].contains(normalizedAvailability)
    }
}

extension FantasyTransferRecommendation {
    nonisolated var hasAvailabilityIssue: Bool {
        FantasyAvailabilityPresentation.hasIssue(
            status: status,
            availability: availability,
            chanceOfPlaying: min(chanceOfPlayingThisRound, chanceOfPlayingNextRound)
        )
    }
}

extension FantasyAssistantManagerResponse.CaptainRecommendation {
    nonisolated var hasAvailabilityIssue: Bool {
        FantasyAvailabilityPresentation.hasIssue(availability: availability)
    }
}

struct FantasyRivalManager: Codable, Hashable, Identifiable {
    let entryID: Int
    let teamName: String
    let managerFirstName: String
    let managerLastName: String
    let overallPoints: Int?
    let clubBadgeSrc: String?

    var id: Int {
        entryID
    }

    var managerDisplayName: String {
        let combined = [managerFirstName, managerLastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return combined.isEmpty ? "Manager \(entryID)" : combined
    }
}

struct FantasyTrackedLeague: Codable, Hashable, Identifiable {
    let leagueID: Int

    var id: Int {
        leagueID
    }
}

struct FantasyTrackedLeagueStanding: Hashable, Identifiable {
    let leagueID: Int
    let leagueName: String
    let myEntryID: Int
    let myRank: Int?
    let myLastRank: Int?
    let myEventTotal: Int?
    let myOverallTotal: Int?
    let myEntryName: String?
    let standings: [FantasyClassicLeagueStandingEntry]
    let leagueType: String?
    let rankCount: Int?

    var id: Int {
        leagueID
    }

    var canOpenDetails: Bool {
        !standings.isEmpty
    }
}

enum FantasyLeagueBadgeInitials {
    nonisolated static func make(from teamName: String) -> String {
        let words = teamName
            .components(separatedBy: .whitespacesAndNewlines)
            .map { token in
                token.unicodeScalars
                    .filter(CharacterSet.alphanumerics.contains)
                    .map(String.init)
                    .joined()
            }
            .filter { !$0.isEmpty }
        if words.count >= 2 {
            return words.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        }
        return String((words.first ?? "T").prefix(2)).uppercased()
    }
}

struct FantasySetupRivalCandidate: Identifiable, Hashable {
    let entryID: Int
    let teamName: String
    let managerName: String
    let totalPoints: Int
    let eventPoints: Int
    let clubBadgeSrc: String?
    let sharedLeagueCount: Int
    let closestRankGap: Int

    var id: Int {
        entryID
    }
}

struct FantasyInitialSetupPayload: Hashable {
    let managerProfile: FantasyEntryProfile
    let trackedLeagues: [FantasyTrackedLeague]
    let rivalCandidates: [FantasySetupRivalCandidate]
}

/// Only score summaries are persisted; full squad details are fetched on demand.
struct FantasyRivalScoreSnapshot: Codable, Equatable {
    let currentPoints: Int
    let seasonPoints: Int?
    let updatedAt: Date

    static func storageKey(accountID: Int, season: String, gameweekID: Int) -> String {
        "fantasy.rivalScores.v1.\(accountID).\(season).\(gameweekID)"
    }
}

struct FantasyRivalSquad: Identifiable, Hashable {
    let entryID: Int
    let teamName: String
    let managerName: String
    let clubBadgeSrc: String?
    let squad: FantasySquadDisplayData
    let allGameweeksPoints: Int?
    let projectedGameweekPoints: Double?
    let expectedPointsSection: FantasyAssistantManagerResponse.ExpectedPointsSection?
    let isExpectedPointsLoading: Bool

    var id: Int {
        entryID
    }

    var currentScore: Int {
        squad.resolvedCurrentScore
    }
}

enum FantasyPositionType: Int, CaseIterable, Hashable {
    case goalkeeper = 1
    case defender = 2
    case midfielder = 3
    case forward = 4

    var shortLabel: String {
        switch self {
        case .goalkeeper:
            return "GKP"
        case .defender:
            return "DEF"
        case .midfielder:
            return "MID"
        case .forward:
            return "FWD"
        }
    }
}

struct FantasyDisplayPlayer: Identifiable, Hashable, Sendable {
    enum GameweekScoreState: Hashable, Sendable {
        case live
        case upcoming
        case completed
        case noFixture

        var accessibilityDescription: String {
            switch self {
            case .live:
                return "currently playing"
            case .upcoming:
                return "still to play"
            case .completed:
                return "gameweek fixtures completed"
            case .noFixture:
                return "no fixture this gameweek"
            }
        }
    }

    let elementID: Int
    let pickPosition: Int
    let positionType: FantasyPositionType
    let displayName: String
    let fullName: String
    let teamName: String
    let profileImageURL: URL?
    let nowCostMillions: Double
    let hasStartedCurrentSeason: Bool
    let ownershipPercent: Double?
    let ownershipCount: Int?
    let form: String?
    let pointsPerMatch: String?
    let totalPoints: Int?
    let averageMinutes: Double?
    let rawPoints: Int
    let appliedPoints: Int
    let displayPoints: Int
    let multiplier: Int
    let isCaptain: Bool
    let isViceCaptain: Bool
    let isPlayingNow: Bool
    let isUnavailable: Bool
    let isDefinitelyUnavailable: Bool
    let hasAnyFixtureThisGameweek: Bool
    var hasStartedFixtureThisGameweek: Bool = false
    let hasUpcomingFixtureThisGameweek: Bool
    let hasActiveFixtureThisGameweek: Bool
    let hasFutureAvailabilityIssue: Bool
    let futureAvailabilityIssueGameweek: Int?
    let minutesPlayed: Int
    let upcomingOpponentDisplay: String?
    let fixtureDifficulty: Int?
    let nextFiveFixtureDifficulties: [Int?]
    let expectedPointsThisGameweek: Double?
    let officialExpectedPointsNextGameweek: Double?
    let goalsScored: Int
    let assists: Int
    let yellowCards: Int
    let redCards: Int
    var sentOffInActiveFixture: Bool? = nil
    var surname: String? = nil
    var gameweekOpponentDisplay: String? = nil
    var hasParticipationData: Bool = true

    nonisolated var id: Int {
        elementID
    }

    nonisolated var isStarter: Bool {
        pickPosition <= 11
    }

    nonisolated var hasRemainingFixtureThisGameweek: Bool {
        hasUpcomingFixtureThisGameweek || hasActiveFixtureThisGameweek
    }

    nonisolated var hasFinishedScoringForGameweek: Bool {
        !hasRemainingFixtureThisGameweek
    }

    var gameweekScoreState: GameweekScoreState {
        if hasActiveFixtureThisGameweek {
            return .live
        }
        if hasUpcomingFixtureThisGameweek {
            return .upcoming
        }
        if hasAnyFixtureThisGameweek {
            return .completed
        }
        return .noFixture
    }

    nonisolated var didNotPlay: Bool {
        minutesPlayed == 0
    }

    nonisolated func provisionalPoints(
        during scorePhase: FantasySquadDisplayData.ScorePhase
    ) -> Int? {
        guard scorePhase == .provisional,
              hasAnyFixtureThisGameweek,
              hasStartedFixtureThisGameweek,
              !hasActiveFixtureThisGameweek else {
            return nil
        }
        return displayPoints
    }

    nonisolated var shouldAutoSubAsNonParticipant: Bool {
        guard hasParticipationData, !isEligibleAutoSubReplacement else { return false }
        if hasUpcomingFixtureThisGameweek || hasActiveFixtureThisGameweek { return false }
        if !hasAnyFixtureThisGameweek { return true }
        return true
    }

    nonisolated var isEligibleAutoSubReplacement: Bool {
        minutesPlayed > 0 || yellowCards > 0 || redCards > 0
    }

    func applyingExpectedPoints(_ expectedPointsThisGameweek: Double?) -> FantasyDisplayPlayer {
        FantasyDisplayPlayer(
            elementID: elementID,
            pickPosition: pickPosition,
            positionType: positionType,
            displayName: displayName,
            fullName: fullName,
            teamName: teamName,
            profileImageURL: profileImageURL,
            nowCostMillions: nowCostMillions,
            hasStartedCurrentSeason: hasStartedCurrentSeason,
            ownershipPercent: ownershipPercent,
            ownershipCount: ownershipCount,
            form: form,
            pointsPerMatch: pointsPerMatch,
            totalPoints: totalPoints,
            averageMinutes: averageMinutes,
            rawPoints: rawPoints,
            appliedPoints: appliedPoints,
            displayPoints: displayPoints,
            multiplier: multiplier,
            isCaptain: isCaptain,
            isViceCaptain: isViceCaptain,
            isPlayingNow: isPlayingNow,
            isUnavailable: isUnavailable,
            isDefinitelyUnavailable: isDefinitelyUnavailable,
            hasAnyFixtureThisGameweek: hasAnyFixtureThisGameweek,
            hasStartedFixtureThisGameweek: hasStartedFixtureThisGameweek,
            hasUpcomingFixtureThisGameweek: hasUpcomingFixtureThisGameweek,
            hasActiveFixtureThisGameweek: hasActiveFixtureThisGameweek,
            hasFutureAvailabilityIssue: hasFutureAvailabilityIssue,
            futureAvailabilityIssueGameweek: futureAvailabilityIssueGameweek,
            minutesPlayed: minutesPlayed,
            upcomingOpponentDisplay: upcomingOpponentDisplay,
            fixtureDifficulty: fixtureDifficulty,
            nextFiveFixtureDifficulties: nextFiveFixtureDifficulties,
            expectedPointsThisGameweek: expectedPointsThisGameweek,
            officialExpectedPointsNextGameweek: officialExpectedPointsNextGameweek,
            goalsScored: goalsScored,
            assists: assists,
            yellowCards: yellowCards,
            redCards: redCards,
            sentOffInActiveFixture: sentOffInActiveFixture,
            surname: surname,
            gameweekOpponentDisplay: gameweekOpponentDisplay,
            hasParticipationData: hasParticipationData
        )
    }
}

struct FantasyMatchTeamSquadSection: Identifiable, Hashable, Sendable {
    let teamName: String
    let starters: [FantasyDisplayPlayer]
    let bench: [FantasyDisplayPlayer]

    var id: String {
        teamName
    }

    var hasPlayers: Bool {
        !starters.isEmpty || !bench.isEmpty
    }
}

struct FantasyMatchFixtureContext: Hashable, Sendable {
    let squad: FantasySquadDisplayData
    let fixtureID: Int
    let seasonKey: String
    let expectedPointsByElementID: [Int: Double]
    let pointsByElementID: [Int: Int]

    func expectedPoints(for player: FantasyDisplayPlayer) -> Double? {
        expectedPointsByElementID[player.elementID]
    }

    func points(for player: FantasyDisplayPlayer) -> Int {
        pointsByElementID[player.elementID] ?? 0
    }
}

struct FantasyLiveScore: Hashable, Sendable {
    let appearance: Int
    let goals: Int
    let assists: Int
    let cleanSheet: Int
    let goalsConceded: Int
    let saves: Int
    let penaltySaves: Int
    let defensiveContribution: Int
    let yellowCards: Int
    let redCards: Int
    let ownGoals: Int
    let penaltiesMissed: Int
    let bonus: Int

    var total: Int {
        appearance + goals + assists + cleanSheet + goalsConceded + saves + penaltySaves +
            defensiveContribution + yellowCards + redCards + ownGoals + penaltiesMissed + bonus
    }
}

enum FantasyProvisionalBonusResolver {
    /// Converts the live fixture BPS ranking into FPL's provisional 3/2/1
    /// allocation, including the official tie handling.
    nonisolated static func bonusByElementID(
        bpsByElementID: [Int: Int]
    ) -> [Int: Int] {
        let ranked = bpsByElementID
            .filter { $0.value > 0 }
            .sorted {
                if $0.value == $1.value { return $0.key < $1.key }
                return $0.value > $1.value
            }
        guard !ranked.isEmpty else { return [:] }

        var result: [Int: Int] = [:]
        var availableBonus = 3
        var index = 0
        while index < ranked.count, availableBonus > 0 {
            let bps = ranked[index].value
            var end = index + 1
            while end < ranked.count, ranked[end].value == bps {
                end += 1
            }
            for player in ranked[index..<end] {
                result[player.key] = availableBonus
            }
            availableBonus -= end - index
            index = end
        }
        return result
    }
}

enum FantasyLiveScoringEngine {
    nonisolated static func isOnPitch(player: FantasyDisplayPlayer, lineup: MatchTeamLineup?) -> Bool {
        guard let lineup else { return player.minutesPlayed > 0 }
        if lineup.substitutions.contains(where: { lineupPlayerMatches($0.playerOn, player: player) }) ||
            lineup.startingLineup.contains(where: { lineupPlayerMatches($0, player: player) }) {
            return !hasBeenSubstitutedOff(player: player, lineup: lineup)
        }
        if lineup.substitutes.contains(where: { lineupPlayerMatches($0, player: player) }) { return false }
        return player.minutesPlayed > 0
    }

    nonisolated static func hasBeenSubstitutedOff(
        player: FantasyDisplayPlayer,
        lineup: MatchTeamLineup?
    ) -> Bool {
        guard let lineup else { return false }
        return lineup.substitutions.contains {
            lineupPlayerMatches($0.playerOff, player: player)
        }
    }

    nonisolated static func score(
        player: FantasyDisplayPlayer,
        liveElement: FantasyLiveElement?,
        fixtureID: Int,
        hasSingleGameweekFixture: Bool,
        match: Match,
        isHomeTeam: Bool,
        provisionalBonus: Int? = nil
    ) -> FantasyLiveScore {
        let stats = liveElement?.stats

        func liveValue(_ identifier: String, fallback: Int?) -> Int {
            if let fixtureValue = liveElement?.statValue(identifier, forFixtureID: fixtureID) {
                return fixtureValue
            }
            return hasSingleGameweekFixture ? (fallback ?? 0) : 0
        }

        let teamGoals = isHomeTeam ? match.homeGoalScorers : match.awayGoalScorers
        let teamAssists = isHomeTeam ? match.homeAssists : match.awayAssists
        let teamYellowCards = isHomeTeam ? match.homeYellowCards : match.awayYellowCards
        let teamRedCards = isHomeTeam ? match.homeRedCards : match.awayRedCards
        let lineup = isHomeTeam ? match.teamLineups?.home : match.teamLineups?.away
        let matchMinute = scoringMinute(match.scoreStatus)
        let observedMinutes = playerMinutes(
            player: player,
            lineup: lineup,
            matchMinute: matchMinute
        )
        let minutes = max(liveValue("minutes", fallback: stats?.minutes), observedMinutes ?? 0)
        let observedGoals = incidentCount(
            for: player,
            incidents: teamGoals.map { ($0.player, $0.goalTimes.count) }
        )
        let observedAssists = incidentCount(
            for: player,
            incidents: teamAssists.map { ($0.player, $0.assistTimes.count) }
        )
        let observedYellowCards = incidentCount(
            for: player,
            incidents: teamYellowCards.map { ($0.player, $0.yellowCardTimes.count) }
        )
        let observedRedCards = incidentCount(
            for: player,
            incidents: teamRedCards.map { ($0.player, $0.redCardTimes.count) }
        )
        let observedOwnGoals = incidentCount(
            for: player,
            incidents: teamGoals.map { ($0.player, $0.ownGoalTimes.count) }
        )

        let goals = max(liveValue("goals_scored", fallback: stats?.goalsScored), observedGoals)
        let assists = max(liveValue("assists", fallback: stats?.assists), observedAssists)
        let yellowCards = max(
            liveValue("yellow_cards", fallback: stats?.yellowCards),
            observedYellowCards
        )
        let redCards = max(liveValue("red_cards", fallback: stats?.redCards), observedRedCards)
        let ownGoals = max(liveValue("own_goals", fallback: stats?.ownGoals), observedOwnGoals)
        let officialGoalsConceded = liveValue("goals_conceded", fallback: stats?.goalsConceded)
        let opponentScore = (isHomeTeam ? match.awayScore : match.homeScore) ?? 0
        let goalsConceded: Int = {
            guard minutes > 0 else { return 0 }
            return playerIsCurrentlyOnPitch(
                player: player,
                lineup: lineup,
                matchMinute: matchMinute
            ) == false ? officialGoalsConceded : max(officialGoalsConceded, opponentScore)
        }()
        let saves = liveValue("saves", fallback: stats?.saves)
        let penaltySaves = liveValue("penalties_saved", fallback: stats?.penaltiesSaved)
        let penaltiesMissed = liveValue("penalties_missed", fallback: stats?.penaltiesMissed)
        let defensiveContributions = liveValue(
            "defensive_contribution",
            fallback: stats?.defensiveContribution
        )
        let bonus = max(
            liveValue("bonus", fallback: stats?.bonus),
            provisionalBonus ?? 0
        )

        let appearancePoints = FantasyPlayerDetailsBuilder.appearancePoints(for: minutes)
        let goalPointsPerGoal: Int = {
            switch player.positionType {
            case .goalkeeper: return 10
            case .defender: return 6
            case .midfielder: return 5
            case .forward: return 4
            }
        }()
        let cleanSheetPoints: Int = {
            guard minutes >= 60, goalsConceded == 0 else { return 0 }
            switch player.positionType {
            case .goalkeeper, .defender: return 4
            case .midfielder: return 1
            case .forward: return 0
            }
        }()
        let goalsConcededPoints: Int = {
            guard player.positionType == .goalkeeper || player.positionType == .defender else {
                return 0
            }
            return -(goalsConceded / 2)
        }()
        let defensiveContributionPoints: Int = {
            let threshold: Int
            switch player.positionType {
            case .goalkeeper: return 0
            case .defender: threshold = 10
            case .midfielder, .forward: threshold = 12
            }
            return defensiveContributions >= threshold ? 2 : 0
        }()

        return FantasyLiveScore(
            appearance: appearancePoints,
            goals: goals * goalPointsPerGoal,
            assists: assists * 3,
            cleanSheet: cleanSheetPoints,
            goalsConceded: goalsConcededPoints,
            saves: player.positionType == .goalkeeper ? saves / 3 : 0,
            penaltySaves: penaltySaves * 5,
            defensiveContribution: defensiveContributionPoints,
            yellowCards: -yellowCards,
            redCards: redCards * -3,
            ownGoals: ownGoals * -2,
            penaltiesMissed: penaltiesMissed * -2,
            bonus: bonus
        )
    }

    private nonisolated static func incidentCount(
        for player: FantasyDisplayPlayer,
        incidents: [(name: String, count: Int)]
    ) -> Int {
        incidents.reduce(0) { result, incident in
            guard namesMatch(
                incident.name,
                playerFullName: player.fullName,
                playerDisplayName: player.displayName
            ) else {
                return result
            }
            return result + incident.count
        }
    }

    private nonisolated static func playerMinutes(
        player: FantasyDisplayPlayer,
        lineup: MatchTeamLineup?,
        matchMinute: Int?
    ) -> Int? {
        guard let lineup, let matchMinute else { return nil }
        if lineup.startingLineup.contains(where: { lineupPlayerMatches($0, player: player) }) {
            let offMinute = lineup.substitutions.first(where: {
                lineupPlayerMatches($0.playerOff, player: player)
            }).flatMap { scoringMinute($0.minute) }
            return min(matchMinute, offMinute ?? matchMinute)
        }
        if let onMinute = lineup.substitutions.first(where: {
            lineupPlayerMatches($0.playerOn, player: player)
        }).flatMap({ scoringMinute($0.minute) }) {
            return max(0, matchMinute - onMinute)
        }
        return 0
    }

    private nonisolated static func playerIsCurrentlyOnPitch(
        player: FantasyDisplayPlayer,
        lineup: MatchTeamLineup?,
        matchMinute: Int?
    ) -> Bool? {
        guard let lineup, let matchMinute else { return nil }
        if lineup.startingLineup.contains(where: { lineupPlayerMatches($0, player: player) }) {
            let hasGoneOff = lineup.substitutions.contains {
                lineupPlayerMatches($0.playerOff, player: player) &&
                    (scoringMinute($0.minute) ?? Int.max) <= matchMinute
            }
            return !hasGoneOff
        }
        return lineup.substitutions.contains {
            lineupPlayerMatches($0.playerOn, player: player) &&
                (scoringMinute($0.minute) ?? Int.max) <= matchMinute
        }
    }

    private nonisolated static func scoringMinute(_ rawValue: String?) -> Int? {
        guard let rawValue else { return nil }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let plusIndex = trimmed.firstIndex(of: "+") {
            let regulationPart = trimmed[..<plusIndex]
                .filter(\.isNumber)
            if let minute = Int(regulationPart) {
                return minute
            }
        }
        return MatchStatusFormatter.parseMatchTimeMinutes(trimmed)
    }

    private nonisolated static func lineupPlayerMatches(
        _ lineupPlayer: MatchLineupPlayer,
        player: FantasyDisplayPlayer
    ) -> Bool {
        namesMatch(
            lineupPlayer.name,
            playerFullName: player.fullName,
            playerDisplayName: player.displayName
        )
    }

    nonisolated static func namesMatch(
        _ candidate: String,
        playerFullName: String,
        playerDisplayName: String
    ) -> Bool {
        let candidateTokens = normalizedNameTokens(candidate)
        guard !candidateTokens.isEmpty else { return false }
        for playerName in [playerFullName, playerDisplayName] {
            let playerTokens = normalizedNameTokens(playerName)
            guard !playerTokens.isEmpty else { continue }
            if candidateTokens == playerTokens { return true }
            if candidateTokens.count == 1, candidateTokens.last == playerTokens.last { return true }
            if playerTokens.count == 1, playerTokens.last == candidateTokens.last { return true }
            if candidateTokens.last == playerTokens.last,
               candidateTokens.first?.first == playerTokens.first?.first {
                return true
            }
        }
        return false
    }

    private nonisolated static func normalizedNameTokens(_ value: String) -> [String] {
        value
            .replacingOccurrences(of: "(c)", with: "", options: .caseInsensitive)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_GB"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { $0.lowercased() }
    }
}

func fantasyPlayerDetailsAreAvailable(
    selectionSeasonKey: String?,
    activeSeasonKey: String
) -> Bool {
    guard let selectionSeasonKey else { return true }
    return selectionSeasonKey == activeSeasonKey
}

struct FantasyEffectivePlayerContribution: Hashable, Sendable {
    let elementID: Int
    let displayName: String
    let fullName: String
    let teamName: String
    let points: Int
}

struct FantasySquadDisplayData: Hashable, Sendable {
    nonisolated enum ScorePhase: Hashable, Sendable {
        case expected
        case provisional
        case final
    }

    let gameweekID: Int
    let gameweekTitle: String
    let deadlineGameweekID: Int?
    let deadlineTime: String?
    let totalPoints: Int
    var seasonTotalPoints: Int? = nil
    let gameweekAverageScore: Int?
    let hasActiveFixtures: Bool
    let hasStartedFixturesInGameweek: Bool
    let hasFixturesPlayedToday: Bool
    let isEstimatedScore: Bool
    let estimatedCurrentScore: Int
    let scoreCalculationRulesApplied: [String]
    let rank: Int?
    let overallRank: Int?
    let transfersCost: Int?
    let pointsOnBench: Int?
    let activeChips: [FantasyChip]
    let goalkeepers: [FantasyDisplayPlayer]
    let defenders: [FantasyDisplayPlayer]
    let midfielders: [FantasyDisplayPlayer]
    let forwards: [FantasyDisplayPlayer]
    let bench: [FantasyDisplayPlayer]
    var reportedTeamValueMillions: Double? = nil
    var officialAutomaticSubs: [FantasyAutomaticSubstitution]? = nil

    nonisolated var starters: [FantasyDisplayPlayer] {
        (goalkeepers + defenders + midfielders + forwards)
            .sorted { $0.pickPosition < $1.pickPosition }
    }

    nonisolated var computedAppliedPointsTotal: Int {
        starters.reduce(0) { $0 + $1.appliedPoints }
    }

    nonisolated var allPlayers: [FantasyDisplayPlayer] {
        (starters + bench).sorted { $0.pickPosition < $1.pickPosition }
    }

    nonisolated var hasPlayerInPlay: Bool {
        allPlayers.contains(where: \.isPlayingNow)
    }

    nonisolated var currentTeamValueMillions: Double {
        reportedTeamValueMillions ?? allPlayers.reduce(0) { $0 + $1.nowCostMillions }
    }

    nonisolated var resolvedCurrentScore: Int {
        isEstimatedScore
            ? estimatedCurrentScore
            : totalPoints
    }

    nonisolated var scorePhase: ScorePhase {
        guard hasStartedFixturesInGameweek else { return .expected }
        return isEstimatedScore ? .provisional : .final
    }

    nonisolated var hasActiveChip: Bool {
        !activeChips.isEmpty
    }

    nonisolated var hasBenchBoostActive: Bool {
        activeChips.contains(where: \.isBenchBoost)
    }

    nonisolated var hasTripleCaptainActive: Bool {
        activeChips.contains(where: \.isTripleCaptain)
    }

    nonisolated var activeBadgeChip: FantasyChip? {
        activeChips.first { $0.badgeAssetName != nil }
    }

    nonisolated var hasWildcardActive: Bool {
        activeChips.contains(where: \.isWildcard)
    }

    nonisolated var activeChipDisplayNames: [String] {
        activeChips.map(\.displayName)
    }

    nonisolated var activeChipSummaryText: String? {
        guard !activeChipDisplayNames.isEmpty else { return nil }
        let label = activeChipDisplayNames.count == 1 ? "Active chip" : "Active chips"
        return "\(label): \(activeChipDisplayNames.joined(separator: ", "))"
    }

    nonisolated var shouldShowCurrentScoreAsterisk: Bool {
        isEstimatedScore || hasActiveChip
    }

    nonisolated var resolvedCurrentScoreDisplay: String {
        "\(resolvedCurrentScore)\(shouldShowCurrentScoreAsterisk ? "*" : "")"
    }

    nonisolated var officialExpectedPointsNextGameweek: Double? {
        let expectedPoints = starters.reduce(into: 0.0) { total, player in
            guard let expectedPoints = player.officialExpectedPointsNextGameweek else { return }
            total += expectedPoints * Double(max(player.multiplier, 1))
        }
        let hasExpectedPoints = starters.contains { $0.officialExpectedPointsNextGameweek != nil }
        return hasExpectedPoints ? expectedPoints : nil
    }

    nonisolated var detailedExpectedPointsThisGameweek: Double? {
        let expectedPlayers = starters.filter(\.hasRemainingFixtureThisGameweek)
        if expectedPlayers.isEmpty {
            return hasStartedFixturesInGameweek ? Double(resolvedCurrentScore) : nil
        }
        guard expectedPlayers.allSatisfy({ $0.expectedPointsThisGameweek != nil }) else {
            return nil
        }

        let remainingExpectedPoints = expectedPlayers.reduce(0.0) { total, player in
            total + (player.expectedPointsThisGameweek ?? 0) * Double(max(player.multiplier, 1))
        }
        return Double(resolvedCurrentScore) + remainingExpectedPoints
    }

    func applyingExpectedPoints(
        _ expectedPointsByElementID: [Int: Double]
    ) -> FantasySquadDisplayData {
        func apply(_ player: FantasyDisplayPlayer) -> FantasyDisplayPlayer {
            guard player.hasRemainingFixtureThisGameweek else {
                return player.applyingExpectedPoints(nil)
            }
            return player.applyingExpectedPoints(
                expectedPointsByElementID[player.elementID] ?? player.expectedPointsThisGameweek
            )
        }

        return FantasySquadDisplayData(
            gameweekID: gameweekID,
            gameweekTitle: gameweekTitle,
            deadlineGameweekID: deadlineGameweekID,
            deadlineTime: deadlineTime,
            totalPoints: totalPoints,
            gameweekAverageScore: gameweekAverageScore,
            hasActiveFixtures: hasActiveFixtures,
            hasStartedFixturesInGameweek: hasStartedFixturesInGameweek,
            hasFixturesPlayedToday: hasFixturesPlayedToday,
            isEstimatedScore: isEstimatedScore,
            estimatedCurrentScore: estimatedCurrentScore,
            scoreCalculationRulesApplied: scoreCalculationRulesApplied,
            rank: rank,
            overallRank: overallRank,
            transfersCost: transfersCost,
            pointsOnBench: pointsOnBench,
            activeChips: activeChips,
            goalkeepers: goalkeepers.map(apply),
            defenders: defenders.map(apply),
            midfielders: midfielders.map(apply),
            forwards: forwards.map(apply),
            bench: bench.map(apply),
            reportedTeamValueMillions: reportedTeamValueMillions,
            officialAutomaticSubs: officialAutomaticSubs
        )
    }

    func projectedGameweekPoints(
        using section: FantasyAssistantManagerResponse.ExpectedPointsSection
    ) -> Double {
        Double(resolvedCurrentScore) + remainingExpectedPoints(using: section)
    }

    func remainingExpectedPoints(
        using section: FantasyAssistantManagerResponse.ExpectedPointsSection
    ) -> Double {
        let startersByElementID = Dictionary(uniqueKeysWithValues: starters.map { ($0.elementID, $0) })
        let benchByElementID = Dictionary(uniqueKeysWithValues: bench.map { ($0.elementID, $0) })

        let startersRemaining = section.starters.reduce(0.0) { sum, expectedPlayer in
            guard let player = startersByElementID[expectedPlayer.elementID],
                  player.hasRemainingFixtureThisGameweek else {
                return sum
            }
            return sum + (expectedPlayer.expectedPointsNextGameweek * Double(max(player.multiplier, 1)))
        }

        let benchRemaining: Double
        if hasBenchBoostActive {
            benchRemaining = section.bench.reduce(0.0) { sum, expectedPlayer in
                guard let player = benchByElementID[expectedPlayer.elementID],
                      player.hasRemainingFixtureThisGameweek else {
                    return sum
                }
                return sum + (expectedPlayer.expectedPointsNextGameweek * Double(max(player.multiplier, 1)))
            }
        } else {
            benchRemaining = 0
        }

        return startersRemaining + benchRemaining
    }

    func matchesAssistantExpectedPointsSection(
        _ section: FantasyAssistantManagerResponse.ExpectedPointsSection?,
        eventID: Int?
    ) -> Bool {
        guard let section else { return false }
        if let eventID, eventID > 0, eventID != gameweekID {
            return false
        }

        let expectedPlayers = section.starters + section.bench
        guard expectedPlayers.count == allPlayers.count else {
            return false
        }

        return Set(expectedPlayers.map(\.elementID)) == Set(allPlayers.map(\.elementID))
    }

    func applyingExpectedPoints(
        _ section: FantasyAssistantManagerResponse.ExpectedPointsSection?
    ) -> FantasySquadDisplayData {
        guard let section else { return self }

        let shouldPreferCurrentGameweekExpectedPoints =
            allPlayers.contains { $0.hasRemainingFixtureThisGameweek }

        let starterExpectedPointsByElementID = Dictionary(
            uniqueKeysWithValues: section.starters.map { ($0.elementID, $0.expectedPointsNextGameweek) }
        )
        let benchExpectedPointsByElementID = Dictionary(
            uniqueKeysWithValues: section.bench.map { ($0.elementID, $0.expectedPointsNextGameweek) }
        )

        func expectedPointsValue(
            for player: FantasyDisplayPlayer,
            expectedPointsByElementID: [Int: Double]
        ) -> Double? {
            if shouldPreferCurrentGameweekExpectedPoints {
                if player.hasRemainingFixtureThisGameweek,
                   let baseExpectedPoints = expectedPointsByElementID[player.elementID] {
                    let adjustedExpectedPoints = baseExpectedPoints * Double(max(player.multiplier, 1))
                    return adjustedExpectedPoints
                }
                return nil
            }

            guard let baseExpectedPoints = expectedPointsByElementID[player.elementID] else {
                return nil
            }
            let adjustedExpectedPoints = baseExpectedPoints * Double(max(player.multiplier, 1))
            return adjustedExpectedPoints
        }

        let goalkeepers = goalkeepers.map { player in
            player.applyingExpectedPoints(
                expectedPointsValue(for: player, expectedPointsByElementID: starterExpectedPointsByElementID)
            )
        }
        let defenders = defenders.map { player in
            player.applyingExpectedPoints(
                expectedPointsValue(for: player, expectedPointsByElementID: starterExpectedPointsByElementID)
            )
        }
        let midfielders = midfielders.map { player in
            player.applyingExpectedPoints(
                expectedPointsValue(for: player, expectedPointsByElementID: starterExpectedPointsByElementID)
            )
        }
        let forwards = forwards.map { player in
            player.applyingExpectedPoints(
                expectedPointsValue(for: player, expectedPointsByElementID: starterExpectedPointsByElementID)
            )
        }
        let bench = bench.map { player in
            player.applyingExpectedPoints(
                expectedPointsValue(for: player, expectedPointsByElementID: benchExpectedPointsByElementID)
            )
        }

        return FantasySquadDisplayData(
            gameweekID: gameweekID,
            gameweekTitle: gameweekTitle,
            deadlineGameweekID: deadlineGameweekID,
            deadlineTime: deadlineTime,
            totalPoints: totalPoints,
            gameweekAverageScore: gameweekAverageScore,
            hasActiveFixtures: hasActiveFixtures,
            hasStartedFixturesInGameweek: hasStartedFixturesInGameweek,
            hasFixturesPlayedToday: hasFixturesPlayedToday,
            isEstimatedScore: isEstimatedScore,
            estimatedCurrentScore: estimatedCurrentScore,
            scoreCalculationRulesApplied: scoreCalculationRulesApplied,
            rank: rank,
            overallRank: overallRank,
            transfersCost: transfersCost,
            pointsOnBench: pointsOnBench,
            activeChips: activeChips,
            goalkeepers: goalkeepers,
            defenders: defenders,
            midfielders: midfielders,
            forwards: forwards,
            bench: bench,
            reportedTeamValueMillions: reportedTeamValueMillions,
            officialAutomaticSubs: officialAutomaticSubs
        )
    }

    nonisolated var benchContributions: [FantasyBenchContribution] {
        guard hasStartedFixturesInGameweek else { return [] }
        return FantasyAutoSubResolver.resolve(
            starters: starters, bench: bench, benchBoost: hasBenchBoostActive,
            official: officialAutomaticSubs, isFinal: !isEstimatedScore
        )
    }

    nonisolated var effectivePlayerMultipliersByElementID: [Int: Int] {
        var multipliersByElementID: [Int: Int] = [:]

        for starter in starters {
            multipliersByElementID[starter.elementID] = max(starter.multiplier, 0)
        }
        for benchPlayer in bench {
            multipliersByElementID[benchPlayer.elementID] = hasBenchBoostActive ? 1 : 0
        }

        for contribution in benchContributions {
            if let outgoing = contribution.outgoing {
                multipliersByElementID[outgoing.elementID] = 0
            }
            multipliersByElementID[contribution.incoming.elementID] = 1
        }

        if let captain = starters.first(where: { $0.isCaptain && $0.shouldAutoSubAsNonParticipant }),
           let viceCaptain = allPlayers.first(where: { $0.isViceCaptain && $0.isEligibleAutoSubReplacement }) {
            let captainMultiplier = max(captain.multiplier, viceCaptain.multiplier, 2)
            multipliersByElementID[captain.elementID] = 0
            multipliersByElementID[viceCaptain.elementID] = captainMultiplier
        }

        return multipliersByElementID
    }

    nonisolated var effectivePlayerContributions: [FantasyEffectivePlayerContribution] {
        let multipliersByElementID = effectivePlayerMultipliersByElementID

        return allPlayers.compactMap { player in
            let points = player.rawPoints * (multipliersByElementID[player.elementID] ?? 0)
            guard points != 0 else { return nil }
            return FantasyEffectivePlayerContribution(
                elementID: player.elementID,
                displayName: player.displayName,
                fullName: player.fullName,
                teamName: player.teamName,
                points: points
            )
        }
    }

    func matchSquadSection(forTeamName teamName: String) -> FantasyMatchTeamSquadSection? {
        let normalizedTeamName = Self.normalizedMatchSquadTeamName(teamName)
        let matchedPlayers = allPlayers
            .filter { Self.normalizedMatchSquadTeamName($0.teamName) == normalizedTeamName }
            .sorted { lhs, rhs in
                if lhs.isStarter != rhs.isStarter {
                    return lhs.isStarter && !rhs.isStarter
                }
                if lhs.pickPosition != rhs.pickPosition {
                    return lhs.pickPosition < rhs.pickPosition
                }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }

        guard !matchedPlayers.isEmpty else { return nil }

        return FantasyMatchTeamSquadSection(
            teamName: teamName,
            starters: matchedPlayers.filter(\.isStarter),
            bench: matchedPlayers.filter { !$0.isStarter }
        )
    }

    private static func normalizedMatchSquadTeamName(_ value: String) -> String {
        TeamIdentityStore.normalizedKey(TeamIdentityStore.shared.canonicalName(for: value))
    }
}

struct FantasyPlayerDetailsData: Hashable {
    enum StatusSeverity: String, Hashable {
        case warning
        case info
    }

    struct StatusUpdate: Hashable, Identifiable {
        let message: String
        let severity: StatusSeverity

        var id: String {
            "\(severity.rawValue)-\(message)"
        }
    }

    struct Metric: Hashable {
        let title: String
        let value: String
    }

    struct PointsBreakdownItem: Hashable, Identifiable {
        let title: String
        let points: Int

        var id: String {
            title
        }
    }

    struct FormItem: Hashable, Identifiable {
        let gameweek: Int
        let opponentTeamID: Int?
        let opponentTeamName: String
        let wasHome: Bool?
        let points: Int?
        let isBlank: Bool

        var id: String {
            "\(gameweek)-\(opponentTeamID ?? -1)-\(wasHome ?? false)-\(points ?? -1)-\(isBlank)"
        }
    }

    struct UpcomingFixture: Hashable, Identifiable {
        let gameweek: Int
        let opponentTeamID: Int?
        let opponentTeamName: String
        let isHome: Bool?
        let difficulty: Int?
        let isBlank: Bool
        let teamAttackingStrengthMultiplier: Double
        let opponentDefensiveWeaknessMultiplier: Double

        var fixtureID: Int? = nil
        var kickoff: String? = nil
        var shortName: String = ""
        var id: String {
            fixtureID.map { "fixture-\($0)" } ?? "\(gameweek)-\(opponentTeamID ?? -1)-\(String(describing: isHome))"
        }
    }

    struct HistoryRow: Hashable, Identifiable {
        let gameweek: Int
        let opponentTeamID: Int
        let opponentTeamName: String
        let wasHome: Bool
        var points: Int
        let starts: Int
        var minutes: Int
        var goalsScored: Int
        var assists: Int
        let expectedGoals: String

        var source: FantasyElementSummaryHistory? = nil
        var fixtureID: Int? = nil
        var shortName: String = ""
        var homeScore: Int? = nil
        var awayScore: Int? = nil
        var liveStatus: String? = nil
        var beforeKickoff = false
        var awaitingPoints = false
        var awaitingMinutes = false

        var scoreLabel: String {
            beforeKickoff ? "TBC" : awaitingPoints ? "—" : String(points)
        }

        var formLabel: String {
            beforeKickoff || awaitingPoints ? scoreLabel : scoreLabel + (points == 1 ? " pt" : " pts")
        }

        var appearancePoints: Int? {
            beforeKickoff || awaitingMinutes ? nil : FantasyPlayerDetailsBuilder.appearancePoints(for: minutes)
        }

        var id: String {
            fixtureID.map { "fixture-\($0)" } ?? "\(gameweek)-\(opponentTeamID)-\(wasHome)"
        }

        var result: String {
            guard let homeScore, let awayScore else { return liveStatus ?? "—" }
            let (us, them) = wasHome ? (homeScore, awayScore) : (awayScore, homeScore)
            let status = liveStatus ?? (us == them ? "D" : us > them ? "W" : "L")
            return "\(status) \(us)–\(them)"
        }
    }

    struct SeasonTotals: Hashable {
        let minutes: Int
        let goals: Int
        let assists: Int
        let cleanSheets: Int
        let goalsConceded: Int
        let saves: Int
        let bonus: Int
        let penaltiesSaved: Int
        let yellowCards: Int
        let redCards: Int
    }

    let elementID: Int
    let playerName: String
    let teamName: String
    let profileImageURL: URL?
    let teamID: Int
    let position: String
    let positionType: FantasyPositionType
    let fplCurrentGameweekID: Int?
    let fplNextGameweekID: Int?
    let fplExpectedPointsThisGameweek: Double?
    let fplExpectedPointsNextGameweek: Double?
    let chanceOfPlayingThisRound: Int?
    let chanceOfPlayingNextRound: Int?
    let ownershipPercent: Double
    let totalManagers: Int?
    let seasonTotals: SeasonTotals
    let statusUpdates: [StatusUpdate]
    let injuryExpectedReturn: String?
    let metrics: [Metric]
    let latestPointsBreakdown: [PointsBreakdownItem]
    let formItems: [FormItem]
    var upcomingFixtures: [UpcomingFixture]
    var historyRows: [HistoryRow]

    // Older servers only supply points and kickoff. Never mix in a non-FPL appearance.
    func including(_ live: PlayerLiveMatch?) -> Self {
        guard let live, let match = live.match, match.isInProgress || match.isFinished else { return self }
        var result = self
        func matches(_ id: Int?, _ kickoff: String?) -> Bool {
            if let fixture = live.fpl_fixture_id { return fixture == id }
            guard live.fpl_points != nil, let kickoff, let start = match.kickoffAt else { return false }
            return kickoff.prefix(19) == start.prefix(19)
        }
        let scheduled = upcomingFixtures.filter { matches($0.fixtureID, $0.kickoff) }
        let played = historyRows.filter { matches($0.fixtureID, $0.source?.kickoffTime) }
        guard played.count <= 1, scheduled.count <= 1 else { return self }
        var row: HistoryRow
        if let existing = played.first {
            row = existing
        } else if let fixture = scheduled.first, let opponent = fixture.opponentTeamID {
            row = HistoryRow(gameweek: fixture.gameweek, opponentTeamID: opponent,
                opponentTeamName: fixture.opponentTeamName, wasHome: fixture.isHome == true,
                points: 0, starts: 0, minutes: 0, goalsScored: 0, assists: 0, expectedGoals: "—",
                fixtureID: fixture.fixtureID, shortName: fixture.shortName, awaitingPoints: live.fpl_points == nil)
        } else { return self }
        row.liveStatus = match.isFinished ? nil : (match.scoreStatus == "HT" ? "HT" : "Live")
        row.homeScore = match.homeScore ?? row.homeScore
        row.awayScore = match.awayScore ?? row.awayScore
        if row.beforeKickoff {
            row.awaitingPoints = live.fpl_points == nil
            row.awaitingMinutes = live.stats?.minutesPlayed == nil
            row.beforeKickoff = false
        } else {
            row.awaitingMinutes = row.source == nil && live.stats?.minutesPlayed == nil
        }
        row.points = live.fpl_points ?? row.points
        if !match.isFinished || row.source == nil || (live.stats?.minutesPlayed ?? 0) > row.minutes {
            row.minutes = live.stats?.minutesPlayed ?? row.minutes
            row.goalsScored = live.stats?.goals ?? row.goalsScored
            row.assists = live.stats?.assists ?? row.assists
        }
        result.upcomingFixtures.removeAll { matches($0.fixtureID, $0.kickoff) }
        if let index = result.historyRows.firstIndex(where: { $0.id == row.id }) {
            result.historyRows[index] = row
        } else {
            result.historyRows.insert(row, at: 0)
        }
        return result
    }
}

extension FantasyPlayerDetailsData {
    var hasAvailabilityIssue: Bool {
        if let chance = [chanceOfPlayingThisRound, chanceOfPlayingNextRound].compactMap({ $0 }).min(),
           chance < 100 {
            return true
        }
        return statusUpdates.contains { $0.severity == .warning } ||
            PlayerDatePresentation.date(from: injuryExpectedReturn) != nil
    }

    var hasStatusUpdateContent: Bool {
        !statusUpdates.isEmpty || PlayerDatePresentation.date(from: injuryExpectedReturn) != nil
    }
}

enum FantasyPlayerAvailabilityResolver {
    static func bsdTeamID(
        forFPLTeamName teamName: String,
        in catalog: TeamCatalogResponse
    ) -> String? {
        let matchingTeam = catalog.teams.first { team in
            TeamIdentityStore.shared.matches(team.name, teamName) ||
                team.aliases.contains { TeamIdentityStore.shared.matches($0, teamName) }
        }
        return matchingTeam?.sourceTeamIDs.first {
            !$0.isEmpty && $0.allSatisfy(\.isNumber)
        }
    }

    static func injuryExpectedReturn(
        forElementID elementID: Int,
        in squad: TeamSquadResponse
    ) -> String? {
        guard let player = squad.players.first(where: { $0.fplElementID == elementID }),
              player.availability?.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare("injured") == .orderedSame,
              PlayerDatePresentation.date(from: player.injuryExpectedReturn) != nil else {
            return nil
        }
        return player.injuryExpectedReturn
    }
}

enum FantasyExpectedPointsEstimator {
    nonisolated static func estimate(
        details: FantasyPlayerDetailsData,
        fixture: FantasyPlayerDetailsData.UpcomingFixture,
        fixtureIndex: Int
    ) -> Double {
        let pointsPerMatch = metricDouble(details.metrics, title: "Pts / Match") ?? 0
        let form = metricDouble(details.metrics, title: "Form") ?? pointsPerMatch
        let recentRows = Array(details.historyRows.prefix(5))
        let recentMinutes = recentRows.reduce(0) { $0 + $1.minutes }
        let recentPoints = recentRows.reduce(0) { $0 + $1.points }
        let averageMinutes = recentRows.isEmpty
            ? 75.0
            : Double(recentMinutes) / Double(recentRows.count)
        let fallbackForm = max(0, (pointsPerMatch * 0.65) + (form * 0.35))
        let hasObservedPlayerData = recentMinutes > 0 || fallbackForm > 0
        let playerPointsPer90: Double
        if recentMinutes > 0 {
            playerPointsPer90 = Double(recentPoints) / Double(recentMinutes) * 90.0
        } else {
            playerPointsPer90 = fallbackForm > 0
                ? fallbackForm
                : positionBaselinePointsPer90(details.positionType)
        }

        let fplProjection = resolvedFPLProjection(details: details, fixture: fixture)
        let modelledPointsPer90: Double
        if !hasObservedPlayerData,
           fplProjection == nil,
           let fplAnchor = fplAnchoredPointsPer90(
               details: details,
               averageMinutes: averageMinutes,
               relativeTo: fixture
           ) {
            modelledPointsPer90 = fplAnchor
        } else {
            modelledPointsPer90 = playerPointsPer90
        }
        let modelledProjection = projectionMultiplier(
            details: details,
            fixture: fixture,
            averageMinutes: averageMinutes
        ) * max(0, modelledPointsPer90)

        let displayed: Double
        if let fplProjection {
            displayed = (fplProjection * 0.70) + (modelledProjection * 0.30)
        } else {
            displayed = modelledProjection
        }
        let horizonDecay = max(0.85, 1.0 - (Double(fixtureIndex) * 0.02))
        return (min(max(displayed * horizonDecay, 0.0), 20.0) * 10).rounded() / 10
    }

    private nonisolated static func fplAnchoredPointsPer90(
        details: FantasyPlayerDetailsData,
        averageMinutes: Double,
        relativeTo fixture: FantasyPlayerDetailsData.UpcomingFixture
    ) -> Double? {
        let candidates = [
            (details.fplCurrentGameweekID, details.fplExpectedPointsThisGameweek),
            (details.fplNextGameweekID, details.fplExpectedPointsNextGameweek)
        ].compactMap { gameweekID, expectedPoints -> (fixture: FantasyPlayerDetailsData.UpcomingFixture, expectedPoints: Double)? in
            guard let gameweekID,
                  let expectedPoints,
                  expectedPoints > 0,
                  let fixture = details.upcomingFixtures.first(where: {
                      !$0.isBlank && $0.gameweek == gameweekID
                  }) else {
                return nil
            }
            return (fixture, resolvedFPLProjection(details: details, fixture: fixture) ?? expectedPoints)
        }

        guard let anchor = candidates.min(by: {
            abs($0.fixture.gameweek - fixture.gameweek) < abs($1.fixture.gameweek - fixture.gameweek)
        }) else {
            return nil
        }

        let multiplier = projectionMultiplier(
            details: details,
            fixture: anchor.fixture,
            averageMinutes: averageMinutes
        )
        guard multiplier > 0 else { return nil }
        return anchor.expectedPoints / multiplier
    }

    private nonisolated static func projectionMultiplier(
        details: FantasyPlayerDetailsData,
        fixture: FantasyPlayerDetailsData.UpcomingFixture,
        averageMinutes: Double
    ) -> Double {
        let chanceOfPlaying = resolvedChanceOfPlaying(details: details, fixture: fixture)
        let expectedMinutes = min(max(averageMinutes * chanceOfPlaying, 0), 90)
        return (expectedMinutes / 90.0) *
            positionMultiplier(details.positionType) *
            fixtureDifficultyMultiplier(fixture.difficulty) *
            fixture.teamAttackingStrengthMultiplier *
            fixture.opponentDefensiveWeaknessMultiplier
    }

    private nonisolated static func resolvedFPLProjection(
        details: FantasyPlayerDetailsData,
        fixture: FantasyPlayerDetailsData.UpcomingFixture
    ) -> Double? {
        let games = details.upcomingFixtures.filter { !$0.isBlank && $0.gameweek == fixture.gameweek }.count
            + details.historyRows.filter { $0.gameweek == fixture.gameweek }.count
        let divisor = Double(max(1, games))
        if fixture.gameweek == details.fplCurrentGameweekID {
            return details.fplExpectedPointsThisGameweek.map { $0 / divisor }
        }
        if fixture.gameweek == details.fplNextGameweekID {
            return details.fplExpectedPointsNextGameweek.map { $0 / divisor }
        }
        return nil
    }

    private nonisolated static func resolvedChanceOfPlaying(
        details: FantasyPlayerDetailsData,
        fixture: FantasyPlayerDetailsData.UpcomingFixture
    ) -> Double {
        let rawChance: Int?
        if fixture.gameweek == details.fplCurrentGameweekID {
            rawChance = details.chanceOfPlayingThisRound
        } else {
            rawChance = details.chanceOfPlayingNextRound
        }
        return Double(min(max(rawChance ?? 100, 0), 100)) / 100.0
    }

    private nonisolated static func positionMultiplier(_ position: FantasyPositionType) -> Double {
        switch position {
        case .goalkeeper: return 0.92
        case .defender: return 0.96
        case .midfielder: return 1.05
        case .forward: return 1.08
        }
    }

    private nonisolated static func positionBaselinePointsPer90(_ position: FantasyPositionType) -> Double {
        switch position {
        case .goalkeeper: return 3.2
        case .defender: return 3.4
        case .midfielder: return 3.8
        case .forward: return 4.0
        }
    }

    private nonisolated static func fixtureDifficultyMultiplier(_ difficulty: Int?) -> Double {
        switch difficulty ?? 3 {
        case ...1: return 1.18
        case 2: return 1.09
        case 3: return 1.0
        case 4: return 0.92
        default: return 0.82
        }
    }

    private nonisolated static func metricDouble(
        _ metrics: [FantasyPlayerDetailsData.Metric],
        title: String
    ) -> Double? {
        guard let value = metrics.first(where: { $0.title == title })?.value else {
            return nil
        }
        let normalized = value
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(normalized)
    }
}

enum FantasyPlayerDetailsBuilder {
    static func build(
        elementID: Int,
        gameweekID: Int,
        bootstrap: FantasyBootstrapLookup,
        summary: FantasyElementSummaryResponse,
        injuryExpectedReturn: String? = nil
    ) throws -> FantasyPlayerDetailsData {
        guard let element = bootstrap.elements.first(where: { $0.id == elementID }) else {
            throw FantasyPublicAPIError.decodeFailed(
                operation: "fpl_element_summary",
                underlying: NSError(domain: "Fantasy", code: -1, userInfo: [NSLocalizedDescriptionKey: "Missing bootstrap element for player \(elementID)."])
            )
        }

        let teamsByID = Dictionary(uniqueKeysWithValues: bootstrap.teams.map { ($0.id, $0) })
        let positionByID = Dictionary(uniqueKeysWithValues: bootstrap.elementTypes.map { ($0.id, $0.singularName) })
        let team = teamsByID[element.team]
        let teamName = team?.name ?? "Unknown Team"
        let position = positionByID[element.elementType] ?? "Player"

        let sortedHistory = summary.history.sorted { lhs, rhs in
            if lhs.round != rhs.round {
                return lhs.round > rhs.round
            }
            return (lhs.kickoffTime ?? "") > (rhs.kickoffTime ?? "")
        }
        let hasSeasonParticipation = sortedHistory.contains { $0.minutes > 0 }
        let positionType = FantasyPositionType(rawValue: element.elementType)
        let averageAttackHome = averagePositive(bootstrap.teams.compactMap(\.strengthAttackHome))
        let averageAttackAway = averagePositive(bootstrap.teams.compactMap(\.strengthAttackAway))
        let averageDefenceHome = averagePositive(bootstrap.teams.compactMap(\.strengthDefenceHome))
        let averageDefenceAway = averagePositive(bootstrap.teams.compactMap(\.strengthDefenceAway))

        let latestGameweekPoints = sortedHistory
            .filter { $0.round == gameweekID }
            .reduce(0) { $0 + $1.totalPoints }
        let resolvedLatestPoints = latestGameweekPoints > 0 ? latestGameweekPoints : (element.eventPoints ?? 0)

        var statusUpdates: [FantasyPlayerDetailsData.StatusUpdate] = []
        var seenStatusMessages = Set<String>()

        func appendStatus(
            _ message: String,
            severity: FantasyPlayerDetailsData.StatusSeverity
        ) {
            let normalized = message
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !normalized.isEmpty else { return }
            guard !seenStatusMessages.contains(normalized) else { return }
            seenStatusMessages.insert(normalized)
            statusUpdates.append(
                FantasyPlayerDetailsData.StatusUpdate(
                    message: message.trimmingCharacters(in: .whitespacesAndNewlines),
                    severity: severity
                )
            )
        }

        if let chance = element.chanceOfPlayingNextRound, chance < 100 {
            if chance == 0 {
                appendStatus("Unavailable - 0% chance of playing", severity: .warning)
            } else {
                appendStatus("Knock - \(chance)% chance of playing", severity: .warning)
            }
        }
        let news = (element.news ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !news.isEmpty {
            appendStatus(news, severity: .warning)
        }

        let playedIDs = Set(sortedHistory.compactMap(\.fixtureID))
        let scheduled = summary.fixtures.filter { $0.finished != true && !playedIDs.contains($0.fixtureID ?? -1) }
        let fixtureEventIDs = Set(scheduled.compactMap(\.event))
        let hasUnfinishedCurrentGameweekFixture = fixtureEventIDs.contains(gameweekID)
        let fixturesStartGameweek = hasUnfinishedCurrentGameweekFixture ? gameweekID : (gameweekID + 1)
        let upcomingGameweekRange = fixturesStartGameweek...(fixturesStartGameweek + 4)
        let lastWeek = fixtureEventIDs.max() ?? 0
        if let firstBlankGameweek = upcomingGameweekRange.first(where: { $0 <= lastWeek && !fixtureEventIDs.contains($0) }) {
            appendStatus(
                "This player currently has no Premier League fixture in Gameweek \(firstBlankGameweek).",
                severity: .info
            )
        }

        let upcomingCandidates: [FantasyElementSummaryFixture] = scheduled
            .sorted { lhs, rhs in
                let leftEvent = lhs.event ?? Int.max
                let rightEvent = rhs.event ?? Int.max
                if leftEvent != rightEvent {
                    return leftEvent < rightEvent
                }
                return (lhs.kickoffTime ?? "~") < (rhs.kickoffTime ?? "~")
            }

        var upcoming = upcomingCandidates.compactMap { fixture -> FantasyPlayerDetailsData.UpcomingFixture? in
            guard let resolvedOpponentTeam = resolveOpponentTeamID(fixture: fixture, playerTeamID: element.team)
            else { return nil }
            let isHome = fixture.isHome ?? (fixture.teamH == element.team)
            let playerTeam = teamsByID[element.team]
            let opponentTeam = teamsByID[resolvedOpponentTeam]
            let playerAttack = isHome
                ? playerTeam?.strengthAttackHome
                : playerTeam?.strengthAttackAway
            let opponentDefence = isHome
                ? opponentTeam?.strengthDefenceAway
                : opponentTeam?.strengthDefenceHome
            let attackAverage = isHome ? averageAttackHome : averageAttackAway
            let defenceAverage = isHome ? averageDefenceAway : averageDefenceHome

            return FantasyPlayerDetailsData.UpcomingFixture(
                gameweek: fixture.event ?? 0,
                opponentTeamID: resolvedOpponentTeam,
                opponentTeamName: teamsByID[resolvedOpponentTeam]?.name ?? "Unknown",
                isHome: isHome,
                difficulty: fixture.difficulty,
                isBlank: false,
                teamAttackingStrengthMultiplier: normalizedStrength(
                    value: playerAttack,
                    average: attackAverage,
                    inverted: false
                ),
                opponentDefensiveWeaknessMultiplier: normalizedStrength(
                    value: opponentDefence,
                    average: defenceAverage,
                    inverted: true
                ),
                fixtureID: fixture.fixtureID, kickoff: fixture.kickoffTime, shortName: opponentTeam?.shortName ?? ""
            )
        }
        // Keep known blanks in the detailed schedule without inventing weeks after the season.
        for gw in upcomingGameweekRange where gw <= lastWeek && !fixtureEventIDs.contains(gw) {
            let blank = FantasyPlayerDetailsData.UpcomingFixture(gameweek: gw, opponentTeamID: nil,
                opponentTeamName: "No game", isHome: nil, difficulty: nil, isBlank: true,
                teamAttackingStrengthMultiplier: 1, opponentDefensiveWeaknessMultiplier: 1)
            upcoming.insert(blank, at: upcoming.firstIndex { $0.gameweek > gw || $0.gameweek == 0 } ?? upcoming.endIndex)
        }

        let metrics: [FantasyPlayerDetailsData.Metric] = [
            .init(title: "Price", value: formatPrice(element.nowCost)),
            .init(title: "Form", value: hasSeasonParticipation ? formatDecimalString(element.form) : "0.0"),
            .init(title: "Pts / Match", value: hasSeasonParticipation ? formatDecimalString(element.pointsPerGame) : "0.0"),
            .init(title: "Latest GW Pts", value: "\(resolvedLatestPoints)"),
            .init(title: "Total Pts", value: hasSeasonParticipation ? formatInt(element.totalPoints) : "0"),
            .init(title: "Total Bonus", value: hasSeasonParticipation ? formatInt(element.bonus) : "0"),
            .init(title: "ICT Index", value: formatDecimalString(element.ictIndex)),
            .init(title: "TSB %", value: formatPercent(element.selectedByPercent))
        ]

        let latestHistoryRows: [FantasyElementSummaryHistory] = {
            let rowsForSelectedGW = sortedHistory.filter { $0.round == gameweekID }
            if !rowsForSelectedGW.isEmpty {
                return rowsForSelectedGW
            }
            guard let latestRound = sortedHistory.first?.round else { return [] }
            return sortedHistory.filter { $0.round == latestRound }
        }()
        let currentGameweekRows = sortedHistory.filter { $0.round == gameweekID }
        let hasPlayedCurrentGameweek = currentGameweekRows.contains { $0.minutes > 0 }
        let shouldHideLatestBreakdown =
            resolvedLatestPoints == 0 &&
            hasUnfinishedCurrentGameweekFixture &&
            !hasPlayedCurrentGameweek

        let latestPointsBreakdownItems: [FantasyPlayerDetailsData.PointsBreakdownItem]
        if shouldHideLatestBreakdown {
            latestPointsBreakdownItems = []
        } else {
            latestPointsBreakdownItems = latestPointsBreakdown(
                rows: latestHistoryRows,
                positionType: positionType,
                fallbackTotal: resolvedLatestPoints
            )
        }

        let sortedHistoryForLookup = sortedHistory.sorted { lhs, rhs in
            if lhs.round != rhs.round {
                return lhs.round > rhs.round
            }
            return (lhs.kickoffTime ?? "") > (rhs.kickoffTime ?? "")
        }
        let recentGameweeks = stride(from: gameweekID, through: max(1, gameweekID - 2), by: -1)
        let formItems = recentGameweeks.map { gw in
            guard let row = sortedHistoryForLookup.first(where: { $0.round == gw }) else {
                return FantasyPlayerDetailsData.FormItem(
                    gameweek: gw,
                    opponentTeamID: nil,
                    opponentTeamName: "No game",
                    wasHome: nil,
                    points: nil,
                    isBlank: true
                )
            }

            return FantasyPlayerDetailsData.FormItem(
                gameweek: row.round,
                opponentTeamID: row.opponentTeam,
                opponentTeamName: teamsByID[row.opponentTeam]?.name ?? "Unknown",
                wasHome: row.wasHome,
                points: row.totalPoints,
                isBlank: false
            )
        }

        let historyRows = sortedHistory.map { row in
            FantasyPlayerDetailsData.HistoryRow(
                gameweek: row.round,
                opponentTeamID: row.opponentTeam,
                opponentTeamName: teamsByID[row.opponentTeam]?.name ?? "Unknown",
                wasHome: row.wasHome,
                points: row.totalPoints,
                starts: row.starts,
                minutes: row.minutes,
                goalsScored: row.goalsScored,
                assists: row.assists,
                expectedGoals: formatDecimalString(row.expectedGoals),
                source: row, fixtureID: row.fixtureID, shortName: teamsByID[row.opponentTeam]?.shortName ?? "",
                homeScore: row.homeScore, awayScore: row.awayScore,
                // FPL publishes zero-filled history rows as soon as the gameweek opens.
                beforeKickoff: row.totalPoints == 0 && row.minutes == 0 && row.homeScore == nil && row.awayScore == nil &&
                    (FantasyFixtureLiveStateResolver.parseISO8601Date(row.kickoffTime) ?? .distantPast) > Date()
            )
        }

        let fullName = "\(element.firstName) \(element.secondName)".trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPlayerName = fullName.isEmpty ? element.webName : fullName
        let seasonTotals = FantasyPlayerDetailsData.SeasonTotals(
            minutes: sortedHistory.reduce(0) { $0 + $1.minutes },
            goals: sortedHistory.reduce(0) { $0 + $1.goalsScored },
            assists: sortedHistory.reduce(0) { $0 + $1.assists },
            cleanSheets: sortedHistory.reduce(0) { $0 + $1.cleanSheets },
            goalsConceded: sortedHistory.reduce(0) { $0 + $1.goalsConceded },
            saves: sortedHistory.reduce(0) { $0 + $1.saves },
            bonus: sortedHistory.reduce(0) { $0 + $1.bonus },
            penaltiesSaved: sortedHistory.reduce(0) { $0 + $1.penaltiesSaved },
            yellowCards: sortedHistory.reduce(0) { $0 + $1.yellowCards },
            redCards: sortedHistory.reduce(0) { $0 + $1.redCards }
        )

        return FantasyPlayerDetailsData(
            elementID: elementID,
            playerName: resolvedPlayerName,
            teamName: teamName,
            profileImageURL: FantasyPlayerProfileImageURL.make(fromPlayerCode: element.playerCode),
            teamID: element.team,
            position: position,
            positionType: positionType ?? .midfielder,
            fplCurrentGameweekID: bootstrap.events.first(where: { $0.isCurrent == true })?.id,
            fplNextGameweekID: bootstrap.events.first(where: { $0.isNext == true })?.id,
            fplExpectedPointsThisGameweek: element.expectedPointsThisGameweek.flatMap(Double.init),
            fplExpectedPointsNextGameweek: element.expectedPointsNextGameweek.flatMap(Double.init),
            chanceOfPlayingThisRound: element.chanceOfPlayingThisRound,
            chanceOfPlayingNextRound: element.chanceOfPlayingNextRound,
            ownershipPercent: element.selectedByPercent.flatMap(Double.init) ?? 0,
            totalManagers: bootstrap.totalPlayers,
            seasonTotals: seasonTotals,
            statusUpdates: statusUpdates,
            injuryExpectedReturn: injuryExpectedReturn,
            metrics: metrics,
            latestPointsBreakdown: latestPointsBreakdownItems,
            formItems: formItems,
            upcomingFixtures: Array(upcoming),
            historyRows: historyRows
        )
    }

    private static func formatPrice(_ raw: Int?) -> String {
        guard let raw else { return "-" }
        return String(format: "£%.1fm", Double(raw) / 10.0)
    }

    private static func averagePositive(_ values: [Int]) -> Double {
        let positiveValues = values.filter { $0 > 0 }
        guard !positiveValues.isEmpty else { return 1.0 }
        return Double(positiveValues.reduce(0, +)) / Double(positiveValues.count)
    }

    private static func normalizedStrength(
        value: Int?,
        average: Double,
        inverted: Bool
    ) -> Double {
        guard let value, value > 0, average > 0 else { return 1.0 }
        let ratio = inverted ? average / Double(value) : Double(value) / average
        return min(max(ratio, 0.75), 1.25)
    }

    private static func formatInt(_ value: Int?) -> String {
        guard let value else { return "-" }
        return "\(value)"
    }

    private static func formatDecimalString(_ value: String?) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "-" : trimmed
    }

    private static func formatPercent(_ value: String?) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "-" }
        return "\(trimmed)%"
    }

    private static func latestPointsBreakdown(
        rows: [FantasyElementSummaryHistory],
        positionType: FantasyPositionType?,
        fallbackTotal: Int
    ) -> [FantasyPlayerDetailsData.PointsBreakdownItem] {
        guard !rows.isEmpty else {
            return [
                FantasyPlayerDetailsData.PointsBreakdownItem(
                    title: "Total points",
                    points: fallbackTotal
                )
            ]
        }

        var totals: [String: Int] = [
            "Appearance": 0,
            "Goals": 0,
            "Assists": 0,
            "Clean sheets": 0,
            "Bonus": 0,
            "Saves": 0,
            "Pen saves": 0,
            "Conceded": 0,
            "Pen misses": 0,
            "Own goals": 0,
            "Yellow cards": 0,
            "Red cards": 0
        ]

        let goalPoints = goalPointsPerGoal(for: positionType)
        let cleanSheetPoints = cleanSheetPointsValue(for: positionType)
        let concededApplies = (positionType == .goalkeeper || positionType == .defender)
        let savePointsApplies = positionType == .goalkeeper

        for row in rows {
            totals["Appearance", default: 0] += appearancePoints(for: row.minutes)
            totals["Goals", default: 0] += row.goalsScored * goalPoints
            totals["Assists", default: 0] += row.assists * 3
            totals["Clean sheets", default: 0] += row.cleanSheets * cleanSheetPoints
            totals["Bonus", default: 0] += row.bonus

            if savePointsApplies {
                totals["Saves", default: 0] += row.saves / 3
                totals["Pen saves", default: 0] += row.penaltiesSaved * 5
            }
            if concededApplies {
                totals["Conceded", default: 0] -= row.goalsConceded / 2
            }

            totals["Pen misses", default: 0] -= row.penaltiesMissed * 2
            totals["Own goals", default: 0] -= row.ownGoals * 2
            totals["Yellow cards", default: 0] -= row.yellowCards
            totals["Red cards", default: 0] -= row.redCards * 3
        }

        let knownTotal = totals.values.reduce(0, +)
        let targetTotal = rows.reduce(0) { $0 + $1.totalPoints }
        let residual = targetTotal - knownTotal
        if residual != 0 {
            let hasDefensiveContribution = rows.contains { $0.defensiveContribution > 0 }
            let residualLabel: String
            if hasDefensiveContribution && residual > 0 {
                residualLabel = "Def. contribution"
            } else {
                residualLabel = "Other adjustments"
            }
            totals[residualLabel, default: 0] += residual
        }

        let orderedLabels: [String] = [
            "Appearance",
            "Goals",
            "Assists",
            "Clean sheets",
            "Bonus",
            "Def. contribution",
            "Saves",
            "Pen saves",
            "Conceded",
            "Pen misses",
            "Own goals",
            "Yellow cards",
            "Red cards",
            "Other adjustments"
        ]

        let detailedItems: [FantasyPlayerDetailsData.PointsBreakdownItem] = orderedLabels.compactMap { label -> FantasyPlayerDetailsData.PointsBreakdownItem? in
            guard let points = totals[label], points != 0 else { return nil }
            return FantasyPlayerDetailsData.PointsBreakdownItem(
                title: label,
                points: points
            )
        }

        if detailedItems.isEmpty {
            return [
                FantasyPlayerDetailsData.PointsBreakdownItem(
                    title: "Total points",
                    points: targetTotal
                )
            ]
        }
        return detailedItems
    }

    nonisolated static func appearancePoints(for minutes: Int) -> Int {
        if minutes <= 0 { return 0 }
        return minutes >= 60 ? 2 : 1
    }

    private static func goalPointsPerGoal(for positionType: FantasyPositionType?) -> Int {
        switch positionType {
        case .goalkeeper:
            return 10
        case .defender:
            return 6
        case .midfielder:
            return 5
        case .forward:
            return 4
        case .none:
            return 4
        }
    }

    private static func cleanSheetPointsValue(for positionType: FantasyPositionType?) -> Int {
        switch positionType {
        case .goalkeeper, .defender:
            return 4
        case .midfielder:
            return 1
        case .forward, .none:
            return 0
        }
    }

    private static func resolveOpponentTeamID(
        fixture: FantasyElementSummaryFixture,
        playerTeamID: Int
    ) -> Int? {
        if let opponentTeam = fixture.opponentTeam {
            return opponentTeam
        }
        if let isHome = fixture.isHome {
            if isHome {
                return fixture.teamA
            }
            return fixture.teamH
        }
        if let teamH = fixture.teamH, let teamA = fixture.teamA {
            return teamH == playerTeamID ? teamA : (teamA == playerTeamID ? teamH : nil)
        }
        return nil
    }
}

enum FantasyEntryLiveStatusResolver {
    nonisolated static func hasInPlaySelection(
        selectedElementIDs: Set<Int>,
        teamIDByElementID: [Int: Int],
        liveTeamIDs: Set<Int>
    ) -> Bool {
        selectedElementIDs.contains { elementID in
            guard let teamID = teamIDByElementID[elementID] else { return false }
            return liveTeamIDs.contains(teamID)
        }
    }
}

enum FantasyFixtureLiveStateResolver {
    private nonisolated static let assumedMatchDuration: TimeInterval = 3 * 60 * 60

    nonisolated static func isLive(_ fixture: FantasyFixture, at now: Date = Date()) -> Bool {
        guard fixture.finished != true,
              fixture.finishedProvisional != true else {
            return false
        }
        if fixture.started == true {
            return true
        }

        guard let kickoff = parseISO8601Date(fixture.kickoffTime),
              kickoff <= now else {
            return false
        }
        return now.timeIntervalSince(kickoff) < assumedMatchDuration
    }

    fileprivate nonisolated static func parseISO8601Date(_ value: String?) -> Date? {
        guard let value else { return nil }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

enum FantasySquadBuilder {
    nonisolated static func build(
        gameweek: FantasyGameweek,
        picksResponse: FantasyPicksResponse,
        liveResponse: FantasyEventLiveResponse,
        fixtures: [FantasyFixture],
        seasonFixtures: [FantasyFixture],
        bootstrap: FantasyBootstrapLookup,
        calculateWithoutEntry: Bool = false,
        now: Date = Date()
    ) -> FantasySquadDisplayData {
        let livePointsByElementID = Dictionary(
            uniqueKeysWithValues: liveResponse.elements.map { ($0.id, $0.stats.totalPoints) }
        )
        let liveStatsByElementID = Dictionary(
            uniqueKeysWithValues: liveResponse.elements.map { ($0.id, $0.stats) }
        )

        let elementByID = Dictionary(
            uniqueKeysWithValues: bootstrap.elements.map { ($0.id, $0) }
        )

        let teamNameByID = Dictionary(
            uniqueKeysWithValues: bootstrap.teams.map { ($0.id, $0.name) }
        )
        let teamShortNameByID = Dictionary(
            uniqueKeysWithValues: bootstrap.teams.map { ($0.id, $0.shortName) }
        )

        let squadTeamIDs = Set(
            picksResponse.picks.compactMap { pick in
                elementByID[pick.element]?.team
            }
        )

        func fixtureHasEnded(_ fixture: FantasyFixture) -> Bool {
            fixture.finished == true || fixture.finishedProvisional == true
        }

        func fixtureHasStarted(_ fixture: FantasyFixture) -> Bool {
            FantasyFixtureLiveStateResolver.isLive(fixture, at: now) || fixtureHasEnded(fixture)
        }

        func fixtureIsLive(_ fixture: FantasyFixture) -> Bool {
            FantasyFixtureLiveStateResolver.isLive(fixture, at: now)
        }

        let activeTeamIDs = Set(
            fixtures.flatMap { fixture -> [Int] in
                guard fixtureIsLive(fixture) else { return [] }
                return [fixture.teamH, fixture.teamA]
            }
        )
        let startedTeamIDs = Set(
            fixtures.flatMap { fixture -> [Int] in
                guard fixtureHasStarted(fixture) else { return [] }
                return [fixture.teamH, fixture.teamA]
            }
        )
        let upcomingTeamIDs = Set(
            fixtures.flatMap { fixture -> [Int] in
                guard !fixtureHasStarted(fixture) else { return [] }
                return [fixture.teamH, fixture.teamA]
            }
        )
        let teamsWithAnyFixture = Set(
            fixtures.flatMap { fixture -> [Int] in
                [fixture.teamH, fixture.teamA]
            }
        )
        let hasActiveFixtures = !activeTeamIDs.isDisjoint(with: squadTeamIDs)
        // `entry/{id}/event/{event}/picks/` can continue reporting the
        // pre-live `entry_history.points` value while a gameweek is under way.
        // Once any fixture has started, calculate every manager's score from
        // the shared `event/{event}/live/` payload instead, even when none of
        // that manager's players are involved in the first fixture.
        let hasStartedFixturesInGameweek = fixtures.contains(where: fixtureHasStarted)
            || liveResponse.elements.contains { element in
                element.stats.totalPoints != 0 || (element.stats.minutes ?? 0) > 0
            }
        let hasFixturesPlayedToday = {
            let calendar = Calendar.current
            let startOfToday = calendar.startOfDay(for: now)
            guard let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) else {
                return false
            }

            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let fallbackFormatter = ISO8601DateFormatter()
            fallbackFormatter.formatOptions = [.withInternetDateTime]

            for fixture in fixtures {
                guard fixtureHasStarted(fixture),
                      squadTeamIDs.contains(fixture.teamH) || squadTeamIDs.contains(fixture.teamA) else {
                    continue
                }
                guard let kickoffRaw = fixture.kickoffTime?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !kickoffRaw.isEmpty else {
                    continue
                }
                let kickoffDate = formatter.date(from: kickoffRaw) ?? fallbackFormatter.date(from: kickoffRaw)
                guard let kickoffDate else { continue }
                if kickoffDate >= startOfToday && kickoffDate < startOfTomorrow {
                    return true
                }
            }
            return false
        }()

        let futureCandidateEvents = bootstrap.events
            .map(\.id)
            .filter { $0 > (gameweek.id + 1) }
            .sorted()
            .prefix(4)
        let teamFixtureEvents: [Int: Set<Int>] = {
            var map: [Int: Set<Int>] = [:]
            for fixture in seasonFixtures {
                guard let event = fixture.event else { continue }
                map[fixture.teamH, default: []].insert(event)
                map[fixture.teamA, default: []].insert(event)
            }
            return map
        }()

        func teamDisplayCode(teamID: Int) -> String {
            let shortName = (teamShortNameByID[teamID] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !shortName.isEmpty {
                return shortName.uppercased()
            }

            let fallbackName = (teamNameByID[teamID] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if fallbackName.isEmpty {
                return "TBD"
            }

            let lettersOnly = fallbackName
                .uppercased()
                .filter { $0.isLetter }
            if lettersOnly.count >= 3 {
                return String(lettersOnly.prefix(3))
            }
            return lettersOnly.isEmpty ? "TBD" : lettersOnly
        }

        let mergedSeasonFixtures: [FantasyFixture] = {
            var fixturesByID = Dictionary(
                uniqueKeysWithValues: seasonFixtures.map { ($0.id, $0) }
            )
            for fixture in fixtures {
                fixturesByID[fixture.id] = fixture
            }
            return Array(fixturesByID.values)
        }()

        let nextFiveFixtureDifficultiesByTeamID: [Int: [Int?]] = {
            let upcomingFixtures = mergedSeasonFixtures
                .filter { fixture in
                    let hasStarted = fixtureHasStarted(fixture)
                    let isConfirmed = fixture.finished == true && fixture.finishedProvisional != true
                    return !hasStarted && !isConfirmed
                }
                .sorted { lhs, rhs in
                    let lhsEvent = lhs.event ?? Int.max
                    let rhsEvent = rhs.event ?? Int.max
                    if lhsEvent != rhsEvent { return lhsEvent < rhsEvent }
                    let lhsKickoff = lhs.kickoffTime ?? ""
                    let rhsKickoff = rhs.kickoffTime ?? ""
                    if lhsKickoff != rhsKickoff { return lhsKickoff < rhsKickoff }
                    return lhs.id < rhs.id
                }

            var difficulties: [Int: [Int?]] = [:]
            for fixture in upcomingFixtures {
                if (difficulties[fixture.teamH] ?? []).count < 5 {
                    difficulties[fixture.teamH, default: []].append(fixture.difficulty(forTeamID: fixture.teamH))
                }
                if (difficulties[fixture.teamA] ?? []).count < 5 {
                    difficulties[fixture.teamA, default: []].append(fixture.difficulty(forTeamID: fixture.teamA))
                }
            }
            return difficulties
        }()
        let hasStartedCurrentSeason = mergedSeasonFixtures.contains {
            $0.started == true || $0.finished == true || $0.finishedProvisional == true
        }

        let shouldPreferCurrentGameweekOpponents =
            squadTeamIDs.isDisjoint(with: activeTeamIDs.union(upcomingTeamIDs)) == false

        struct TeamOpponentSelection {
            let priority: Int
            let kickoffTime: String
            let fixtureID: Int
            let label: String
            let difficulty: Int?
        }

        func storeOpponentSelection(
            for teamID: Int,
            label: String,
            difficulty: Int?,
            priority: Int,
            kickoffTime: String,
            fixtureID: Int,
            in selections: inout [Int: TeamOpponentSelection]
        ) {
            let candidate = TeamOpponentSelection(
                priority: priority,
                kickoffTime: kickoffTime,
                fixtureID: fixtureID,
                label: label,
                difficulty: difficulty
            )

            guard let existing = selections[teamID] else {
                selections[teamID] = candidate
                return
            }

            if candidate.priority < existing.priority {
                selections[teamID] = candidate
                return
            }

            if candidate.priority == existing.priority {
                if existing.kickoffTime.isEmpty && !candidate.kickoffTime.isEmpty {
                    selections[teamID] = candidate
                    return
                }
                if !candidate.kickoffTime.isEmpty && candidate.kickoffTime < existing.kickoffTime {
                    selections[teamID] = candidate
                    return
                }
                if candidate.kickoffTime == existing.kickoffTime && candidate.fixtureID < existing.fixtureID {
                    selections[teamID] = candidate
                }
            }
        }

        var weekOpponents: [Int: [String]] = [:]
        var currentGameweekOpponentSelectionsByTeamID: [Int: TeamOpponentSelection] = [:]
        for fixture in fixtures {
            let hasStarted = fixtureHasStarted(fixture)
            let isConfirmed = fixture.finished == true && fixture.finishedProvisional != true
            let priority: Int = {
                if hasStarted, !isConfirmed { return 0 }
                if !hasStarted, !isConfirmed { return 1 }
                return 2
            }()
            let kickoffTime = fixture.kickoffTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            weekOpponents[fixture.teamH, default: []].append("\(teamDisplayCode(teamID: fixture.teamA)) (H)")
            weekOpponents[fixture.teamA, default: []].append("\(teamDisplayCode(teamID: fixture.teamH)) (A)")
            storeOpponentSelection(
                for: fixture.teamH,
                label: "\(teamDisplayCode(teamID: fixture.teamA)) (H)",
                difficulty: fixture.difficulty(forTeamID: fixture.teamH),
                priority: priority,
                kickoffTime: kickoffTime,
                fixtureID: fixture.id,
                in: &currentGameweekOpponentSelectionsByTeamID
            )
            storeOpponentSelection(
                for: fixture.teamA,
                label: "\(teamDisplayCode(teamID: fixture.teamH)) (A)",
                difficulty: fixture.difficulty(forTeamID: fixture.teamA),
                priority: priority,
                kickoffTime: kickoffTime,
                fixtureID: fixture.id,
                in: &currentGameweekOpponentSelectionsByTeamID
            )
        }
        var upcomingOpponentSelectionsByTeamID: [Int: TeamOpponentSelection] = [:]
        mergedSeasonFixtures
            .sorted { lhs, rhs in
                let lhsEvent = lhs.event ?? Int.max
                let rhsEvent = rhs.event ?? Int.max
                if lhsEvent != rhsEvent {
                    return lhsEvent < rhsEvent
                }

                let lhsKickoff = lhs.kickoffTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let rhsKickoff = rhs.kickoffTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if lhsKickoff != rhsKickoff {
                    if lhsKickoff.isEmpty { return false }
                    if rhsKickoff.isEmpty { return true }
                    return lhsKickoff < rhsKickoff
                }

                return lhs.id < rhs.id
            }
            .forEach { fixture in
                let hasStarted = fixtureHasStarted(fixture)
                let isConfirmed = fixture.finished == true && fixture.finishedProvisional != true
                guard !hasStarted, !isConfirmed else { return }

                let kickoffTime = fixture.kickoffTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                storeOpponentSelection(
                    for: fixture.teamH,
                    label: "\(teamDisplayCode(teamID: fixture.teamA)) (H)",
                    difficulty: fixture.difficulty(forTeamID: fixture.teamH),
                    priority: 0,
                    kickoffTime: kickoffTime,
                    fixtureID: fixture.id,
                    in: &upcomingOpponentSelectionsByTeamID
                )
                storeOpponentSelection(
                    for: fixture.teamA,
                    label: "\(teamDisplayCode(teamID: fixture.teamH)) (A)",
                    difficulty: fixture.difficulty(forTeamID: fixture.teamA),
                    priority: 0,
                    kickoffTime: kickoffTime,
                    fixtureID: fixture.id,
                    in: &upcomingOpponentSelectionsByTeamID
                )
            }

        let fallbackGameweekTitle = "Gameweek \(picksResponse.entryHistory.event)"
        let resolvedGameweekTitle = {
            let trimmed = gameweek.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if trimmed.isEmpty {
                return fallbackGameweekTitle
            }
            if trimmed.localizedCaseInsensitiveContains("gameweek") {
                return trimmed
            }
            return "Gameweek \(gameweek.id)"
        }()
        let resolvedDeadline = resolveDisplayedDeadline(
            currentGameweek: gameweek,
            events: bootstrap.events,
            now: now
        )

        let orderedGameweekFixtures = fixtures.sorted { ($0.kickoffTime ?? "") < ($1.kickoffTime ?? "") }
        let players = picksResponse.picksBeforeAutomaticSubstitutions.compactMap { pick -> FantasyDisplayPlayer? in
            let element = elementByID[pick.element]
            let officialExpectedPointsForGameweek = element?.expectedPoints(for: gameweek)
            let teamName = teamNameByID[element?.team ?? -1] ?? "Unknown Team"
            let displayName = {
                let fromWebName = element?.webName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !fromWebName.isEmpty { return fromWebName }

                let first = element?.firstName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let second = element?.secondName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let combined = [first, second].filter { !$0.isEmpty }.joined(separator: " ")
                if !combined.isEmpty { return combined }

                return "Player #\(pick.element)"
            }()

            let resolvedPositionTypeRaw = pick.elementType ?? element?.elementType ?? 0
            let positionType = FantasyPositionType(rawValue: resolvedPositionTypeRaw) ?? .midfielder

            let rawPoints = livePointsByElementID[pick.element] ?? 0
            let appliedPoints = rawPoints * pick.multiplier
            let displayPoints = pick.position <= 11 ? appliedPoints : rawPoints
            let liveStats = liveStatsByElementID[pick.element]
            let minutesPlayed = liveStats?.minutes ?? 0
            let goalsScored = liveStats?.goalsScored ?? 0
            let assists = liveStats?.assists ?? 0
            let yellowCards = liveStats?.yellowCards ?? 0
            let redCards = liveStats?.redCards ?? 0
            let isPlayingNow = {
                guard let teamID = element?.team else { return false }
                return activeTeamIDs.contains(teamID)
            }()
            let availabilityStatus = (element?.status ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let isUnavailable = {
                availabilityStatus == "i" || availabilityStatus == "d" || availabilityStatus == "s" || availabilityStatus == "u"
            }()
            let chanceOfPlaying = element?.chanceOfPlayingNextRound ?? element?.chanceOfPlayingThisRound
            let isDefinitelyUnavailable = {
                if availabilityStatus == "i" || availabilityStatus == "s" || availabilityStatus == "u" {
                    return true
                }
                if availabilityStatus == "d", chanceOfPlaying == 0 {
                    return true
                }
                return false
            }()
            let hasAnyFixtureThisGameweek = {
                guard let teamID = element?.team else { return false }
                return teamsWithAnyFixture.contains(teamID)
            }()
            let hasStartedFixtureThisGameweek = {
                guard let teamID = element?.team else { return false }
                return startedTeamIDs.contains(teamID)
            }()
            let hasUpcomingFixtureThisGameweek = {
                guard let teamID = element?.team else { return false }
                return upcomingTeamIDs.contains(teamID)
            }()
            let hasActiveFixtureThisGameweek = {
                guard let teamID = element?.team else { return false }
                return activeTeamIDs.contains(teamID)
            }()
            let futureAvailabilityIssueGameweek: Int? = {
                guard let teamID = element?.team else { return nil }
                let teamEvents = teamFixtureEvents[teamID] ?? []
                return futureCandidateEvents.first(where: { !teamEvents.contains($0) })
            }()
            let selectedFixture: TeamOpponentSelection? = {
                guard let teamID = element?.team else { return nil }
                if shouldPreferCurrentGameweekOpponents {
                    return currentGameweekOpponentSelectionsByTeamID[teamID]
                }
                return upcomingOpponentSelectionsByTeamID[teamID]
            }()

            return FantasyDisplayPlayer(
                elementID: pick.element,
                pickPosition: pick.position,
                positionType: positionType,
                displayName: displayName,
                fullName: {
                    let first = element?.firstName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let second = element?.secondName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let combined = [first, second].filter { !$0.isEmpty }.joined(separator: " ")
                    if !combined.isEmpty { return combined }
                    return displayName
                }(),
                teamName: teamName,
                profileImageURL: FantasyPlayerProfileImageURL.make(fromPlayerCode: element?.playerCode),
                nowCostMillions: Double(element?.nowCost ?? 0) / 10.0,
                hasStartedCurrentSeason: hasStartedCurrentSeason,
                ownershipPercent: element?.selectedByPercent.flatMap(Double.init),
                ownershipCount: element?.selectedByPercent
                    .flatMap(Double.init)
                    .flatMap { percentage in
                        bootstrap.totalPlayers.map { Int((percentage / 100.0 * Double($0)).rounded()) }
                    },
                form: element?.form,
                pointsPerMatch: element?.pointsPerGame,
                totalPoints: element?.totalPoints,
                averageMinutes: {
                    guard let minutes = element?.minutes, let starts = element?.starts, starts > 0 else {
                        return nil
                    }
                    return Double(minutes) / Double(starts)
                }(),
                rawPoints: rawPoints,
                appliedPoints: appliedPoints,
                displayPoints: displayPoints,
                multiplier: pick.multiplier,
                isCaptain: pick.isCaptain,
                isViceCaptain: pick.isViceCaptain,
                isPlayingNow: isPlayingNow,
                isUnavailable: isUnavailable,
                isDefinitelyUnavailable: isDefinitelyUnavailable,
                hasAnyFixtureThisGameweek: hasAnyFixtureThisGameweek,
                hasStartedFixtureThisGameweek: hasStartedFixtureThisGameweek,
                hasUpcomingFixtureThisGameweek: hasUpcomingFixtureThisGameweek,
                hasActiveFixtureThisGameweek: hasActiveFixtureThisGameweek,
                hasFutureAvailabilityIssue: futureAvailabilityIssueGameweek != nil,
                futureAvailabilityIssueGameweek: futureAvailabilityIssueGameweek,
                minutesPlayed: minutesPlayed,
                upcomingOpponentDisplay: gameweek.isNext == true
                    ? element.flatMap { weekOpponents[$0.team]?.joined(separator: " · ") }
                    : selectedFixture?.label,
                fixtureDifficulty: selectedFixture?.difficulty,
                nextFiveFixtureDifficulties: nextFiveFixtureDifficultiesByTeamID[element?.team ?? -1] ?? [],
                expectedPointsThisGameweek: officialExpectedPointsForGameweek,
                officialExpectedPointsNextGameweek: element?.expectedPointsNextGameweek.flatMap { Double($0) },
                goalsScored: goalsScored,
                assists: assists,
                yellowCards: yellowCards,
                redCards: redCards,
                sentOffInActiveFixture: fixtures.contains { fixture in
                    guard redCards > 0, fixtureIsLive(fixture),
                          fixture.teamH == element?.team || fixture.teamA == element?.team else { return false }
                    let teamFixtures = fixtures.filter { $0.teamH == element?.team || $0.teamA == element?.team }
                    return teamFixtures.count == 1 || (liveResponse.elements.first { $0.id == pick.element }?
                        .statValue("red_cards", forFixtureID: fixture.id) ?? 0) > 0
                },
                surname: element?.secondName,
                gameweekOpponentDisplay: orderedGameweekFixtures
                    .compactMap { fixture -> String? in
                        guard let teamID = element?.team else { return nil }
                        if fixture.teamH == teamID { return teamDisplayCode(teamID: fixture.teamA) }
                        if fixture.teamA == teamID { return teamDisplayCode(teamID: fixture.teamH) }
                        return nil
                    }.joined(separator: ", "),
                hasParticipationData: liveStats != nil
            )
        }
        .sorted { $0.pickPosition < $1.pickPosition }

        let starters = players.filter { $0.isStarter }
        let bench = players
            .filter { !$0.isStarter }
            .sorted { $0.pickPosition < $1.pickPosition }
        let activeChips = picksResponse.activeChips
        let hasBenchBoostActive = activeChips.contains(where: \.isBenchBoost)

        let isEstimatedScore = hasStartedFixturesInGameweek && gameweek.dataChecked != true
        let computedAppliedPointsTotal = starters.reduce(0) { $0 + $1.appliedPoints }
        var estimatedCurrentScore = picksResponse.entryHistory.points
        var scoreCalculationRulesApplied: [String] = []

        // Scout has no official entry history, including after FPL finalises a week.
        if isEstimatedScore || calculateWithoutEntry {
            var runningEstimatedTotal = computedAppliedPointsTotal

            let contributions = FantasyAutoSubResolver.resolve(
                starters: starters, bench: bench, benchBoost: hasBenchBoostActive,
                official: picksResponse.automaticSubs
            )
            for contribution in contributions {
                runningEstimatedTotal -= contribution.outgoing?.appliedPoints ?? 0
                runningEstimatedTotal += contribution.points
                scoreCalculationRulesApplied.append(contribution.explanation)
            }

            if let captain = starters.first(where: { $0.isCaptain && $0.shouldAutoSubAsNonParticipant }),
               let viceCaptain = players.first(where: { $0.isViceCaptain && $0.isEligibleAutoSubReplacement }) {
                let captainMultiplier = max(captain.multiplier, 2)
                let viceCaptainBonus = viceCaptain.rawPoints * (captainMultiplier - 1)
                let multiplierDescription = captainMultiplier == 3 ? "tripled" : "doubled"
                runningEstimatedTotal += viceCaptainBonus
                scoreCalculationRulesApplied.append(
                    "Vice-captain boost applied: \(captain.displayName) did not play, so \(viceCaptain.displayName) was \(multiplierDescription) (+\(viceCaptainBonus) pts)."
                )
            }

            if isEstimatedScore,
               let transferCost = picksResponse.entryHistory.eventTransfersCost,
               transferCost > 0 {
                runningEstimatedTotal -= transferCost
                scoreCalculationRulesApplied.append("\(transferCost) points deducted for transfers.")
            }

            estimatedCurrentScore = runningEstimatedTotal
        }

        var goalkeepers: [FantasyDisplayPlayer] = []
        var defenders: [FantasyDisplayPlayer] = []
        var midfielders: [FantasyDisplayPlayer] = []
        var forwards: [FantasyDisplayPlayer] = []

        for starter in starters {
            switch starter.positionType {
            case .goalkeeper:
                goalkeepers.append(starter)
            case .defender:
                defenders.append(starter)
            case .midfielder:
                midfielders.append(starter)
            case .forward:
                forwards.append(starter)
            }
        }

        goalkeepers.sort { $0.pickPosition < $1.pickPosition }
        defenders.sort { $0.pickPosition < $1.pickPosition }
        midfielders.sort { $0.pickPosition < $1.pickPosition }
        forwards.sort { $0.pickPosition < $1.pickPosition }

        return FantasySquadDisplayData(
            gameweekID: gameweek.id,
            gameweekTitle: resolvedGameweekTitle,
            deadlineGameweekID: resolvedDeadline?.id,
            deadlineTime: resolvedDeadline?.deadlineTime,
            totalPoints: calculateWithoutEntry ? estimatedCurrentScore : picksResponse.entryHistory.points,
            seasonTotalPoints: fantasySeasonTotalPoints(
                reportedSeasonPoints: picksResponse.entryHistory.totalPoints,
                reportedCurrentGameweekPoints: picksResponse.entryHistory.points,
                resolvedCurrentGameweekPoints: estimatedCurrentScore
            ),
            gameweekAverageScore: gameweek.averageEntryScore,
            hasActiveFixtures: hasActiveFixtures,
            hasStartedFixturesInGameweek: hasStartedFixturesInGameweek,
            hasFixturesPlayedToday: hasFixturesPlayedToday,
            isEstimatedScore: isEstimatedScore,
            estimatedCurrentScore: estimatedCurrentScore,
            scoreCalculationRulesApplied: scoreCalculationRulesApplied,
            rank: picksResponse.entryHistory.rank,
            overallRank: picksResponse.entryHistory.overallRank,
            transfersCost: picksResponse.entryHistory.eventTransfersCost,
            pointsOnBench: picksResponse.entryHistory.pointsOnBench,
            activeChips: activeChips,
            goalkeepers: goalkeepers,
            defenders: defenders,
            midfielders: midfielders,
            forwards: forwards,
            bench: bench,
            reportedTeamValueMillions: picksResponse.entryHistory.teamValue.map { Double($0) / 10 },
            officialAutomaticSubs: picksResponse.automaticSubs
        )
    }

    private nonisolated static func resolveDisplayedDeadline(
        currentGameweek: FantasyGameweek,
        events: [FantasyGameweek],
        now: Date
    ) -> FantasyGameweek? {
        if let currentDeadline = parseDeadline(currentGameweek.deadlineTime),
           currentDeadline > now {
            return currentGameweek
        }

        let sortedEvents = events.sorted { lhs, rhs in
            if lhs.id != rhs.id {
                return lhs.id < rhs.id
            }
            return (lhs.deadlineTime ?? "") < (rhs.deadlineTime ?? "")
        }

        for event in sortedEvents {
            guard let deadline = parseDeadline(event.deadlineTime), deadline > now else {
                continue
            }
            return event
        }

        return currentGameweek
    }

    private nonisolated static func parseDeadline(_ rawValue: String?) -> Date? {
        let trimmed = (rawValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let date = makeDeadlineFormatterWithFractionalSeconds().date(from: trimmed) {
            return date
        }
        return makeDeadlineFormatter().date(from: trimmed)
    }

    private nonisolated static func makeDeadlineFormatterWithFractionalSeconds() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    private nonisolated static func makeDeadlineFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }
}
