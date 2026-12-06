import Foundation

// Match payloads are immutable values decoded and cached away from the main actor.
nonisolated struct MatchGoalScorer: Codable, Hashable, Sendable {
    let player: String
    let idPlayer: String?
    let goalTimes: [String]
    let ownGoalTimes: [String]
    let disallowedGoalTimes: [String]

    init(
        player: String,
        idPlayer: String? = nil,
        goalTimes: [String],
        ownGoalTimes: [String] = [],
        disallowedGoalTimes: [String] = []
    ) {
        self.player = player
        self.idPlayer = idPlayer
        self.goalTimes = goalTimes
        self.ownGoalTimes = ownGoalTimes
        self.disallowedGoalTimes = disallowedGoalTimes
    }

    enum CodingKeys: String, CodingKey {
        case player
        case idPlayer = "id_player"
        case goalTimes = "goal_times"
        case ownGoalTimes = "own_goal_times"
        case disallowedGoalTimes = "disallowed_goal_times"
    }

    private enum AlternateCodingKeys: String, CodingKey {
        case playerName = "player_name"
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedPlayer = try container.decodeIfPresent(String.self, forKey: .player) {
            player = decodedPlayer
        } else {
            let alternate = try decoder.container(keyedBy: AlternateCodingKeys.self)
            player = try alternate.decodeIfPresent(String.self, forKey: .playerName) ?? ""
        }
        idPlayer = try container.decodeIfPresent(String.self, forKey: .idPlayer)
        goalTimes = try container.decodeIfPresent([String].self, forKey: .goalTimes) ?? []
        ownGoalTimes = try container.decodeIfPresent([String].self, forKey: .ownGoalTimes) ?? []
        disallowedGoalTimes = try container.decodeIfPresent([String].self, forKey: .disallowedGoalTimes) ?? []
    }

    nonisolated static func == (lhs: MatchGoalScorer, rhs: MatchGoalScorer) -> Bool {
        lhs.player == rhs.player &&
        lhs.idPlayer == rhs.idPlayer &&
        lhs.goalTimes == rhs.goalTimes &&
        lhs.ownGoalTimes == rhs.ownGoalTimes &&
        lhs.disallowedGoalTimes == rhs.disallowedGoalTimes
    }
}

nonisolated struct MatchAssistProvider: Codable, Hashable, Sendable {
    let player: String
    let assistTimes: [String]

    init(player: String, assistTimes: [String]) {
        self.player = player
        self.assistTimes = assistTimes
    }

    enum CodingKeys: String, CodingKey {
        case player
        case assistTimes = "assist_times"
    }

    private enum AlternateCodingKeys: String, CodingKey {
        case playerName = "player_name"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedPlayer = try container.decodeIfPresent(String.self, forKey: .player) {
            player = decodedPlayer
        } else {
            let alternate = try decoder.container(keyedBy: AlternateCodingKeys.self)
            player = try alternate.decodeIfPresent(String.self, forKey: .playerName) ?? ""
        }
        assistTimes = try container.decodeIfPresent([String].self, forKey: .assistTimes) ?? []
    }

    nonisolated static func == (lhs: MatchAssistProvider, rhs: MatchAssistProvider) -> Bool {
        lhs.player == rhs.player &&
        lhs.assistTimes == rhs.assistTimes
    }
}

struct MatchGoalCredits: Sendable {
    let scorers: [MatchGoalScorer]
    let ownGoalScorers: [MatchGoalScorer]
    let assists: [MatchAssistProvider]
}

enum MatchEventSortOrder: Equatable, Sendable {
    case newestFirst
    case oldestFirst

    static let defaultOrder: MatchEventSortOrder = .newestFirst

    mutating func toggle() {
        self = self == .newestFirst ? .oldestFirst : .newestFirst
    }

    func sorts(_ leftMinute: Int, before rightMinute: Int) -> Bool {
        switch self {
        case .newestFirst:
            leftMinute > rightMinute
        case .oldestFirst:
            leftMinute < rightMinute
        }
    }
}

nonisolated struct MatchRedCardEvent: Codable, Hashable, Sendable {
    let player: String
    let idPlayer: String?
    let redCardTimes: [String]

    init(player: String, idPlayer: String? = nil, redCardTimes: [String]) {
        self.player = player
        self.idPlayer = idPlayer
        self.redCardTimes = redCardTimes
    }

    enum CodingKeys: String, CodingKey {
        case player
        case idPlayer = "id_player"
        case redCardTimes = "red_card_times"
    }

    private enum AlternateCodingKeys: String, CodingKey {
        case playerName = "player_name"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedPlayer = try container.decodeIfPresent(String.self, forKey: .player) {
            player = decodedPlayer
        } else {
            let alternate = try decoder.container(keyedBy: AlternateCodingKeys.self)
            player = try alternate.decodeIfPresent(String.self, forKey: .playerName) ?? ""
        }
        idPlayer = try container.decodeIfPresent(String.self, forKey: .idPlayer)
        redCardTimes = try container.decodeIfPresent([String].self, forKey: .redCardTimes) ?? []
    }

    nonisolated static func == (lhs: MatchRedCardEvent, rhs: MatchRedCardEvent) -> Bool {
        lhs.player == rhs.player &&
        lhs.idPlayer == rhs.idPlayer &&
        lhs.redCardTimes == rhs.redCardTimes
    }
}

nonisolated struct MatchYellowCardEvent: Codable, Hashable, Sendable {
    let player: String
    let idPlayer: String?
    let yellowCardTimes: [String]

    init(player: String, idPlayer: String? = nil, yellowCardTimes: [String]) {
        self.player = player
        self.idPlayer = idPlayer
        self.yellowCardTimes = yellowCardTimes
    }

    enum CodingKeys: String, CodingKey {
        case player
        case idPlayer = "id_player"
        case yellowCardTimes = "yellow_card_times"
    }

    private enum AlternateCodingKeys: String, CodingKey {
        case playerName = "player_name"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedPlayer = try container.decodeIfPresent(String.self, forKey: .player) {
            player = decodedPlayer
        } else {
            let alternate = try decoder.container(keyedBy: AlternateCodingKeys.self)
            player = try alternate.decodeIfPresent(String.self, forKey: .playerName) ?? ""
        }
        idPlayer = try container.decodeIfPresent(String.self, forKey: .idPlayer)
        yellowCardTimes = try container.decodeIfPresent([String].self, forKey: .yellowCardTimes) ?? []
    }

    nonisolated static func == (lhs: MatchYellowCardEvent, rhs: MatchYellowCardEvent) -> Bool {
        lhs.player == rhs.player &&
        lhs.idPlayer == rhs.idPlayer &&
        lhs.yellowCardTimes == rhs.yellowCardTimes
    }
}

nonisolated struct MatchVarEvent: Codable, Hashable, Sendable {
    let player: String?
    let minute: String?
    let detail: String
    let cutoutURL: String?
    let idPlayer: String?

    enum CodingKeys: String, CodingKey {
        case player
        case minute
        case detail
        case cutoutURL = "cutout_url"
        case idPlayer = "id_player"
    }
}

nonisolated struct MatchPerformanceResponse: Decodable, Sendable {
    struct Player: Decodable, Sendable {
        let player_id: String
        let stats: MatchPlayerStats
    }
    let players: [Player]
}

nonisolated struct PlayerLiveMatch: Decodable, Sendable {
    let match: Match?
    let stats: MatchPlayerStats?
    let fpl_fixture_id: Int?
    let fpl_points: Int?
    let details_available: Bool?
    var substituted_off_at: String? = nil

    var livePoints: Int? { match?.isFinished == false ? fpl_points : nil }
}

nonisolated struct PlayerMatchHistoryResponse: Decodable, Sendable {
    let matches: [PlayerMatchHistory]
}

nonisolated struct PlayerMatchHistory: Decodable, Identifiable, Sendable {
    let event_id: String
    let date: String
    let home_team: String
    let away_team: String
    let home_score: Int?
    let away_score: Int?
    let is_home: Bool?
    let result_note: String?
    let match: Match?
    let stats: MatchPlayerStats
    var id: String { event_id }
    var result: String? {
        guard let home_score, let away_score, let is_home else { return nil }
        if home_score == away_score { return "D" }
        return (home_score > away_score) == is_home ? "W" : "L"
    }
    var score: String {
        guard let home_score, let away_score else { return "–" }
        return "\(home_score)–\(away_score)"
    }
}

nonisolated struct MatchPlayerStats: Codable, Hashable, Sendable {
    let rating: Double?
    let minutesPlayed: Int?
    let goals: Int?
    let assists: Int?
    let totalShots: Int?
    let shotsOnTarget: Int?
    let accuratePasses: Int?
    let totalPasses: Int?
    let tackles: Int?
    let saves: Int?
    let expectedGoals: Double?

    var displayRating: Double? {
        guard let rating, rating.isFinite, (1...10).contains(rating) else { return nil }
        return rating
    }

    enum CodingKeys: String, CodingKey {
        case rating, goals, saves
        case minutesPlayed = "minutes_played"
        case assists = "goal_assist"
        case totalShots = "total_shots"
        case shotsOnTarget = "shots_on_target"
        case accuratePasses = "accurate_pass"
        case totalPasses = "total_pass"
        case tackles = "total_tackle"
        case expectedGoals = "expected_goals"
    }
}

nonisolated struct MatchLineupPlayer: Codable, Hashable, Identifiable, Sendable {
    let number: Int?
    let name: String
    let idPlayer: String?
    let positionCategory: String?
    let position: String?
    let positionShort: String?
    let cutoutURL: String?
    let formationRowIndex: Int?
    let formationSlotIndex: Int?
    let formationRowSize: Int?
    let matchStats: MatchPlayerStats?

    var id: String {
        if let idPlayer, !idPlayer.isEmpty {
            return idPlayer
        }

        let numberKey = number.map { String($0) } ?? "unknown"
        return "\(numberKey)|\(normalizedNameKey)"
    }

    var normalizedNameKey: String {
        Self.normalizeName(name)
    }

    init(
        number: Int?,
        name: String,
        idPlayer: String? = nil,
        positionCategory: String?,
        position: String? = nil,
        positionShort: String? = nil,
        cutoutURL: String? = nil,
        formationRowIndex: Int?,
        formationSlotIndex: Int?,
        formationRowSize: Int?,
        matchStats: MatchPlayerStats? = nil
    ) {
        self.number = number
        self.name = name
        self.idPlayer = idPlayer
        self.positionCategory = positionCategory
        self.position = position
        self.positionShort = positionShort
        self.cutoutURL = cutoutURL
        self.formationRowIndex = formationRowIndex
        self.formationSlotIndex = formationSlotIndex
        self.formationRowSize = formationRowSize
        self.matchStats = matchStats
    }

    enum CodingKeys: String, CodingKey {
        case matchStats = "match_stats"
        case number
        case name
        case idPlayer = "id_player"
        case positionCategory = "position_category"
        case position
        case positionShort = "position_short"
        case cutoutURL = "cutout_url"
        case formationRowIndex = "formation_row_index"
        case formationSlotIndex = "formation_slot_index"
        case formationRowSize = "formation_row_size"
    }

    func withMatchStats(_ stats: MatchPlayerStats?) -> MatchLineupPlayer {
        MatchLineupPlayer(number: number, name: name, idPlayer: idPlayer,
            positionCategory: positionCategory, position: position, positionShort: positionShort,
            cutoutURL: cutoutURL, formationRowIndex: formationRowIndex,
            formationSlotIndex: formationSlotIndex, formationRowSize: formationRowSize,
            matchStats: stats ?? matchStats)
    }

    private static func normalizeName(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "(c)", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "-", with: " ")
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .joined(separator: " ")
    }

    nonisolated static func == (lhs: MatchLineupPlayer, rhs: MatchLineupPlayer) -> Bool {
        lhs.number == rhs.number &&
        lhs.name == rhs.name &&
        lhs.idPlayer == rhs.idPlayer &&
        lhs.positionCategory == rhs.positionCategory &&
        lhs.position == rhs.position &&
        lhs.positionShort == rhs.positionShort &&
        lhs.cutoutURL == rhs.cutoutURL &&
        lhs.formationRowIndex == rhs.formationRowIndex &&
        lhs.formationSlotIndex == rhs.formationSlotIndex &&
        lhs.formationRowSize == rhs.formationRowSize &&
        lhs.matchStats == rhs.matchStats
    }
}

nonisolated struct MatchLineupSubstitution: Codable, Hashable, Identifiable, Sendable {
    let minute: String
    let playerOff: MatchLineupPlayer
    let playerOn: MatchLineupPlayer

    var id: String {
        "\(playerOff.id)|\(playerOn.id)|\(minute)"
    }

    enum CodingKeys: String, CodingKey {
        case minute
        case playerOff = "player_off"
        case playerOn = "player_on"
    }

    nonisolated static func == (lhs: MatchLineupSubstitution, rhs: MatchLineupSubstitution) -> Bool {
        lhs.minute == rhs.minute &&
        lhs.playerOff == rhs.playerOff &&
        lhs.playerOn == rhs.playerOn
    }
}

struct PlayerDetails: Codable, Hashable, Sendable {
    let id: String
    let name: String
    let shortName: String?
    let team: String?
    let born: String?
    let description: String?
    let side: String?
    let position: String?
    let birthLocation: String?
    let cutoutURL: String?
    let thumbURL: String?
    let renderURL: String?
    let positionCode: String?
    let specificPosition: String?
    let jerseyNumber: Int?
    let dateOfBirth: String?
    let heightCM: Double?
    let weightKG: Double?
    let preferredFoot: String?
    let nationality: String?
    let currentTeamID: String?
    let nationalTeamID: String?
    let currentTeam: PlayerTeamReference?
    let nationalTeam: PlayerTeamReference?
    let marketValueEUR: Double?
    let marketValueGBP: Double?
    let contractUntil: String?
    let availability: String?
    let injuryType: String?
    let injuryExpectedReturn: String?
    let attributes: PlayerAttributes?
    let strengths: [String]?
    let weaknesses: [String]?
    let rating: Double?
    let potential: String?
    let injuryRisk: String?
    let annualWageEUR: Double?
    let fplElementID: Int?
    let fplFirstName: String?
    let fplLastName: String?
    let fplTotalPoints: Int?
    let fplSelectedByCount: Int?
    let fplSelectedByPercent: Double?
    let fplProfileURL: String?

    init(
        id: String,
        name: String,
        shortName: String? = nil,
        team: String? = nil,
        born: String? = nil,
        description: String? = nil,
        side: String? = nil,
        position: String? = nil,
        birthLocation: String? = nil,
        cutoutURL: String? = nil,
        thumbURL: String? = nil,
        renderURL: String? = nil,
        positionCode: String? = nil,
        specificPosition: String? = nil,
        jerseyNumber: Int? = nil,
        dateOfBirth: String? = nil,
        heightCM: Double? = nil,
        weightKG: Double? = nil,
        preferredFoot: String? = nil,
        nationality: String? = nil,
        currentTeamID: String? = nil,
        nationalTeamID: String? = nil,
        currentTeam: PlayerTeamReference? = nil,
        nationalTeam: PlayerTeamReference? = nil,
        marketValueEUR: Double? = nil,
        marketValueGBP: Double? = nil,
        contractUntil: String? = nil,
        availability: String? = nil,
        injuryType: String? = nil,
        injuryExpectedReturn: String? = nil,
        attributes: PlayerAttributes? = nil,
        strengths: [String]? = nil,
        weaknesses: [String]? = nil,
        rating: Double? = nil,
        potential: String? = nil,
        injuryRisk: String? = nil,
        annualWageEUR: Double? = nil,
        fplElementID: Int? = nil,
        fplFirstName: String? = nil,
        fplLastName: String? = nil,
        fplTotalPoints: Int? = nil,
        fplSelectedByCount: Int? = nil,
        fplSelectedByPercent: Double? = nil,
        fplProfileURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.team = team
        self.born = born
        self.description = description
        self.side = side
        self.position = position
        self.birthLocation = birthLocation
        self.cutoutURL = cutoutURL
        self.thumbURL = thumbURL
        self.renderURL = renderURL
        self.positionCode = positionCode
        self.specificPosition = specificPosition
        self.jerseyNumber = jerseyNumber
        self.dateOfBirth = dateOfBirth
        self.heightCM = heightCM
        self.weightKG = weightKG
        self.preferredFoot = preferredFoot
        self.nationality = nationality
        self.currentTeamID = currentTeamID
        self.nationalTeamID = nationalTeamID
        self.currentTeam = currentTeam
        self.nationalTeam = nationalTeam
        self.marketValueEUR = marketValueEUR
        self.marketValueGBP = marketValueGBP
        self.contractUntil = contractUntil
        self.availability = availability
        self.injuryType = injuryType
        self.injuryExpectedReturn = injuryExpectedReturn
        self.attributes = attributes
        self.strengths = strengths
        self.weaknesses = weaknesses
        self.rating = rating
        self.potential = potential
        self.injuryRisk = injuryRisk
        self.annualWageEUR = annualWageEUR
        self.fplElementID = fplElementID
        self.fplFirstName = fplFirstName
        self.fplLastName = fplLastName
        self.fplTotalPoints = fplTotalPoints
        self.fplSelectedByCount = fplSelectedByCount
        self.fplSelectedByPercent = fplSelectedByPercent
        self.fplProfileURL = fplProfileURL
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case team
        case born
        case description
        case side
        case position
        case birthLocation = "birth_location"
        case cutoutURL = "cutout_url"
        case thumbURL = "thumb_url"
        case renderURL = "render_url"
        case positionCode = "position_code"
        case specificPosition = "specific_position"
        case jerseyNumber = "jersey_number"
        case dateOfBirth = "date_of_birth"
        case heightCM = "height_cm"
        case weightKG = "weight_kg"
        case preferredFoot = "preferred_foot"
        case nationality
        case currentTeamID = "current_team_id"
        case nationalTeamID = "national_team_id"
        case currentTeam = "current_team"
        case nationalTeam = "national_team"
        case marketValueEUR = "market_value_eur"
        case marketValueGBP = "market_value_gbp"
        case contractUntil = "contract_until"
        case availability
        case injuryType = "injury_type"
        case injuryExpectedReturn = "injury_expected_return"
        case attributes
        case strengths
        case weaknesses
        case rating
        case potential
        case injuryRisk = "injury_risk"
        case annualWageEUR = "wage_eur_annual"
        case fplElementID = "fpl_element_id"
        case fplFirstName = "fpl_first_name"
        case fplLastName = "fpl_last_name"
        case fplTotalPoints = "fpl_total_points"
        case fplSelectedByCount = "fpl_selected_by_count"
        case fplSelectedByPercent = "fpl_selected_by_percent"
        case fplProfileURL = "fpl_profile_url"
    }
}

struct PlayerAttributes: Codable, Hashable, Sendable {
    let attacking: Int?
    let technical: Int?
    let tactical: Int?
    let defending: Int?
    let creativity: Int?
    let position: String?
}

struct PlayerTeamReference: Codable, Hashable, Sendable {
    let id: String?
    let name: String?
    let shortName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
    }
}

struct TeamSquadResponse: Codable, Hashable, Sendable {
    let teamID: String
    let count: Int
    let players: [PlayerDetails]
    let exchangeRate: ExchangeRate?

    struct ExchangeRate: Codable, Hashable, Sendable {
        let base: String
        let quote: String
        let rate: Double
        let date: String?
        let stale: Bool
        let source: String?
    }

    enum CodingKeys: String, CodingKey {
        case teamID = "team_id"
        case count
        case players
        case exchangeRate = "exchange_rate"
    }
}

nonisolated struct MatchSocialItem: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let type: String?
    let url: String
    let title: String
    let text: String?
    let thumbnail: String?
    let publishedAt: String?
    let account: Account?

    nonisolated struct Account: Codable, Hashable, Sendable {
        let handle: String?
        let name: String?
    }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case url
        case title
        case text
        case thumbnail
        case publishedAt = "published_at"
        case account
    }
}

nonisolated struct MatchTeamLineup: Codable, Hashable, Sendable {
    let team: String?
    let manager: String?
    let formation: String?
    let startingLineup: [MatchLineupPlayer]
    let substitutes: [MatchLineupPlayer]
    let substitutions: [MatchLineupSubstitution]

    enum CodingKeys: String, CodingKey {
        case team
        case manager
        case formation
        case startingLineup = "starting_lineup"
        case substitutes
        case substitutions
    }

    nonisolated static func == (lhs: MatchTeamLineup, rhs: MatchTeamLineup) -> Bool {
        lhs.team == rhs.team &&
        lhs.manager == rhs.manager &&
        lhs.formation == rhs.formation &&
        lhs.startingLineup == rhs.startingLineup &&
        lhs.substitutes == rhs.substitutes &&
        lhs.substitutions == rhs.substitutions
    }
}

nonisolated struct MatchTeamLineups: Codable, Hashable, Sendable {
    let home: MatchTeamLineup?
    let away: MatchTeamLineup?

    nonisolated static func == (lhs: MatchTeamLineups, rhs: MatchTeamLineups) -> Bool {
        lhs.home == rhs.home &&
        lhs.away == rhs.away
    }
}

nonisolated struct MatchVenueDetails: Codable, Hashable, Sendable {
    let id: String
    let name: String
    let city: String?
    let country: String?
    let capacity: Int?
    let builtYear: Int?
    let latitude: Double?
    let longitude: Double?
    let imageURL: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case city
        case country
        case capacity
        case builtYear = "built_year"
        case latitude
        case longitude
        case imageURL = "image_url"
    }
}

nonisolated struct KickoffSource: Codable, Hashable, Sendable {
    let source: String
    let url: String
    let published_at: String
    let observed: Bool?

    var sourceURL: URL? {
        guard let link = URL(string: url), link.scheme == "https", link.host != nil else { return nil }
        return link
    }

    var published: Date? { Self.date(published_at) }

    static func date(_ value: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value)) ??
            (try? Date.ISO8601FormatStyle().parse(value))
    }
}

nonisolated struct KickoffUpdate: Codable, Hashable, Sendable {
    let reason: String?
    let source: String
    let url: String
    let publishedAt: String
    let revisedKickoffAt: String?

    let observed: Bool?
    let timeSource: KickoffSource?

    enum CodingKeys: String, CodingKey {
        case reason, source, url, observed
        case publishedAt = "published_at"
        case revisedKickoffAt = "revised_kickoff_at"
        case timeSource = "time_source"
    }

    var attribution: KickoffSource {
        KickoffSource(source: source, url: url, published_at: publishedAt, observed: observed)
    }

    var revised: Date? { revisedKickoffAt.flatMap(KickoffSource.date) }
}

nonisolated struct MatchDetailsPayload: Codable, Hashable, Sendable {
    let nextGoal: NextGoal?
    let momentum: MatchMomentum?
    let matchStats: MatchStats?
    let matchContext: MatchContext?
    let id: String
    let detailsURL: String?
    let date: String?
    let time: String?
    let league: String?
    let homeTeam: String?
    let awayTeam: String?
    let homeTeamId: String?
    let awayTeamId: String?
    let venueID: String?
    let venueDetails: MatchVenueDetails?
    let kickoffAt: String?
    let kickoffUpdate: KickoffUpdate?
    let lightContext: String?
    let homeShortName: String?
    let awayShortName: String?
    let homeScore: Int?
    let awayScore: Int?
    let aggregateHomeScore: Int?
    let aggregateAwayScore: Int?
    let firstLegHomeScore: Int?
    let firstLegAwayScore: Int?
    let scoreStatus: String?
    let homeGoalScorers: [MatchGoalScorer]
    let awayGoalScorers: [MatchGoalScorer]
    let homeAssists: [MatchAssistProvider]
    let awayAssists: [MatchAssistProvider]
    let homeYellowCards: [MatchYellowCardEvent]
    let awayYellowCards: [MatchYellowCardEvent]
    let homeRedCards: [MatchRedCardEvent]
    let awayRedCards: [MatchRedCardEvent]
    let homeVarEvents: [MatchVarEvent]
    let awayVarEvents: [MatchVarEvent]
    let teamLineups: MatchTeamLineups?
    let penaltyResult: String?
    let inProgress: Bool?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case nextGoal = "next_goal"
        case momentum
        case matchStats = "match_stats"
        case matchContext = "match_context"
        case detailsURL = "details_url"
        case date
        case time
        case league
        case homeTeam = "home_team"
        case awayTeam = "away_team"
        case homeTeamId = "home_team_id"
        case awayTeamId = "away_team_id"
        case venueID = "venue_id"
        case venueDetails = "venue_details"
        case kickoffAt = "kickoff_at"
        case kickoffUpdate = "kickoff_update"
        case lightContext = "light_context"
        case homeShortName = "home_short_name"
        case awayShortName = "away_short_name"
        case homeScore = "home_score"
        case awayScore = "away_score"
        case aggregateHomeScore = "aggregate_home_score"
        case aggregateAwayScore = "aggregate_away_score"
        case firstLegHomeScore = "first_leg_home_score"
        case firstLegAwayScore = "first_leg_away_score"
        case scoreStatus = "score_status"
        case homeGoalScorers = "home_goal_scorers"
        case awayGoalScorers = "away_goal_scorers"
        case homeAssists = "home_assists"
        case awayAssists = "away_assists"
        case homeYellowCards = "home_yellow_cards"
        case awayYellowCards = "away_yellow_cards"
        case homeRedCards = "home_red_cards"
        case awayRedCards = "away_red_cards"
        case homeVarEvents = "home_var_events"
        case awayVarEvents = "away_var_events"
        case teamLineups = "team_lineups"
        case penaltyResult = "penalty_result"
        case inProgress = "in_progress"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        nextGoal = try? container.decodeIfPresent(NextGoal.self, forKey: .nextGoal)
        momentum = try? container.decodeIfPresent(MatchMomentum.self, forKey: .momentum)
        matchStats = try? container.decodeIfPresent(MatchStats.self, forKey: .matchStats)
        matchContext = try? container.decodeIfPresent(MatchContext.self, forKey: .matchContext)
        id = try container.decode(String.self, forKey: .id)
        detailsURL = try container.decodeIfPresent(String.self, forKey: .detailsURL)
        date = try container.decodeIfPresent(String.self, forKey: .date)
        time = try container.decodeIfPresent(String.self, forKey: .time)
        league = try container.decodeIfPresent(String.self, forKey: .league)
        homeTeam = try container.decodeIfPresent(String.self, forKey: .homeTeam)
        awayTeam = try container.decodeIfPresent(String.self, forKey: .awayTeam)
        homeTeamId = try container.decodeIfPresent(String.self, forKey: .homeTeamId)
        awayTeamId = try container.decodeIfPresent(String.self, forKey: .awayTeamId)
        venueID = try container.decodeIfPresent(String.self, forKey: .venueID)
        venueDetails = try container.decodeIfPresent(MatchVenueDetails.self, forKey: .venueDetails)
        kickoffAt = try container.decodeIfPresent(String.self, forKey: .kickoffAt)
        kickoffUpdate = try? container.decodeIfPresent(KickoffUpdate.self, forKey: .kickoffUpdate)
        lightContext = try container.decodeIfPresent(String.self, forKey: .lightContext)
        homeShortName = try container.decodeIfPresent(String.self, forKey: .homeShortName)
        awayShortName = try container.decodeIfPresent(String.self, forKey: .awayShortName)
        homeScore = try container.decodeIfPresent(Int.self, forKey: .homeScore)
        awayScore = try container.decodeIfPresent(Int.self, forKey: .awayScore)
        aggregateHomeScore = try container.decodeIfPresent(Int.self, forKey: .aggregateHomeScore)
        aggregateAwayScore = try container.decodeIfPresent(Int.self, forKey: .aggregateAwayScore)
        firstLegHomeScore = try container.decodeIfPresent(Int.self, forKey: .firstLegHomeScore)
        firstLegAwayScore = try container.decodeIfPresent(Int.self, forKey: .firstLegAwayScore)
        scoreStatus = try container.decodeIfPresent(String.self, forKey: .scoreStatus)
        homeGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .homeGoalScorers) ?? []
        awayGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .awayGoalScorers) ?? []
        homeAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .homeAssists) ?? []
        awayAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .awayAssists) ?? []
        homeYellowCards = try container.decodeIfPresent([MatchYellowCardEvent].self, forKey: .homeYellowCards) ?? []
        awayYellowCards = try container.decodeIfPresent([MatchYellowCardEvent].self, forKey: .awayYellowCards) ?? []
        homeRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .homeRedCards) ?? []
        awayRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .awayRedCards) ?? []
        homeVarEvents = try container.decodeIfPresent([MatchVarEvent].self, forKey: .homeVarEvents) ?? []
        awayVarEvents = try container.decodeIfPresent([MatchVarEvent].self, forKey: .awayVarEvents) ?? []
        teamLineups = try container.decodeIfPresent(MatchTeamLineups.self, forKey: .teamLineups)
        penaltyResult = try container.decodeIfPresent(String.self, forKey: .penaltyResult)
        inProgress = try container.decodeIfPresent(Bool.self, forKey: .inProgress)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

nonisolated struct TvChannel: Codable, Equatable, Hashable, Sendable {
    let name: String
    let country: String?
    let countryCode: String?
    let logo: String?

    // Tolerant decode: accepts either a String or a {name,country,...} object.
    init(from decoder: Decoder) throws {
        // Try object form first
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            name = (try? container.decode(String.self, forKey: .name)) ?? ""
            country = (try? container.decodeIfPresent(String.self, forKey: .country)) ?? nil
            countryCode = (try? container.decodeIfPresent(String.self, forKey: .countryCode)) ?? nil
            logo = (try? container.decodeIfPresent(String.self, forKey: .logo)) ?? nil
        } else {
            // Legacy flat string
            let str = try decoder.singleValueContainer().decode(String.self)
            name = str
            country = nil
            countryCode = nil
            logo = nil
        }
    }

    // Memberwise init for tests and previews
    init(name: String, country: String? = nil, countryCode: String? = nil, logo: String? = nil) {
        self.name = name
        self.country = country
        self.countryCode = countryCode
        self.logo = logo
    }

    enum CodingKeys: String, CodingKey {
        case name, country, logo
        case countryCode = "countryCode"
    }
}

nonisolated struct MatchWatchabilityComponent: Codable, Hashable, Sendable, Identifiable {
    let key: String
    let label: String
    let score: Int
    let weight: Int
    let contribution: Double
    let detail: String

    nonisolated var id: String { key }
}

nonisolated struct MatchWatchabilityIndex: Codable, Hashable, Sendable {
    let score: Int
    let tier: String
    let stars: Int
    let confidence: Double
    let modelVersion: String
    let components: [MatchWatchabilityComponent]

    // Derive presentation from score so cached responses from older models
    // use the same thresholds as the current API and minimum-rating filter.
    var ratingStars: Int {
        switch score {
        case 85...: 5
        case 70...: 4
        case 55...: 3
        case 30...: 2
        default: 1
        }
    }

    static func title(forStars stars: Int) -> String {
        switch stars {
        case 5: "Must watch"
        case 4: "Highly watchable"
        case 3: "Good watch"
        case 2: "Moderate"
        default: "For the diehards"
        }
    }

    var ratingTitle: String { Self.title(forStars: ratingStars) }

    enum CodingKeys: String, CodingKey {
        case score
        case tier
        case stars
        case confidence
        case modelVersion = "model_version"
        case components
    }
}

struct Match: Identifiable, Codable, Hashable, Sendable {
    let date: String
    let time: String
    let homeTeam: String
    let awayTeam: String
    let homeTeamId: String?
    let awayTeamId: String?
    let venueID: String?
    let venueDetails: MatchVenueDetails?
    let kickoffAt: String?
    let kickoffUpdate: KickoffUpdate?
    let lightContext: String?
    let homeShortName: String?
    let awayShortName: String?
    let league: String
    let leagueId: String?
    let leagueSubcategory: String?
    let seasonID: Int?
    let roundNumber: Int?
    let competitionWeight: Double?
    let watchabilityIndex: MatchWatchabilityIndex?
    let detailsURL: String?
    let matchDetailsIDValue: String?
    let hasBbcSourceValue: Bool?
    let tvChannels: [TvChannel]
    let homeScore: Int?
    let awayScore: Int?
    let aggregateHomeScore: Int?
    let aggregateAwayScore: Int?
    let firstLegHomeScore: Int?
    let firstLegAwayScore: Int?
    let scoreStatus: String?
    let updatedAt: String?
    let homeGoalScorers: [MatchGoalScorer]
    let awayGoalScorers: [MatchGoalScorer]
    let homeAssists: [MatchAssistProvider]
    let awayAssists: [MatchAssistProvider]
    let homeYellowCards: [MatchYellowCardEvent]
    let awayYellowCards: [MatchYellowCardEvent]
    let homeRedCards: [MatchRedCardEvent]
    let awayRedCards: [MatchRedCardEvent]
    let homeVarEvents: [MatchVarEvent]
    let awayVarEvents: [MatchVarEvent]
    let teamLineups: MatchTeamLineups?
    let penaltyResult: String?
    let isTestMatch: Bool?

    nonisolated init(
        date: String,
        time: String,
        homeTeam: String,
        awayTeam: String,
        homeTeamId: String? = nil,
        awayTeamId: String? = nil,
        venueID: String? = nil,
        venueDetails: MatchVenueDetails? = nil,
        kickoffAt: String? = nil,
        kickoffUpdate: KickoffUpdate? = nil,
        lightContext: String? = nil,
        homeShortName: String? = nil,
        awayShortName: String? = nil,
        league: String,
        leagueId: String? = nil,
        leagueSubcategory: String? = nil,
        seasonID: Int? = nil,
        roundNumber: Int? = nil,
        competitionWeight: Double? = nil,
        watchabilityIndex: MatchWatchabilityIndex? = nil,
        detailsURL: String? = nil,
        matchDetailsID: String? = nil,
        hasBbcSource: Bool? = nil,
        tvChannels: [TvChannel],
        homeScore: Int? = nil,
        awayScore: Int? = nil,
        aggregateHomeScore: Int? = nil,
        aggregateAwayScore: Int? = nil,
        firstLegHomeScore: Int? = nil,
        firstLegAwayScore: Int? = nil,
        scoreStatus: String? = nil,
        updatedAt: String? = nil,
        homeGoalScorers: [MatchGoalScorer] = [],
        awayGoalScorers: [MatchGoalScorer] = [],
        homeAssists: [MatchAssistProvider] = [],
        awayAssists: [MatchAssistProvider] = [],
        homeYellowCards: [MatchYellowCardEvent] = [],
        awayYellowCards: [MatchYellowCardEvent] = [],
        homeRedCards: [MatchRedCardEvent] = [],
        awayRedCards: [MatchRedCardEvent] = [],
        homeVarEvents: [MatchVarEvent] = [],
        awayVarEvents: [MatchVarEvent] = [],
        teamLineups: MatchTeamLineups? = nil,
        penaltyResult: String? = nil,
        isTestMatch: Bool? = nil
    ) {
        self.date = date
        self.time = time
        self.homeTeam = homeTeam
        self.awayTeam = awayTeam
        self.homeTeamId = homeTeamId
        self.awayTeamId = awayTeamId
        self.venueID = venueID
        self.venueDetails = venueDetails
        self.kickoffAt = kickoffAt
        self.kickoffUpdate = kickoffUpdate
        self.lightContext = lightContext
        self.homeShortName = homeShortName
        self.awayShortName = awayShortName
        self.league = league
        self.leagueId = leagueId
        self.leagueSubcategory = leagueSubcategory
        self.seasonID = seasonID
        self.roundNumber = roundNumber
        self.competitionWeight = competitionWeight
        self.watchabilityIndex = watchabilityIndex
        self.detailsURL = detailsURL
        self.matchDetailsIDValue = Self.normalizedMatchDetailsID(matchDetailsID)
        self.hasBbcSourceValue = hasBbcSource
        self.tvChannels = tvChannels
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.aggregateHomeScore = aggregateHomeScore
        self.aggregateAwayScore = aggregateAwayScore
        self.firstLegHomeScore = firstLegHomeScore
        self.firstLegAwayScore = firstLegAwayScore
        self.scoreStatus = scoreStatus
        self.updatedAt = updatedAt
        self.homeGoalScorers = homeGoalScorers
        self.awayGoalScorers = awayGoalScorers
        self.homeAssists = homeAssists
        self.awayAssists = awayAssists
        self.homeYellowCards = homeYellowCards
        self.awayYellowCards = awayYellowCards
        self.homeRedCards = homeRedCards
        self.awayRedCards = awayRedCards
        self.homeVarEvents = homeVarEvents
        self.awayVarEvents = awayVarEvents
        self.teamLineups = teamLineups
        self.penaltyResult = penaltyResult
        self.isTestMatch = isTestMatch
    }

    nonisolated var id: String {
        "\(date)|\(time)|\(league)|\(homeTeam)|\(awayTeam)"
    }

    nonisolated var isFACupEarlyRound: Bool {
        let competitionID = leagueId?.lowercased()
        let competitionOption = FixtureViewOptionID.legacyCompetition(league)
        guard competitionID == "39" || competitionID == "fa-cup" ||
                competitionID == "english-fa-cup" ||
                competitionOption == FixtureViewOptionID.competition("fa-cup") else {
            return false
        }

        // BSD exposes round_name as league_subcategory. Named stages take
        // precedence because qualifying and knockout rounds can reuse numbers.
        let round = (leagueSubcategory ?? "")
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        guard !round.isEmpty else {
            return roundNumber == 1 || roundNumber == 2
        }
        if round.contains(where: { $0.hasPrefix("qualif") || $0 == "preliminary" }) {
            return true
        }
        let properRound = round.filter { $0 != "proper" && $0 != "replay" && $0 != "replays" }
            .joined(separator: " ")
        return ["1", "2", "round 1", "round 2", "1st round", "2nd round",
                "first round", "second round", "round one", "round two"].contains(properRound)
    }

    nonisolated var displayHomeTeam: String {
        TeamIdentityStore.displayShortName(homeShortName, for: homeTeam) ?? homeTeam
    }

    nonisolated var displayAwayTeam: String {
        TeamIdentityStore.displayShortName(awayShortName, for: awayTeam) ?? awayTeam
    }

    nonisolated func goalCredits(for side: MatchCompetitionTeamSide) -> MatchGoalCredits {
        switch side {
        case .home:
            MatchGoalCredits(
                scorers: homeGoalScorers,
                ownGoalScorers: awayGoalScorers,
                assists: homeAssists
            )
        case .away:
            MatchGoalCredits(
                scorers: awayGoalScorers,
                ownGoalScorers: homeGoalScorers,
                assists: awayAssists
            )
        }
    }

    nonisolated var dateTime: Date? {
        MatchDateParser.parse(date: date, time: time)
    }

    nonisolated var matchDetailsID: String? {
        if let explicit = Self.normalizedMatchDetailsID(matchDetailsIDValue) {
            return explicit
        }
        return Self.matchDetailsID(from: detailsURL)
    }

    nonisolated var hasBbcMatchEntry: Bool {
        hasBbcSourceValue == true ||
            matchDetailsID != nil ||
            tvChannels.contains { $0.name.caseInsensitiveCompare("BBC Sport Website") == .orderedSame }
    }

    nonisolated var dateOnly: Date? {
        MatchDateParser.parse(date: date, time: "00:00")
    }

    nonisolated var hasScore: Bool {
        homeScore != nil && awayScore != nil
    }

    var scoreLine: String? {
        guard let homeScore, let awayScore else { return nil }
        return "\(homeScore) - \(awayScore)"
    }

    var extendedMatchStatusText: String? {
        if isAbandoned {
            return "Match abandoned"
        }
        if isExtraTimeInProgress {
            return "Extra time being played"
        }

        guard isFinished else { return nil }

        if let penaltyWinnerSummaryText {
            return penaltyWinnerSummaryText
        }

        guard stabilizedScoreStatus() == "AET" else {
            return nil
        }

        let winner: String
        if let aggregate = resolvedAggregateScore, aggregate.home != aggregate.away {
            let homeWins = aggregate.home > aggregate.away
            winner = homeWins ? homeTeam : awayTeam
            let winnerScore = homeWins ? aggregate.home : aggregate.away
            let loserScore = homeWins ? aggregate.away : aggregate.home
            return "\(winner) won \(winnerScore)-\(loserScore) on aggregate after extra time"
        } else if let homeScore, let awayScore, homeScore != awayScore {
            winner = homeScore > awayScore ? homeTeam : awayTeam
        } else {
            return nil
        }
        return "\(winner) won after extra time"
    }

    var hasAggregateScore: Bool {
        resolvedAggregateScore != nil
    }

    nonisolated var hasKnownAggregateScore: Bool {
        resolvedAggregateScore != nil
    }

    nonisolated var hasDisplayableAggregateScore: Bool {
        hasKnownAggregateScore
    }

    var shouldShowAggregateBracketScoresInline: Bool {
        isUpcomingScorelessFixture && hasDisplayableAggregateScore
    }

    var resolvedAggregateHomeScore: Int? {
        resolvedAggregateScore?.home
    }

    var resolvedAggregateAwayScore: Int? {
        resolvedAggregateScore?.away
    }

    var aggregateSummaryText: String? {
        guard let aggregate = resolvedAggregateScore else { return nil }
        let aggregateHomeScore = aggregate.home
        let aggregateAwayScore = aggregate.away
        return "Agg: \(aggregateHomeScore)-\(aggregateAwayScore)"
    }

    var winnerSummaryText: String? {
        if isFinished, let extendedMatchStatusText {
            return extendedMatchStatusText
        }

        if let aggregateWinnerSummary = aggregateWinnerSummaryText {
            return aggregateWinnerSummary
        }

        return nil
    }

    var penaltyDetailSummaryText: String? {
        let trimmedPenaltyResult = penaltyResult?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmedPenaltyResult, !trimmedPenaltyResult.isEmpty else {
            return nil
        }
        guard let scorePair = Self.firstScorePair(in: trimmedPenaltyResult) else {
            return "AET: \(trimmedPenaltyResult)"
        }

        let homeMentioned = Self.containsTeamName(homeTeam, in: trimmedPenaltyResult)
        let awayMentioned = Self.containsTeamName(awayTeam, in: trimmedPenaltyResult)
        let winner: String
        let winnerScore: Int
        let loserScore: Int

        if homeMentioned != awayMentioned {
            let mentionedHome = homeMentioned
            winner = mentionedHome ? homeTeam : awayTeam
            winnerScore = scorePair.0
            loserScore = scorePair.1
        } else if scorePair.0 == scorePair.1 {
            return "AET: \(trimmedPenaltyResult)"
        } else {
            let homeWins = scorePair.0 > scorePair.1
            winner = homeWins ? homeTeam : awayTeam
            winnerScore = homeWins ? scorePair.0 : scorePair.1
            loserScore = homeWins ? scorePair.1 : scorePair.0
        }

        return "AET: \(winner) win \(winnerScore)-\(loserScore) on penalties"
    }

    var displayScoreStatus: String? {
        if let penaltyDisplayScoreText {
            return penaltyDisplayScoreText
        }
        guard let scoreStatus = stabilizedScoreStatus() else { return nil }
        return MatchStatusFormatter.displayValue(for: scoreStatus)
    }

    nonisolated var isInProgress: Bool {
        guard let scoreStatus = stabilizedScoreStatus() else { return false }
        return MatchStatusFormatter.isInProgress(scoreStatus)
    }

    nonisolated var isExtraTimeInProgress: Bool {
        guard let scoreStatus = stabilizedScoreStatus() else { return false }
        return MatchStatusFormatter.isExtraTimeInProgress(scoreStatus)
    }

    nonisolated var isFinished: Bool {
        guard let scoreStatus = stabilizedScoreStatus() else { return false }
        return MatchStatusFormatter.isFinished(scoreStatus)
    }

    nonisolated var isPostponed: Bool {
        MatchStatusFormatter.isPostponed(scoreStatus)
    }

    nonisolated var isAbandoned: Bool {
        MatchStatusFormatter.isAbandoned(scoreStatus)
    }

    nonisolated var isFinalRound: Bool {
        leagueSubcategory?.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare("Final") == .orderedSame
    }

    nonisolated var isUpcomingScorelessFixture: Bool {
        if isPostponed || isAbandoned {
            return false
        }
        return Self.isUpcomingScorelessFixture(
            date: date,
            time: time,
            homeScore: homeScore,
            awayScore: awayScore,
            scoreStatus: scoreStatus,
            inProgress: nil
        )
    }

    nonisolated var displayLeague: String {
        let baseLeague = league.trimmingCharacters(in: .whitespacesAndNewlines)
        if let subcategory = leagueSubcategory, !subcategory.isEmpty {
            return "\(baseLeague): \(subcategory)"
        }
        return baseLeague
    }

    func withScore(
        home: Int,
        away: Int,
        status: String?,
        aggregateHome: Int? = nil,
        aggregateAway: Int? = nil
    ) -> Match {
        let nextAggregateHome = aggregateHome ?? adjustedAggregate(
            base: resolvedAggregateHomeScore,
            previousScore: homeScore,
            nextScore: home,
            hasFirstLegBaseline: firstLegHomeScore != nil
        )
        let nextAggregateAway = aggregateAway ?? adjustedAggregate(
            base: resolvedAggregateAwayScore,
            previousScore: awayScore,
            nextScore: away,
            hasFirstLegBaseline: firstLegAwayScore != nil
        )

        return Match(
            date: date,
            time: time,
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTeamId: homeTeamId,
            awayTeamId: awayTeamId,
            venueID: venueID,
            venueDetails: venueDetails,
            kickoffAt: kickoffAt,
            kickoffUpdate: kickoffUpdate,
            lightContext: lightContext,
            homeShortName: homeShortName,
            awayShortName: awayShortName,
            league: league,
            leagueId: leagueId,
            leagueSubcategory: leagueSubcategory,
            seasonID: seasonID,
            roundNumber: roundNumber,
            competitionWeight: competitionWeight,
            watchabilityIndex: watchabilityIndex,
            detailsURL: detailsURL,
            matchDetailsID: matchDetailsIDValue,
            hasBbcSource: hasBbcSourceValue,
            tvChannels: tvChannels,
            homeScore: home,
            awayScore: away,
            aggregateHomeScore: nextAggregateHome,
            aggregateAwayScore: nextAggregateAway,
            firstLegHomeScore: firstLegHomeScore,
            firstLegAwayScore: firstLegAwayScore,
            scoreStatus: status,
            updatedAt: updatedAt,
            homeGoalScorers: homeGoalScorers,
            awayGoalScorers: awayGoalScorers,
            homeAssists: homeAssists,
            awayAssists: awayAssists,
            homeYellowCards: homeYellowCards,
            awayYellowCards: awayYellowCards,
            homeRedCards: homeRedCards,
            awayRedCards: awayRedCards,
            homeVarEvents: homeVarEvents,
            awayVarEvents: awayVarEvents,
            teamLineups: teamLineups,
            penaltyResult: penaltyResult,
            isTestMatch: isTestMatch
        )
    }

    nonisolated func withTvChannels(_ channels: [TvChannel]) -> Match {
        Match(
            date: date,
            time: time,
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTeamId: homeTeamId,
            awayTeamId: awayTeamId,
            venueID: venueID,
            venueDetails: venueDetails,
            kickoffAt: kickoffAt,
            kickoffUpdate: kickoffUpdate,
            lightContext: lightContext,
            homeShortName: homeShortName,
            awayShortName: awayShortName,
            league: league,
            leagueId: leagueId,
            leagueSubcategory: leagueSubcategory,
            seasonID: seasonID,
            roundNumber: roundNumber,
            competitionWeight: competitionWeight,
            watchabilityIndex: watchabilityIndex,
            detailsURL: detailsURL,
            matchDetailsID: matchDetailsIDValue,
            hasBbcSource: hasBbcSourceValue,
            tvChannels: channels,
            homeScore: homeScore,
            awayScore: awayScore,
            aggregateHomeScore: aggregateHomeScore,
            aggregateAwayScore: aggregateAwayScore,
            firstLegHomeScore: firstLegHomeScore,
            firstLegAwayScore: firstLegAwayScore,
            scoreStatus: scoreStatus,
            updatedAt: updatedAt,
            homeGoalScorers: homeGoalScorers,
            awayGoalScorers: awayGoalScorers,
            homeAssists: homeAssists,
            awayAssists: awayAssists,
            homeYellowCards: homeYellowCards,
            awayYellowCards: awayYellowCards,
            homeRedCards: homeRedCards,
            awayRedCards: awayRedCards,
            homeVarEvents: homeVarEvents,
            awayVarEvents: awayVarEvents,
            teamLineups: teamLineups,
            penaltyResult: penaltyResult,
            isTestMatch: isTestMatch
        )
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(String.self, forKey: .date)
        time = try container.decode(String.self, forKey: .time)
        homeTeam = try container.decode(String.self, forKey: .homeTeam)
        awayTeam = try container.decode(String.self, forKey: .awayTeam)
        homeTeamId = try container.decodeIfPresent(String.self, forKey: .homeTeamId)
        awayTeamId = try container.decodeIfPresent(String.self, forKey: .awayTeamId)
        venueID = try container.decodeIfPresent(String.self, forKey: .venueID)
        venueDetails = try container.decodeIfPresent(MatchVenueDetails.self, forKey: .venueDetails)
        kickoffAt = try container.decodeIfPresent(String.self, forKey: .kickoffAt)
        kickoffUpdate = try? container.decodeIfPresent(KickoffUpdate.self, forKey: .kickoffUpdate)
        lightContext = try container.decodeIfPresent(String.self, forKey: .lightContext)
        homeShortName = try container.decodeIfPresent(String.self, forKey: .homeShortName)
        awayShortName = try container.decodeIfPresent(String.self, forKey: .awayShortName)
        league = try container.decode(String.self, forKey: .league)
        leagueId = try container.decodeIfPresent(String.self, forKey: .leagueId)
        leagueSubcategory = try container.decodeIfPresent(String.self, forKey: .leagueSubcategory)
        seasonID = try container.decodeIfPresent(Int.self, forKey: .seasonID)
        roundNumber = try container.decodeIfPresent(Int.self, forKey: .roundNumber)
        competitionWeight = try container.decodeIfPresent(Double.self, forKey: .competitionWeight)
        watchabilityIndex = try container.decodeIfPresent(
            MatchWatchabilityIndex.self,
            forKey: .watchabilityIndex
        )
        detailsURL = try container.decodeIfPresent(String.self, forKey: .detailsURL)
        matchDetailsIDValue = Self.normalizedMatchDetailsID(
            try container.decodeIfPresent(String.self, forKey: .matchDetailsIDValue)
        )
        hasBbcSourceValue = try container.decodeIfPresent(Bool.self, forKey: .hasBbcSourceValue)
        tvChannels = try container.decodeIfPresent([TvChannel].self, forKey: .tvChannels) ?? []
        homeScore = try container.decodeIfPresent(Int.self, forKey: .homeScore)
        awayScore = try container.decodeIfPresent(Int.self, forKey: .awayScore)
        aggregateHomeScore = try container.decodeIfPresent(Int.self, forKey: .aggregateHomeScore)
        aggregateAwayScore = try container.decodeIfPresent(Int.self, forKey: .aggregateAwayScore)
        firstLegHomeScore = try container.decodeIfPresent(Int.self, forKey: .firstLegHomeScore)
        firstLegAwayScore = try container.decodeIfPresent(Int.self, forKey: .firstLegAwayScore)
        scoreStatus = try container.decodeIfPresent(String.self, forKey: .scoreStatus)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        homeGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .homeGoalScorers) ?? []
        awayGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .awayGoalScorers) ?? []
        homeAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .homeAssists) ?? []
        awayAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .awayAssists) ?? []
        homeYellowCards = try container.decodeIfPresent([MatchYellowCardEvent].self, forKey: .homeYellowCards) ?? []
        awayYellowCards = try container.decodeIfPresent([MatchYellowCardEvent].self, forKey: .awayYellowCards) ?? []
        homeRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .homeRedCards) ?? []
        awayRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .awayRedCards) ?? []
        homeVarEvents = try container.decodeIfPresent([MatchVarEvent].self, forKey: .homeVarEvents) ?? []
        awayVarEvents = try container.decodeIfPresent([MatchVarEvent].self, forKey: .awayVarEvents) ?? []
        teamLineups = try container.decodeIfPresent(MatchTeamLineups.self, forKey: .teamLineups)
        penaltyResult = try container.decodeIfPresent(String.self, forKey: .penaltyResult)
        isTestMatch = try container.decodeIfPresent(Bool.self, forKey: .isTestMatch)

    }

    enum CodingKeys: String, CodingKey {
        case date
        case time
        case homeTeam = "home_team"
        case awayTeam = "away_team"
        case homeTeamId = "home_team_id"
        case awayTeamId = "away_team_id"
        case venueID = "venue_id"
        case venueDetails = "venue_details"
        case kickoffAt = "kickoff_at"
        case kickoffUpdate = "kickoff_update"
        case lightContext = "light_context"
        case homeShortName = "home_short_name"
        case awayShortName = "away_short_name"
        case league
        case leagueId = "league_id"
        case leagueSubcategory = "league_subcategory"
        case seasonID = "season_id"
        case roundNumber = "round_number"
        case competitionWeight = "competition_weight"
        case watchabilityIndex = "watchability_index"
        case detailsURL = "details_url"
        case matchDetailsIDValue = "match_details_id"
        case hasBbcSourceValue = "has_bbc_source"
        case tvChannels = "tv_channels"
        case homeScore = "home_score"
        case awayScore = "away_score"
        case aggregateHomeScore = "aggregate_home_score"
        case aggregateAwayScore = "aggregate_away_score"
        case firstLegHomeScore = "first_leg_home_score"
        case firstLegAwayScore = "first_leg_away_score"
        case scoreStatus = "score_status"
        case updatedAt = "updated_at"
        case homeGoalScorers = "home_goal_scorers"
        case awayGoalScorers = "away_goal_scorers"
        case homeAssists = "home_assists"
        case awayAssists = "away_assists"
        case homeYellowCards = "home_yellow_cards"
        case awayYellowCards = "away_yellow_cards"
        case homeRedCards = "home_red_cards"
        case awayRedCards = "away_red_cards"
        case homeVarEvents = "home_var_events"
        case awayVarEvents = "away_var_events"
        case teamLineups = "team_lineups"
        case penaltyResult = "penalty_result"
        case isTestMatch = "is_test_match"
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(date, forKey: .date)
        try container.encode(time, forKey: .time)
        try container.encode(homeTeam, forKey: .homeTeam)
        try container.encode(awayTeam, forKey: .awayTeam)
        try container.encodeIfPresent(homeTeamId, forKey: .homeTeamId)
        try container.encodeIfPresent(awayTeamId, forKey: .awayTeamId)
        try container.encodeIfPresent(venueID, forKey: .venueID)
        try container.encodeIfPresent(venueDetails, forKey: .venueDetails)
        try container.encodeIfPresent(kickoffAt, forKey: .kickoffAt)
        try container.encodeIfPresent(kickoffUpdate, forKey: .kickoffUpdate)
        try container.encodeIfPresent(lightContext, forKey: .lightContext)
        try container.encodeIfPresent(homeShortName, forKey: .homeShortName)
        try container.encodeIfPresent(awayShortName, forKey: .awayShortName)
        try container.encode(league, forKey: .league)
        try container.encodeIfPresent(leagueId, forKey: .leagueId)
        try container.encodeIfPresent(leagueSubcategory, forKey: .leagueSubcategory)
        try container.encodeIfPresent(seasonID, forKey: .seasonID)
        try container.encodeIfPresent(roundNumber, forKey: .roundNumber)
        try container.encodeIfPresent(competitionWeight, forKey: .competitionWeight)
        try container.encodeIfPresent(watchabilityIndex, forKey: .watchabilityIndex)
        try container.encodeIfPresent(detailsURL, forKey: .detailsURL)
        try container.encodeIfPresent(matchDetailsIDValue, forKey: .matchDetailsIDValue)
        try container.encodeIfPresent(hasBbcSourceValue, forKey: .hasBbcSourceValue)
        try container.encode(tvChannels, forKey: .tvChannels)
        try container.encodeIfPresent(homeScore, forKey: .homeScore)
        try container.encodeIfPresent(awayScore, forKey: .awayScore)
        try container.encodeIfPresent(aggregateHomeScore, forKey: .aggregateHomeScore)
        try container.encodeIfPresent(aggregateAwayScore, forKey: .aggregateAwayScore)
        try container.encodeIfPresent(firstLegHomeScore, forKey: .firstLegHomeScore)
        try container.encodeIfPresent(firstLegAwayScore, forKey: .firstLegAwayScore)
        try container.encodeIfPresent(scoreStatus, forKey: .scoreStatus)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encode(homeGoalScorers, forKey: .homeGoalScorers)
        try container.encode(awayGoalScorers, forKey: .awayGoalScorers)
        try container.encode(homeAssists, forKey: .homeAssists)
        try container.encode(awayAssists, forKey: .awayAssists)
        try container.encode(homeYellowCards, forKey: .homeYellowCards)
        try container.encode(awayYellowCards, forKey: .awayYellowCards)
        try container.encode(homeRedCards, forKey: .homeRedCards)
        try container.encode(awayRedCards, forKey: .awayRedCards)
        try container.encode(homeVarEvents, forKey: .homeVarEvents)
        try container.encode(awayVarEvents, forKey: .awayVarEvents)
        try container.encodeIfPresent(teamLineups, forKey: .teamLineups)
        try container.encodeIfPresent(penaltyResult, forKey: .penaltyResult)
        try container.encodeIfPresent(isTestMatch, forKey: .isTestMatch)
    }

    nonisolated static func == (lhs: Match, rhs: Match) -> Bool {
        lhs.date == rhs.date &&
        lhs.time == rhs.time &&
        lhs.homeTeam == rhs.homeTeam &&
        lhs.awayTeam == rhs.awayTeam &&
        lhs.venueID == rhs.venueID &&
        lhs.venueDetails == rhs.venueDetails &&
        lhs.kickoffAt == rhs.kickoffAt &&
        lhs.kickoffUpdate == rhs.kickoffUpdate &&
        lhs.lightContext == rhs.lightContext &&
        lhs.homeShortName == rhs.homeShortName &&
        lhs.awayShortName == rhs.awayShortName &&
        lhs.league == rhs.league &&
        lhs.leagueId == rhs.leagueId &&
        lhs.leagueSubcategory == rhs.leagueSubcategory &&
        lhs.seasonID == rhs.seasonID &&
        lhs.roundNumber == rhs.roundNumber &&
        lhs.competitionWeight == rhs.competitionWeight &&
        lhs.watchabilityIndex == rhs.watchabilityIndex &&
        lhs.detailsURL == rhs.detailsURL &&
        lhs.matchDetailsIDValue == rhs.matchDetailsIDValue &&
        lhs.hasBbcSourceValue == rhs.hasBbcSourceValue &&
        lhs.tvChannels == rhs.tvChannels &&
        lhs.homeScore == rhs.homeScore &&
        lhs.awayScore == rhs.awayScore &&
        lhs.aggregateHomeScore == rhs.aggregateHomeScore &&
        lhs.aggregateAwayScore == rhs.aggregateAwayScore &&
        lhs.firstLegHomeScore == rhs.firstLegHomeScore &&
        lhs.firstLegAwayScore == rhs.firstLegAwayScore &&
        lhs.scoreStatus == rhs.scoreStatus &&
        lhs.updatedAt == rhs.updatedAt &&
        lhs.homeGoalScorers == rhs.homeGoalScorers &&
        lhs.awayGoalScorers == rhs.awayGoalScorers &&
        lhs.homeAssists == rhs.homeAssists &&
        lhs.awayAssists == rhs.awayAssists &&
        lhs.homeYellowCards == rhs.homeYellowCards &&
        lhs.awayYellowCards == rhs.awayYellowCards &&
        lhs.homeRedCards == rhs.homeRedCards &&
        lhs.awayRedCards == rhs.awayRedCards &&
        lhs.homeVarEvents == rhs.homeVarEvents &&
        lhs.awayVarEvents == rhs.awayVarEvents &&
        lhs.teamLineups == rhs.teamLineups &&
        lhs.penaltyResult == rhs.penaltyResult &&
        lhs.isTestMatch == rhs.isTestMatch &&
        lhs.homeTeamId == rhs.homeTeamId &&
        lhs.awayTeamId == rhs.awayTeamId
    }

    func withDetails(_ details: MatchDetailsPayload, partialState: Bool = false) -> Match {
        guard isCompatible(with: details) else {
            return self
        }

        let nextDate = details.date ?? date
        let nextTime = details.time ?? time
        let isPostponedStatus = MatchStatusFormatter.isPostponed(details.scoreStatus)
        let shouldClearScores = Self.isUpcomingScorelessFixture(
            date: nextDate,
            time: nextTime,
            homeScore: details.homeScore,
            awayScore: details.awayScore,
            scoreStatus: details.scoreStatus,
            inProgress: details.inProgress
        ) || isPostponedStatus
        // A scoreless generic live flag must not displace a confirmed postponement.
        let keepPostponed = isPostponed && details.scoreStatus?.uppercased() == "LIVE" &&
            details.homeScore == nil && details.awayScore == nil
        let mergedScoreStatus = (keepPostponed || (isPostponedStatus && !hasScore)) ? "POSTPONED" : MatchStatusFormatter.preferredStatus(
            current: scoreStatus,
            incoming: details.scoreStatus
        )
        // Batch states and cached details can omit the report. A fresh full response owns removals.
        let sameKickoff = nextDate == date && nextTime == time &&
            (details.kickoffAt == nil || kickoffAt == nil || details.kickoffAt == kickoffAt)
        let keepUpdate = partialState && kickoffUpdate != nil && sameKickoff &&
            MatchStatusFormatter.stabilizedStatus(
                mergedScoreStatus,
                kickoff: dateTime,
                hasScore: details.homeScore != nil || details.awayScore != nil,
                hasGoals: !details.homeGoalScorers.isEmpty || !details.awayGoalScorers.isEmpty
            ) == (isPostponed ? "POSTPONED" : "DELAYED")
        // A details payload can lag the list (e.g. a monitor snapshot frozen
        // mid-match): if the list already knows the match finished but details
        // doesn't, details' score is stale too — keep the list's own score
        // rather than pairing a fresh status with a stale scoreline.
        let detailsScoreIsStale = MatchStatusFormatter.isFinished(scoreStatus ?? "") &&
            !MatchStatusFormatter.isFinished(details.scoreStatus ?? "")

        return Match(
            date: details.date ?? date,
            time: details.time ?? time,
            homeTeam: details.homeTeam ?? homeTeam,
            awayTeam: details.awayTeam ?? awayTeam,
            homeTeamId: details.homeTeamId ?? homeTeamId,
            awayTeamId: details.awayTeamId ?? awayTeamId,
            venueID: details.venueID ?? venueID,
            venueDetails: details.venueDetails ?? venueDetails,
            kickoffAt: details.kickoffAt ?? kickoffAt,
            kickoffUpdate: details.kickoffUpdate ?? (keepUpdate ? kickoffUpdate : nil),
            lightContext: details.lightContext ?? lightContext,
            homeShortName: details.homeShortName ?? homeShortName,
            awayShortName: details.awayShortName ?? awayShortName,
            league: details.league ?? league,
            leagueId: leagueId,
            leagueSubcategory: leagueSubcategory,
            seasonID: seasonID,
            roundNumber: roundNumber,
            competitionWeight: competitionWeight,
            watchabilityIndex: watchabilityIndex,
            detailsURL: details.detailsURL ?? detailsURL,
            matchDetailsID: details.id,
            hasBbcSource: hasBbcSourceValue,
            tvChannels: tvChannels,
            homeScore: shouldClearScores ? nil : (detailsScoreIsStale ? homeScore : (details.homeScore ?? homeScore)),
            awayScore: shouldClearScores ? nil : (detailsScoreIsStale ? awayScore : (details.awayScore ?? awayScore)),
            aggregateHomeScore: details.aggregateHomeScore ?? aggregateHomeScore,
            aggregateAwayScore: details.aggregateAwayScore ?? aggregateAwayScore,
            firstLegHomeScore: details.firstLegHomeScore ?? firstLegHomeScore,
            firstLegAwayScore: details.firstLegAwayScore ?? firstLegAwayScore,
            scoreStatus: shouldClearScores && !isPostponedStatus && !keepPostponed ? nil : mergedScoreStatus,
            updatedAt: details.updatedAt ?? updatedAt,
            homeGoalScorers: details.homeGoalScorers,
            awayGoalScorers: details.awayGoalScorers,
            homeAssists: details.homeAssists,
            awayAssists: details.awayAssists,
            homeYellowCards: details.homeYellowCards,
            awayYellowCards: details.awayYellowCards,
            homeRedCards: details.homeRedCards,
            awayRedCards: details.awayRedCards,
            homeVarEvents: details.homeVarEvents,
            awayVarEvents: details.awayVarEvents,
            teamLineups: details.matchContext != nil ? details.teamLineups : (details.teamLineups ?? teamLineups),
            penaltyResult: details.penaltyResult ?? penaltyResult,
            isTestMatch: isTestMatch
        )
    }

    func withLiveState(_ details: MatchDetailsPayload) -> Match {
        let refreshed = withDetails(details, partialState: true)
        guard refreshed != self else { return self }

        return Match(
            date: refreshed.date,
            time: refreshed.time,
            homeTeam: refreshed.homeTeam,
            awayTeam: refreshed.awayTeam,
            homeTeamId: refreshed.homeTeamId,
            awayTeamId: refreshed.awayTeamId,
            venueID: refreshed.venueID,
            venueDetails: refreshed.venueDetails,
            kickoffAt: refreshed.kickoffAt,
            kickoffUpdate: refreshed.kickoffUpdate,
            lightContext: refreshed.lightContext,
            homeShortName: refreshed.homeShortName,
            awayShortName: refreshed.awayShortName,
            league: refreshed.league,
            leagueId: refreshed.leagueId,
            leagueSubcategory: refreshed.leagueSubcategory,
            seasonID: refreshed.seasonID,
            roundNumber: refreshed.roundNumber,
            competitionWeight: refreshed.competitionWeight,
            watchabilityIndex: refreshed.watchabilityIndex,
            detailsURL: refreshed.detailsURL,
            matchDetailsID: refreshed.matchDetailsID,
            hasBbcSource: refreshed.hasBbcSourceValue,
            tvChannels: refreshed.tvChannels,
            homeScore: refreshed.homeScore,
            awayScore: refreshed.awayScore,
            aggregateHomeScore: refreshed.aggregateHomeScore,
            aggregateAwayScore: refreshed.aggregateAwayScore,
            firstLegHomeScore: refreshed.firstLegHomeScore,
            firstLegAwayScore: refreshed.firstLegAwayScore,
            scoreStatus: refreshed.scoreStatus,
            updatedAt: refreshed.updatedAt,
            homeGoalScorers: homeGoalScorers,
            awayGoalScorers: awayGoalScorers,
            homeAssists: homeAssists,
            awayAssists: awayAssists,
            homeYellowCards: homeYellowCards,
            awayYellowCards: awayYellowCards,
            homeRedCards: homeRedCards,
            awayRedCards: awayRedCards,
            homeVarEvents: homeVarEvents,
            awayVarEvents: awayVarEvents,
            teamLineups: teamLineups,
            penaltyResult: refreshed.penaltyResult,
            isTestMatch: isTestMatch
        )
    }

    func isCompatible(with details: MatchDetailsPayload) -> Bool {
        let detailsHome = details.homeTeam?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let detailsAway = details.awayTeam?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !detailsHome.isEmpty, !detailsAway.isEmpty else {
            return false
        }

        guard Self.teamIdentityMatches(
            matchID: homeTeamId,
            matchName: homeTeam,
            detailsID: details.homeTeamId,
            detailsName: detailsHome
        ), Self.teamIdentityMatches(
            matchID: awayTeamId,
            matchName: awayTeam,
            detailsID: details.awayTeamId,
            detailsName: detailsAway
        )
        else {
            return false
        }

        if let detailsDate = Self.normalizedLookupDate(details.date), detailsDate != date {
            return false
        }

        if let detailsTime = Self.normalizedLookupTime(details.time),
           !lookupTimesAreComparable(detailsTime, Self.normalizedLookupTime(time) ?? "00:00") {
            return false
        }

        return true
    }

    private static func teamIdentityMatches(
        matchID: String?,
        matchName: String,
        detailsID: String?,
        detailsName: String
    ) -> Bool {
        let normalizedMatchID = matchID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalizedDetailsID = detailsID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !normalizedMatchID.isEmpty || !normalizedDetailsID.isEmpty {
            return !normalizedMatchID.isEmpty &&
                !normalizedDetailsID.isEmpty &&
                normalizedMatchID == normalizedDetailsID
        }
        return TeamIdentityStore.shared.matches(matchName, detailsName)
    }

    nonisolated var visibleKickoffUpdate: KickoffUpdate? {
        guard let kickoffUpdate, kickoffUpdate.attribution.sourceURL != nil,
              isPostponed || stabilizedScoreStatus() == "DELAYED" else { return nil }
        return kickoffUpdate
    }

    nonisolated var delayCheckDates: [Date] {
        guard !hasScore, let kickoff = dateTime else { return [.distantPast] }
        return [.distantPast, kickoff.addingTimeInterval(MatchStatusFormatter.delayInterval)]
    }

    nonisolated func stabilizedScoreStatus(now: Date = Date()) -> String? {
        MatchStatusFormatter.stabilizedStatus(
            scoreStatus,
            kickoff: dateTime,
            hasScore: hasScore,
            hasGoals: !homeGoalScorers.isEmpty || !awayGoalScorers.isEmpty,
            now: now
        )
    }

    private nonisolated static func matchDetailsID(from detailsURL: String?) -> String? {
        guard let detailsURL else { return nil }
        guard let parsed = URL(string: detailsURL) else { return nil }
        let path = parsed.path.lowercased()
        guard path.contains("/football/") else { return nil }
        guard let last = path.split(separator: "/").last else { return nil }
        let id = String(last)
        guard !id.isEmpty else { return nil }
        let allowed = CharacterSet.alphanumerics
        guard id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return id.lowercased()
    }

    private nonisolated static func normalizedMatchDetailsID(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        let allowed = CharacterSet.alphanumerics
        guard normalized.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return normalized
    }

    private nonisolated static func normalizedLookupDate(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }
        return Self.dateOnlyPattern.firstMatch(in: normalized, options: [], range: NSRange(location: 0, length: normalized.utf16.count)) != nil
            ? normalized
            : nil
    }

    private nonisolated static func normalizedLookupTime(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }
        return Self.timeOnlyPattern.firstMatch(in: normalized, options: [], range: NSRange(location: 0, length: normalized.utf16.count)) != nil
            ? normalized
            : nil
    }

    private nonisolated static func lookupTimeMinutes(_ value: String) -> Int? {
        let components = value.split(separator: ":")
        guard components.count == 2,
              let hours = Int(components[0]),
              let minutes = Int(components[1]),
              (0 ... 23).contains(hours),
              (0 ... 59).contains(minutes)
        else {
            return nil
        }

        return (hours * 60) + minutes
    }

    private nonisolated static let dateOnlyPattern = try! NSRegularExpression(pattern: #"^\d{4}-\d{2}-\d{2}$"#)
    private nonisolated static let timeOnlyPattern = try! NSRegularExpression(pattern: #"^\d{2}:\d{2}$"#)

    private func adjustedAggregate(
        base: Int?,
        previousScore: Int?,
        nextScore: Int,
        hasFirstLegBaseline: Bool
    ) -> Int? {
        guard let base else { return nil }
        guard let previousScore else {
            return hasFirstLegBaseline ? base + nextScore : base
        }
        return base + (nextScore - previousScore)
    }

    private nonisolated var resolvedAggregateScore: (home: Int, away: Int)? {
        let explicitAggregate: (home: Int, away: Int)? = {
            guard let aggregateHomeScore, let aggregateAwayScore else { return nil }
            guard !shouldSuppressPreKickoffPlaceholderAggregate(
                home: aggregateHomeScore,
                away: aggregateAwayScore
            ) else {
                return nil
            }
            return (aggregateHomeScore, aggregateAwayScore)
        }()

        if let firstLegHomeScore, let firstLegAwayScore {
            if homeScore != nil || awayScore != nil {
                return (
                    firstLegHomeScore + (homeScore ?? 0),
                    firstLegAwayScore + (awayScore ?? 0)
                )
            }

            return (firstLegHomeScore, firstLegAwayScore)
        }

        return explicitAggregate
    }

    private nonisolated func shouldSuppressPreKickoffPlaceholderAggregate(home: Int, away: Int) -> Bool {
        isUpcomingScorelessFixture &&
        home == 0 &&
        away == 0 &&
        firstLegHomeScore == nil &&
        firstLegAwayScore == nil
    }

    private var penaltyWinnerSummaryText: String? {
        let trimmedPenaltyResult = penaltyResult?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmedPenaltyResult, !trimmedPenaltyResult.isEmpty else {
            return nil
        }

        guard let scorePair = Self.firstScorePair(in: trimmedPenaltyResult) else {
            return trimmedPenaltyResult
        }

        let homeMentioned = Self.containsTeamName(homeTeam, in: trimmedPenaltyResult)
        let awayMentioned = Self.containsTeamName(awayTeam, in: trimmedPenaltyResult)
        let winner: String
        let winnerScore: Int
        let loserScore: Int
        if homeMentioned != awayMentioned {
            winner = homeMentioned ? homeTeam : awayTeam
            winnerScore = scorePair.0
            loserScore = scorePair.1
        } else if scorePair.0 == scorePair.1 {
            return trimmedPenaltyResult
        } else {
            let homeWins = scorePair.0 > scorePair.1
            winner = homeWins ? homeTeam : awayTeam
            winnerScore = homeWins ? scorePair.0 : scorePair.1
            loserScore = homeWins ? scorePair.1 : scorePair.0
        }

        return "\(winner) won \(winnerScore)-\(loserScore) on penalties"
    }

    private var penaltyDisplayScoreText: String? {
        let trimmedPenaltyResult = penaltyResult?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmedPenaltyResult, !trimmedPenaltyResult.isEmpty else {
            return nil
        }

        guard let scorePair = Self.firstScorePair(in: trimmedPenaltyResult) else {
            return nil
        }

        let homeMentioned = Self.containsTeamName(homeTeam, in: trimmedPenaltyResult)
        let awayMentioned = Self.containsTeamName(awayTeam, in: trimmedPenaltyResult)

        let homePenaltyScore: Int
        let awayPenaltyScore: Int
        if homeMentioned != awayMentioned {
            // One team name present — use it to orient the score.
            homePenaltyScore = homeMentioned ? scorePair.0 : scorePair.1
            awayPenaltyScore = homeMentioned ? scorePair.1 : scorePair.0
        } else {
            // No team names (e.g. bare "4-3") — first number is home, second is away.
            homePenaltyScore = scorePair.0
            awayPenaltyScore = scorePair.1
        }
        return "P \(homePenaltyScore)-\(awayPenaltyScore)"
    }

    private var aggregateWinnerSummaryText: String? {
        guard isFinished,
              let aggregate = resolvedAggregateScore,
              aggregate.home != aggregate.away
        else {
            return nil
        }

        let aggregateHomeScore = aggregate.home
        let aggregateAwayScore = aggregate.away
        let homeWins = aggregateHomeScore > aggregateAwayScore
        let winner = homeWins ? homeTeam : awayTeam
        let winnerScore = homeWins ? aggregateHomeScore : aggregateAwayScore
        let loserScore = homeWins ? aggregateAwayScore : aggregateHomeScore
        return "\(winner) win \(winnerScore) - \(loserScore) on aggregate"
    }

    private nonisolated static func isUpcomingScorelessFixture(
        date: String,
        time: String,
        homeScore: Int?,
        awayScore: Int?,
        scoreStatus: String?,
        inProgress: Bool?,
        now: Date = Date()
    ) -> Bool {
        guard homeScore == nil, awayScore == nil else { return false }
        guard inProgress != true else { return false }

        let normalizedStatus = scoreStatus?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        if let normalizedStatus, !normalizedStatus.isEmpty {
            if MatchStatusFormatter.isInProgress(normalizedStatus) ||
                MatchStatusFormatter.isFinished(normalizedStatus) {
                return false
            }
        }

        guard let kickoff = MatchDateParser.parse(date: date, time: time) else {
            return normalizedStatus == nil || normalizedStatus?.isEmpty == true
        }
        return kickoff.timeIntervalSince(now) > -(15 * 60)
    }

    private nonisolated static func containsTeamName(_ teamName: String, in text: String) -> Bool {
        let normalizedTeam = teamName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTeam.isEmpty else { return false }
        return text.range(of: normalizedTeam, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private nonisolated static func firstScorePair(in text: String) -> (Int, Int)? {
        guard let range = text.range(
            of: #"(\d+)\s*[-–]\s*(\d+)"#,
            options: .regularExpression
        ) else {
            return nil
        }

        let matched = String(text[range])
        let numbers = matched
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }

        guard numbers.count >= 2 else { return nil }
        return (numbers[0], numbers[1])
    }
}

enum MatchStatusFormatter {
    private nonisolated static let inProgressTokens: Set<String> = ["1H", "2H", "HT", "ET", "INPLAY", "LIVE"]
    private nonisolated static let completeTokens: Set<String> = ["FT", "AET", "PENS"]
    private nonisolated static let postponedTokens: Set<String> = ["POSTPONED", "MATCH POSTPONED"]
    private nonisolated static let abandonedTokens: Set<String> = ["ABANDONED", "MATCH ABANDONED"]
    private nonisolated static let minutePattern = #"^\d{1,3}(?:\+\d{1,2})?'?$"#
    private nonisolated static let extraTimeMinutePattern = #"^ET\s+(\d{1,3}(?:\+\d{1,2})?)'?$"#
    private nonisolated static let penaltyProgressPattern = #"^P\s+(\d+)\s*-\s*(\d+)$"#
    private nonisolated static let maximumLiveWindow: TimeInterval = 3.5 * 60 * 60

    nonisolated static func displayValue(for rawStatus: String) -> String {
        let status = canonicalStatus(rawStatus) ?? normalized(rawStatus)
        guard !status.isEmpty else { return rawStatus }
        if isMinuteStatus(status) {
            let minuteValue = status.replacingOccurrences(of: "'", with: "")
            return "\(minuteValue)'"
        }
        if isExtraTimeMinuteStatus(status) {
            let minuteValue = String(status.dropFirst(2))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "'", with: "")
            return "ET \(minuteValue)'"
        }
        if status == "DELAYED" { return "Delayed" }
        if status == "POSTPONED" {
            return "Match postponed"
        }
        return status
    }

    nonisolated static func isInProgress(_ rawStatus: String) -> Bool {
        let status = canonicalStatus(rawStatus) ?? normalized(rawStatus)
        guard !status.isEmpty else { return false }
        if isMinuteStatus(status) || isExtraTimeMinuteStatus(status) { return true }
        // Check complete tokens before penalty-shootout detection: "PENS" is a
        // final result, not an in-progress state. Only the live progress pattern
        // "P x-y" (e.g. "P 3-2") indicates an ongoing shootout.
        let token = status.uppercased()
        if completeTokens.contains(token) { return false }
        if isPenaltyShootoutStatus(status) { return true }
        return inProgressTokens.contains(token)
    }

    /// Half-time remains in progress for refreshes, but does not represent active play.
    nonisolated static func isActivelyPlaying(_ rawStatus: String) -> Bool {
        let status = canonicalStatus(rawStatus) ?? normalized(rawStatus)
        return status != "HT" && isInProgress(status)
    }

    nonisolated static func isFinished(_ rawStatus: String) -> Bool {
        let status = canonicalStatus(rawStatus) ?? normalized(rawStatus)
        guard !status.isEmpty else { return false }
        let token = status.uppercased()
        return completeTokens.contains(token)
    }

    nonisolated static func isExtraTimeInProgress(_ rawStatus: String) -> Bool {
        let status = canonicalStatus(rawStatus) ?? normalized(rawStatus)
        return status == "ET" || isExtraTimeMinuteStatus(status)
    }

    nonisolated static func isPostponed(_ rawStatus: String?) -> Bool {
        canonicalStatus(rawStatus) == "POSTPONED"
    }

    nonisolated static func isAbandoned(_ rawStatus: String?) -> Bool {
        canonicalStatus(rawStatus) == "ABANDONED"
    }

    nonisolated static func preferredStatus(current: String?, incoming: String?) -> String? {
        let currentStatus = normalizedStatus(current)
        let incomingStatus = normalizedStatus(incoming)

        guard let currentStatus else { return incomingStatus }
        guard let incomingStatus else { return currentStatus }

        if incomingStatus == "ABANDONED" { return incomingStatus }
        if currentStatus == "ABANDONED" {
            return isFinished(incomingStatus) || isInProgress(incomingStatus) ? incomingStatus : currentStatus
        }

        let currentState = statusState(for: currentStatus)
        let incomingState = statusState(for: incomingStatus)

        switch (currentState, incomingState) {
        case (.postponed, .unknown):
            return currentStatus
        case (.unknown, .postponed):
            return incomingStatus
        case (.postponed, .postponed):
            return incomingStatus
        case (.postponed, _):
            return incomingStatus
        case (_, .postponed):
            return currentStatus
        case (.finished, .finished):
            if currentStatus == "AET" && incomingStatus == "FT" {
                return currentStatus
            }
            if incomingStatus == "AET" && currentStatus == "FT" {
                return incomingStatus
            }
            return incomingStatus
        case (.finished, _):
            return currentStatus
        case (_, .finished):
            return incomingStatus
        default:
            break
        }

        let currentPenalty = isPenaltyShootoutStatus(currentStatus)
        let incomingPenalty = isPenaltyShootoutStatus(incomingStatus)
        if currentPenalty, !incomingPenalty {
            return currentStatus
        }
        if incomingPenalty, !currentPenalty {
            return incomingStatus
        }
        if currentPenalty, incomingPenalty {
            return incomingStatus
        }

        if incomingStatus == "HT", isFirstHalfMinuteStatus(currentStatus) {
            return incomingStatus
        }
        if currentStatus == "HT", isFirstHalfMinuteStatus(incomingStatus) {
            return currentStatus
        }

        let currentMinute = parseMatchTimeMinutes(currentStatus)
        let incomingMinute = parseMatchTimeMinutes(incomingStatus)
        if let currentMinute, let incomingMinute {
            return incomingMinute >= currentMinute ? incomingStatus : currentStatus
        }
        if currentMinute != nil || incomingMinute != nil {
            if let incomingMinute {
                if currentStatus == "LIVE" {
                    return incomingStatus
                }
                if currentStatus == "ET", incomingMinute <= 90 {
                    return currentStatus
                }
                return incomingStatus
            }

            if incomingStatus == "LIVE" {
                return currentStatus
            }
            if incomingStatus == "ET" || isPenaltyShootoutStatus(incomingStatus) {
                return incomingStatus
            }
            return incomingStatus
        }

        return incomingStatus
    }

    nonisolated static func prefersIncomingStatus(current: String?, incoming: String?) -> Bool {
        guard let incomingStatus = normalizedStatus(incoming) else { return false }
        return preferredStatus(current: current, incoming: incoming) == incomingStatus
    }

    nonisolated static let delayInterval: TimeInterval = 15 * 60

    nonisolated static func stabilizedStatus(
        _ rawStatus: String?,
        kickoff: Date?,
        hasScore: Bool,
        hasGoals: Bool = false,
        now: Date = Date()
    ) -> String? {
        let status = canonicalStatus(rawStatus)
        // A generic LIVE flag can be set at scheduled kick-off before play starts.
        if !hasScore, !hasGoals, let kickoff, ["", "NS", "LIVE", "INPLAY", "0", "0'"].contains(status ?? "") {
            return now >= kickoff.addingTimeInterval(delayInterval) ? "DELAYED" : nil
        }
        guard let trimmed = status else { return nil }
        if let kickoff, kickoff > now, !hasScore, isInProgress(trimmed) {
            return nil
        }

        guard hasScore, isInProgress(trimmed), let kickoff else {
            return trimmed
        }

        let elapsed = now.timeIntervalSince(kickoff)
        guard elapsed >= maximumLiveWindow else {
            return trimmed
        }

        return "FT"
    }

    nonisolated static func parseMatchTimeMinutes(_ matchTime: String?) -> Int? {
        guard let matchTime = matchTime?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }

        if matchTime.uppercased().range(of: extraTimeMinutePattern, options: .regularExpression) != nil {
            let minute = String(matchTime.dropFirst(2))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            return Int(minute)
        }

        if let match = matchTime.range(of: #"^(\d+)(?:\+(\d+))?[']?$"#, options: .regularExpression) {
            let components = matchTime[match].split(separator: "+")
            let base = Int(components[0].trimmingCharacters(in: CharacterSet(charactersIn: "'"))) ?? 0
            let added = components.count > 1 ? Int(components[1].trimmingCharacters(in: CharacterSet(charactersIn: "'"))) ?? 0 : 0
            return base + added
        }
        if matchTime.range(of: penaltyProgressPattern, options: .regularExpression) != nil {
            return 120
        }

        let upper = matchTime.uppercased()
        if upper.contains("HT") || upper.contains("HALF") { return 45 }
        if upper.contains("FT") || upper.contains("FULL") { return 90 }
        if upper == "AET" { return 120 }
        if upper == "PENS" || upper == "PEN" || upper == "PEN." { return 120 }

        return nil
    }

    private nonisolated static func normalized(_ rawStatus: String) -> String {
        rawStatus.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func isMinuteStatus(_ status: String) -> Bool {
        status.range(of: minutePattern, options: .regularExpression) != nil
    }

    private nonisolated static func isExtraTimeMinuteStatus(_ status: String) -> Bool {
        status.range(of: extraTimeMinutePattern, options: .regularExpression) != nil
    }

    nonisolated static func normalizedStatus(_ value: String?) -> String? {
        canonicalStatus(value)
    }

    private nonisolated static func isFirstHalfMinuteStatus(_ status: String) -> Bool {
        let trimmed = status.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isMinuteStatus(trimmed) else { return false }
        let baseMinute = trimmed.split(separator: "+", maxSplits: 1)[0]
            .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
        guard let minute = Int(baseMinute) else { return false }
        return minute <= 45
    }

    private nonisolated static func isPenaltyShootoutStatus(_ status: String) -> Bool {
        status == "PENS" ||
        status == "PEN" ||
        status == "PEN." ||
        status.range(of: penaltyProgressPattern, options: .regularExpression) != nil
    }

    private nonisolated static func trimmedStatus(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    private nonisolated static func canonicalStatus(_ value: String?) -> String? {
        guard let value = trimmedStatus(value) else {
            return nil
        }
        if let match = value.range(of: penaltyProgressPattern, options: .regularExpression) {
            let parts = value[match]
                .split(whereSeparator: { !$0.isNumber })
                .map(String.init)
            if parts.count >= 2 {
                return "P \(parts[0])-\(parts[1])"
            }
        }
        let uppercased = value.uppercased()
        if postponedTokens.contains(uppercased) {
            return "POSTPONED"
        }
        if abandonedTokens.contains(uppercased) {
            return "ABANDONED"
        }
        return uppercased
    }

    private nonisolated static func statusState(for status: String) -> StatusState {
        if status == "POSTPONED" {
            return .postponed
        }
        if completeTokens.contains(status) {
            return .finished
        }
        if parseMatchTimeMinutes(status) != nil || inProgressTokens.contains(status) {
            return .inProgress
        }
        return .unknown
    }

    private enum StatusState: Sendable {
        case postponed
        case finished
        case inProgress
        case unknown
    }
}

enum MatchDateParser {
    private nonisolated static let parseCacheLock = NSLock()
    private nonisolated static let displayFormatterLock = NSLock()
    private nonisolated(unsafe) static var parsedDatesByKey: [String: Date] = [:]
    private nonisolated(unsafe) static var invalidParseKeys: Set<String> = []
    private nonisolated static let displayDateFormatter: DateFormatter = {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone.current
        dateFormatter.dateFormat = "EEE, MMM d, yyyy"
        return dateFormatter
    }()

    nonisolated static func parse(date: String, time: String) -> Date? {
        let cacheKey = "\(date)|\(time)"
        parseCacheLock.lock()
        if let cached = parsedDatesByKey[cacheKey] {
            parseCacheLock.unlock()
            return cached
        }
        if invalidParseKeys.contains(cacheKey) {
            parseCacheLock.unlock()
            return nil
        }
        parseCacheLock.unlock()

        guard let (year, month, day) = parseDateComponents(date),
              let (hour, minute) = parseTimeComponents(time) else {
            parseCacheLock.lock()
            invalidParseKeys.insert(cacheKey)
            parseCacheLock.unlock()
            return nil
        }

        var components = DateComponents()
        components.calendar = Calendar.current
        components.timeZone = TimeZone.current
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        guard let resolved = components.date else {
            parseCacheLock.lock()
            invalidParseKeys.insert(cacheKey)
            parseCacheLock.unlock()
            return nil
        }

        parseCacheLock.lock()
        parsedDatesByKey[cacheKey] = resolved
        parseCacheLock.unlock()
        return resolved
    }

    nonisolated static func displayDate(_ date: Date) -> String {
        displayFormatterLock.lock()
        defer { displayFormatterLock.unlock() }
        return displayDateFormatter.string(from: date)
    }

    nonisolated static func displayDateWithRelative(_ date: Date) -> String {
        let base = displayDate(date)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "\(base) (Today)"
        }
        if calendar.isDateInTomorrow(date) {
            return "\(base) (Tomorrow)"
        }
        return base
    }

    private nonisolated static func parseDateComponents(_ value: String) -> (Int, Int, Int)? {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        return (year, month, day)
    }

    private nonisolated static func parseTimeComponents(_ value: String) -> (Int, Int)? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]) else {
            return nil
        }
        return (hour, minute)
    }
}

private func lookupTimesAreComparable(_ lhs: String, _ rhs: String) -> Bool {
    if lhs == rhs || lhs == "00:00" || rhs == "00:00" {
        return true
    }

    guard let leftMinutes = lookupTimeMinutes(lhs), let rightMinutes = lookupTimeMinutes(rhs) else {
        return false
    }

    let minuteDelta = leftMinutes >= rightMinutes
        ? leftMinutes - rightMinutes
        : rightMinutes - leftMinutes
    return minuteDelta <= 120
}

private func lookupTimeMinutes(_ value: String) -> Int? {
    let components = value.split(separator: ":")
    guard components.count == 2,
          let hours = Int(components[0]),
          let minutes = Int(components[1]),
          (0 ... 23).contains(hours),
          (0 ... 59).contains(minutes)
    else {
        return nil
    }

    return (hours * 60) + minutes
}
