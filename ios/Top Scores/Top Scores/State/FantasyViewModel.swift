import Foundation
import Combine
import os

enum FantasyServiceStatus {
    case updating, waiting

    init(error: Error) {
        if let failure = error as? FantasyPublicAPIError, case .gameUpdating = failure {
            self = .updating
        } else if let failure = error as? APIClientError,
                  case let .badStatus(_, _, body) = failure,
                  body.contains("fantasy_game_updating") {
            self = .updating
        } else {
            self = .waiting
        }
    }

    var title: String { self == .updating ? "The game is updating" : "Waiting for FPL" }

    func detail(cached: Bool) -> String {
        let prefix = self == .waiting ? "FPL may be updating. " : ""
        return prefix + (cached ? "Showing your last saved team. We’ll keep checking."
            : "We’ll keep checking and show your team as soon as it’s ready.")
    }
}

func fantasyLoadFailureShouldAutomaticallyRetry(_ error: Error) -> Bool {
    if let fantasyError = error as? FantasyPublicAPIError {
        switch fantasyError {
        case .gameUpdating, .invalidHTTPResponse, .decodeFailed:
            return true
        case let .badStatus(statusCode, _, _):
            return fantasyHTTPStatusShouldAutomaticallyRetry(statusCode)
        case .invalidURL, .authenticationRequired:
            return false
        }
    }

    if let apiError = error as? APIClientError {
        switch apiError {
        case let .badStatus(statusCode, _, _):
            return fantasyHTTPStatusShouldAutomaticallyRetry(statusCode)
        case .invalidHTTPResponse:
            return true
        default:
            return false
        }
    }

    if let urlError = error as? URLError {
        return [
            .timedOut,
            .cannotFindHost,
            .cannotConnectToHost,
            .networkConnectionLost,
            .dnsLookupFailed,
            .notConnectedToInternet,
            .resourceUnavailable,
            .internationalRoamingOff,
            .dataNotAllowed,
            .secureConnectionFailed,
        ].contains(urlError.code)
    }

    return error is DecodingError
}

func fantasyUserFriendlyLoadErrorMessage(for error: Error) -> String {
    if fantasyLoadFailureShouldAutomaticallyRetry(error) {
        return FantasyServiceStatus(error: error).detail(cached: false)
    }
    return "We couldn’t load your Fantasy data right now. Please try again."
}

func fantasyAutomaticRetryDelay(forAttempt attempt: Int, jitter: Double) -> TimeInterval {
    let boundedAttempt = min(max(attempt, 0), 5)
    let baseDelay = min(60, 3 * pow(2, Double(boundedAttempt)))
    let boundedJitter = min(max(jitter, 0), 1)
    return min(60, baseDelay * (0.85 + (0.30 * boundedJitter)))
}

private func fantasyHTTPStatusShouldAutomaticallyRetry(_ statusCode: Int) -> Bool {
    statusCode == 408 || statusCode == 425 || statusCode == 429 || (500...599).contains(statusCode)
}

func fantasyFixtureMatchesMatch(
    _ fixture: FantasyFixture,
    homeTeamID: Int,
    awayTeamID: Int,
    fixtureKickoff: Date?,
    matchKickoff: Date?,
    kickoffTolerance: TimeInterval = 12 * 60 * 60
) -> Bool {
    guard fixture.teamH == homeTeamID,
          fixture.teamA == awayTeamID,
          let fixtureKickoff,
          let matchKickoff else {
        return false
    }
    return abs(fixtureKickoff.timeIntervalSince(matchKickoff)) <= kickoffTolerance
}

@MainActor
final class FantasyViewModel: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var data: FantasySquadDisplayData?
    @Published private(set) var previousTeamData: FantasySquadDisplayData?
    @Published private(set) var rivalSquads: [FantasyRivalSquad] = []
    @Published private(set) var trackedLeagueStandings: [FantasyTrackedLeagueStanding] = []
    @Published private(set) var leagueChipsByEntryID: [Int: [FantasyChip]] = [:]
    @Published private(set) var leagueInPlayStatusByEntryID: [Int: Bool] = [:]
    @Published private(set) var myProfile: FantasyEntryProfile?
    @Published private(set) var lastUpdated: Date?
    // Whether the Premier League season is currently active, per the server's daily
    // bsd_leagues check. Gates the bottom-nav FPL badge so it doesn't show outside
    // the season. Defaults to false until the server/cache confirms the season.
    @Published private(set) var isSeasonActive = false
    @Published private(set) var requiresAuthentication = false
    @Published private(set) var authenticatedEntryID: Int?
    @Published private(set) var serviceStatus: FantasyServiceStatus = .waiting
    @Published private(set) var shouldAutomaticallyRetry = false
    @Published var errorMessage: String?
    @Published private(set) var matchHistoryRevision = 0
    /// Pre-computed context for MatchRow. Updated whenever squad data, expected points, or the
    /// bootstrap lookup changes. MatchRow observes this value rather than the whole FantasyViewModel,
    /// so rows only re-render when fantasy data actually changes (not on isLoading / isRefreshing etc).
    @Published private(set) var matchRowContext: FantasyMatchRowContext = .empty

    private var matchRowContextVersion = 0

    private let fantasyPublicClient: FantasyPublicAPIClient
    private let rivalScoreDefaults: UserDefaults
    @Published private(set) var rivalScoreSnapshots: [Int: FantasyRivalScoreSnapshot] = [:]
    @Published private(set) var staleRivalEntryIDs: Set<Int> = []
    @Published private(set) var loadingRivalEntryIDs: Set<Int> = []
    @Published private(set) var configuredRivals: [FantasyRivalManager] = []
    private var rivalScoreStorageKey: String?
    @Published private(set) var rivalScoreGameweekID: Int?

    init(
        fantasyPublicClient: FantasyPublicAPIClient = FantasyPublicAPIClient(),
        rivalScoreDefaults: UserDefaults = .standard
    ) {
        self.fantasyPublicClient = fantasyPublicClient
        self.rivalScoreDefaults = rivalScoreDefaults
    }

    private let fantasyAuthenticatedClient = FantasyAuthenticatedAPIClient()
    private var cachedBootstrapLookup: FantasyBootstrapLookup?
    private var cachedBootstrapFetchedAt: Date?
    private var cachedBootstrapBaseURL: String?
    private let bootstrapCacheTTL: TimeInterval = 12 * 60 * 60
    private var cachedTransferRecommendations: [String: (payload: FantasyTransferRecommendationsResponse, fetchedAt: Date)] = [:]
    private let transferRecommendationsCacheTTL: TimeInterval = 10 * 60
    private var cachedAssistantManagerResponses: [String: (payload: FantasyAssistantManagerResponse, fetchedAt: Date)] = [:]
    private let assistantManagerCacheTTL: TimeInterval = 60
    private var assistantManagerSyncStartedAtByKey: [String: Date] = [:]
    private let assistantManagerSyncCooldown: TimeInterval = 20
    private var cachedPlayerDetailsBootstrap: FantasyBootstrapLookup?
    private var cachedPlayerDetailsBootstrapFetchedAt: Date?
    private let playerDetailsBootstrapCacheTTL: TimeInterval = 6 * 60 * 60
    private var cachedSeasonFixtures: [FantasyFixture] = []
    private var cachedSeasonFixturesFetchedAt: Date?
    private let seasonFixturesCacheTTL: TimeInterval = 30 * 60
    private let seasonActiveCacheTTL: TimeInterval = 24 * 60 * 60
    private let seasonActiveDefaultsKey = "fantasy.seasonActive.events.value"
    private let seasonActiveCheckedAtDefaultsKey = "fantasy.seasonActive.events.checkedAt"
    private var rivalRefreshToken = UUID()
    private var leagueRefreshToken = UUID()
    private var rivalRefreshTask: Task<Void, Never>?
    private var leagueRefreshTask: Task<Void, Never>?
    private var assistantManagerPrewarmTask: Task<Void, Never>?
    private var detailedExpectedPointsTask: Task<Void, Never>?
    @Published private(set) var pitchRevision = 0
    private var lockedScoutPicks: [String: FantasyPicksResponse] = [:]

    func scoutPitch(base: String, week: Int) async throws -> FantasySquadDisplayData? {
        guard let snapshot = [currentSquadSnapshot, previousSquadSnapshot].compactMap({ $0 }).first(where: { $0.gameweek.id == week }),
              let bootstrap = currentSquadBootstrap, let deadline = snapshot.gameweek.deadlineTime else { return nil }
        let fixtures = currentSquadSeasonFixtures
        let key = base + "|" + deadline
        let picks: FantasyPicksResponse
        if let cached = lockedScoutPicks[key] {
            picks = cached
        } else {
            let selection: ScoutPitchSelection? = try await ScoutAPI.fetch(base, "/pitch/\(week)")
            guard let locked = selection?.picks(for: snapshot.gameweek) else { return nil }
            lockedScoutPicks[key] = locked
            picks = locked
        }
        try Task.checkCancellation()
        return await buildSquadDisplayData(
            gameweek: snapshot.gameweek, picksResponse: picks, liveResponse: snapshot.liveResponse,
            fixtures: snapshot.fixtures, seasonFixtures: fixtures, bootstrap: bootstrap, calculateWithoutEntry: true
        )
    }

    private var currentSquadSnapshot: FantasySquadSnapshot?
    private var previousSquadSnapshot: FantasySquadSnapshot?
    private var currentSquadBootstrap: FantasyBootstrapLookup?
    private var currentSquadSeasonFixtures: [FantasyFixture] = []
    private var leagueEntryStatusGameweekID: Int?
    private var leagueSelectedElementIDsByEntryID: [Int: Set<Int>] = [:]
    private var historicalMatchRecordsByKey: [String: FantasyMatchHistoryRecord] = [:]
    private var preparedHistoricalMatchContexts: [String: FantasyMatchFixtureContext] = [:]
    private var preparedHistoricalRecordDates: [String: Date] = [:]
    private var loadedHistoryEntryID: Int?
    private var isRefreshingCurrentScores = false
    private let trackedLeaguePageWindowRadius = 1
    private let setupRivalPageWindowRadius = 1
    private let leagueStandingsPageSize = 50
    private let setupRivalCandidateLimit = 200

    var pitchRollover: Date? {
        guard let previousSquadSnapshot else { return nil }
        return FantasyTeamGameweekResolver.pitchRollover(after: previousSquadSnapshot.fixtures)
    }

    @Published private(set) var privatePitchDeadline: Date?

    var activeFantasySeasonKey: String {
        let bootstrap = currentSquadBootstrap ?? cachedBootstrapLookup
        let gameweek = currentSquadSnapshot?.gameweek ?? bootstrap?.events.first
        if let bootstrap, let gameweek {
            return FantasyMatchHistoryRecord.seasonKey(
                gameweek: gameweek,
                events: bootstrap.events,
                fixtures: currentSquadSeasonFixtures
            )
        }
        return FantasyMatchHistoryRecord.seasonKey(containing: Date())
    }

    func playerProfileImageURL(for elementID: Int) -> URL? {
        let code = cachedBootstrapLookup?.elements.first(where: { $0.id == elementID })?.playerCode
        return FantasyPlayerProfileImageURL.make(fromPlayerCode: code)
    }

    func refreshSeasonActiveStatus(apiBaseURL: String) async {
        guard let baseURL = URL(string: apiBaseURL) else {
            isSeasonActive = false
            return
        }
        await refreshSeasonActiveIfNeeded(serverClient: APIClient(baseURL: baseURL))
    }

    func refreshInBackground(
        managerEntryID: String,
        apiBaseURL: String,
        rivalManagers: [FantasyRivalManager],
        trackedLeagues: [FantasyTrackedLeague]
    ) async {
        guard !isLoading, !isRefreshing else { return }
        await refresh(
            managerEntryID: managerEntryID,
            apiBaseURL: apiBaseURL,
            rivalManagers: rivalManagers,
            trackedLeagues: trackedLeagues
        )
    }

    struct FantasySquadSnapshot {
        let gameweek: FantasyGameweek
        let picksResponse: FantasyPicksResponse
        let liveResponse: FantasyEventLiveResponse
        let fixtures: [FantasyFixture]
    }

    private struct SetupRivalAccumulator {
        let entryID: Int
        let teamName: String
        let managerName: String
        let totalPoints: Int
        let eventPoints: Int
        let clubBadgeSrc: String?
        let sharedLeagueCount: Int
        let closestRankGap: Int

        func merged(with entry: FantasyClassicLeagueStandingEntry, rankGap: Int) -> SetupRivalAccumulator {
            SetupRivalAccumulator(
                entryID: entryID,
                teamName: teamName,
                managerName: managerName,
                totalPoints: max(totalPoints, entry.total),
                eventPoints: max(eventPoints, entry.eventTotal),
                clubBadgeSrc: clubBadgeSrc ?? entry.clubBadgeSrc,
                sharedLeagueCount: sharedLeagueCount + 1,
                closestRankGap: min(closestRankGap, rankGap)
            )
        }

        var candidate: FantasySetupRivalCandidate {
            FantasySetupRivalCandidate(
                entryID: entryID,
                teamName: teamName,
                managerName: managerName,
                totalPoints: totalPoints,
                eventPoints: eventPoints,
                clubBadgeSrc: clubBadgeSrc,
                sharedLeagueCount: sharedLeagueCount,
                closestRankGap: closestRankGap
            )
        }
    }

    func reset() {
        cancelBackgroundRefreshWork()
        isLoading = false
        isRefreshing = false
        data = nil
        previousTeamData = nil
        rivalSquads = []
        configuredRivals = []
        rivalScoreSnapshots = [:]
        staleRivalEntryIDs = []
        loadingRivalEntryIDs = []
        rivalScoreStorageKey = nil
        rivalScoreGameweekID = nil
        trackedLeagueStandings = []
        leagueChipsByEntryID = [:]
        leagueInPlayStatusByEntryID = [:]
        myProfile = nil
        lastUpdated = nil
        requiresAuthentication = false
        authenticatedEntryID = nil
        shouldAutomaticallyRetry = false
        errorMessage = nil
        cachedBootstrapLookup = nil
        cachedBootstrapFetchedAt = nil
        cachedBootstrapBaseURL = nil
        cachedTransferRecommendations = [:]
        cachedAssistantManagerResponses = [:]
        assistantManagerSyncStartedAtByKey = [:]
        cachedPlayerDetailsBootstrap = nil
        cachedPlayerDetailsBootstrapFetchedAt = nil
        cachedSeasonFixtures = []
        cachedSeasonFixturesFetchedAt = nil
        currentSquadSnapshot = nil
        previousSquadSnapshot = nil
        privatePitchDeadline = nil
        currentSquadBootstrap = nil
        currentSquadSeasonFixtures = []
        leagueEntryStatusGameweekID = nil
        leagueSelectedElementIDsByEntryID = [:]
        historicalMatchRecordsByKey = [:]
        preparedHistoricalMatchContexts = [:]
        preparedHistoricalRecordDates = [:]
        loadedHistoryEntryID = nil
        matchHistoryRevision += 1
        isRefreshingCurrentScores = false
        rebuildMatchRowContext()
    }

    func cancelBackgroundRefreshWork() {
        staleRivalEntryIDs.formUnion(loadingRivalEntryIDs)
        loadingRivalEntryIDs = []
        rivalRefreshToken = UUID()
        leagueRefreshToken = UUID()
        rivalRefreshTask?.cancel()
        rivalRefreshTask = nil
        leagueRefreshTask?.cancel()
        leagueRefreshTask = nil
        assistantManagerPrewarmTask?.cancel()
        assistantManagerPrewarmTask = nil
        detailedExpectedPointsTask?.cancel()
        detailedExpectedPointsTask = nil
    }

    /// Rebuilds the pre-computed FantasyMatchRowContext published to MatchRow.
    /// Must be called whenever squad data or the bootstrap lookup changes.
    private func rebuildMatchRowContext() {
        matchRowContextVersion += 1
        let expectedPoints = buildExpectedPointsDictionary()
        let lookup = FantasySquadMembershipLookup(squad: data, expectedPointsByElementID: expectedPoints)
        let eligibleKeys = Set(
            (cachedBootstrapLookup?.teams ?? []).flatMap {
                fantasyTeamLookupKeys($0.name)
            }
        )
        matchRowContext = FantasyMatchRowContext(
            lookup: lookup,
            eligibleLeagueTeamKeys: eligibleKeys,
            version: matchRowContextVersion
        )
    }

    /// Builds the expected-points dictionary that was previously computed inline inside each MatchRow body.
    private func buildExpectedPointsDictionary() -> [Int: Int] {
        guard let squad = data else { return [:] }
        return Dictionary(
            uniqueKeysWithValues: squad.allPlayers.compactMap { player in
                guard player.hasRemainingFixtureThisGameweek,
                      let expectedPoints = player.expectedPointsThisGameweek else {
                    return nil
                }
                return (player.elementID, Int(expectedPoints.rounded()))
            }
        )
    }

    private func isFreshAssistantManagerResponse(_ response: FantasyAssistantManagerResponse?) -> Bool {
        guard let response else { return false }
        return response.ready && response.stale != true
    }

    var currentSquadProjectedGameweekPoints: Double? {
        data?.detailedExpectedPointsThisGameweek
    }

    var hasLiveCurrentGameweekFixtures: Bool {
        currentSquadSnapshot?.fixtures.contains { fixture in
            fixture.started == true
                && fixture.finished != true
                && fixture.finishedProvisional != true
        } == true
    }

    var hasStartedCurrentGameweekFixtures: Bool {
        currentSquadSnapshot?.fixtures.contains { fixture in
            fixture.started == true
                || fixture.finished == true
                || fixture.finishedProvisional == true
        } == true
    }

    var leagueEntryStatusRefreshKey: String {
        let gameweekID = currentSquadSnapshot?.gameweek.id
            ?? previousSquadSnapshot?.gameweek.id
            ?? 0
        let liveTeams = currentLiveFixtureTeamIDs
            .sorted()
            .map(String.init)
            .joined(separator: ",")
        return "\(gameweekID)|\(liveTeams)"
    }

    private var currentLiveFixtureTeamIDs: Set<Int> {
        Set(currentSquadSnapshot?.fixtures.flatMap { fixture -> [Int] in
            guard FantasyFixtureLiveStateResolver.isLive(fixture) else {
                return []
            }
            return [fixture.teamH, fixture.teamA]
        } ?? [])
    }

    func populateLeagueEntryStatuses(
        for standings: [FantasyClassicLeagueStandingEntry]
    ) async {
        let bootstrap = currentSquadBootstrap ?? cachedBootstrapLookup
        let events = bootstrap?.events ?? []
        let gameweekID = FantasyTeamGameweekResolver.latestPublicTeamGameweek(from: events)?.id
            ?? currentSquadSnapshot?.gameweek.id
            ?? previousSquadSnapshot?.gameweek.id
        guard let gameweekID else { return }

        if leagueEntryStatusGameweekID != gameweekID {
            leagueEntryStatusGameweekID = gameweekID
            leagueChipsByEntryID = [:]
            leagueInPlayStatusByEntryID = [:]
            leagueSelectedElementIDsByEntryID = [:]
        }

        if let authenticatedEntryID {
            let ownSquad = data?.gameweekID == gameweekID ? data : previousTeamData
            if let ownSquad, ownSquad.gameweekID == gameweekID {
                leagueChipsByEntryID[authenticatedEntryID] = ownSquad.activeChips
                leagueSelectedElementIDsByEntryID[authenticatedEntryID] = Set(
                    ownSquad.allPlayers.map(\.elementID)
                )
            }
        }
        for rival in rivalSquads where rival.squad.gameweekID == gameweekID {
            leagueChipsByEntryID[rival.entryID] = rival.squad.activeChips
            leagueSelectedElementIDsByEntryID[rival.entryID] = Set(
                rival.squad.allPlayers.map(\.elementID)
            )
        }

        let unresolvedEntryIDs = standings
            .map(\.entry)
            .filter {
                leagueChipsByEntryID[$0] == nil
                    || leagueSelectedElementIDsByEntryID[$0] == nil
            }

        if !unresolvedEntryIDs.isEmpty {
            let publicClient = fantasyPublicClient
            await withTaskGroup(of: (Int, [FantasyChip]?, Set<Int>?).self) { group in
                let maximumConcurrentRequests = 6
                let initialRequestCount = min(maximumConcurrentRequests, unresolvedEntryIDs.count)
                for entryID in unresolvedEntryIDs.prefix(initialRequestCount) {
                    group.addTask {
                        let picks = try? await publicClient.fetchPicks(
                            entryID: entryID,
                            eventID: gameweekID
                        )
                        return (
                            entryID,
                            picks?.activeChips,
                            picks.map { Set($0.picks.map(\.element)) }
                        )
                    }
                }

                var nextEntryIndex = initialRequestCount
                while let (entryID, activeChips, selectedElementIDs) = await group.next() {
                    guard !Task.isCancelled else {
                        group.cancelAll()
                        return
                    }
                    if let activeChips {
                        leagueChipsByEntryID[entryID] = activeChips
                    }
                    if let selectedElementIDs {
                        leagueSelectedElementIDsByEntryID[entryID] = selectedElementIDs
                    }
                    if nextEntryIndex < unresolvedEntryIDs.count {
                        let nextEntryID = unresolvedEntryIDs[nextEntryIndex]
                        nextEntryIndex += 1
                        group.addTask {
                            let picks = try? await publicClient.fetchPicks(
                                entryID: nextEntryID,
                                eventID: gameweekID
                            )
                            return (
                                nextEntryID,
                                picks?.activeChips,
                                picks.map { Set($0.picks.map(\.element)) }
                            )
                        }
                    }
                }
            }
        }

        let teamIDByElementID = Dictionary(
            uniqueKeysWithValues: (bootstrap?.elements ?? []).map { ($0.id, $0.team) }
        )
        let liveTeamIDs = currentLiveFixtureTeamIDs
        for standing in standings {
            guard let selectedElementIDs = leagueSelectedElementIDsByEntryID[standing.entry] else {
                leagueInPlayStatusByEntryID[standing.entry] = false
                continue
            }
            leagueInPlayStatusByEntryID[standing.entry] = FantasyEntryLiveStatusResolver.hasInPlaySelection(
                selectedElementIDs: selectedElementIDs,
                teamIDByElementID: teamIDByElementID,
                liveTeamIDs: liveTeamIDs
            )
        }
    }

    var automaticScoreRefreshMinimumInterval: TimeInterval {
        if !staleRivalEntryIDs.isEmpty { return 30 }
        guard let data, let snapshot = currentSquadSnapshot else { return 15 * 60 }
        let hasAnyLiveFixture = snapshot.fixtures.contains { fixture in
            FantasyFixtureLiveStateResolver.isLive(fixture)
        }
        if data.hasActiveFixtures || (!rivalSquads.isEmpty && hasAnyLiveFixture) { return 30 }
        if data.scorePhase == .provisional {
            let hasUpcomingRelevantFixture = snapshot.fixtures.contains { fixture in
                guard !FantasyFixtureLiveStateResolver.isLive(fixture),
                      fixture.finished != true,
                      fixture.finishedProvisional != true else {
                    return false
                }
                return squadTeamIDs(in: snapshot).contains(fixture.teamH) ||
                    squadTeamIDs(in: snapshot).contains(fixture.teamA)
            }
            return hasUpcomingRelevantFixture ? 5 * 60 : 60
        }

        let now = Date()
        let nextKickoff = snapshot.fixtures
            .filter { fixture in
                guard fixture.started != true,
                      fixture.finished != true,
                      fixture.finishedProvisional != true else {
                    return false
                }
                let teamIDs = squadTeamIDs(in: snapshot)
                return teamIDs.contains(fixture.teamH) || teamIDs.contains(fixture.teamA)
            }
            .compactMap { Self.parseISO8601Date($0.kickoffTime) }
            .filter { $0 > now }
            .min()

        guard let nextKickoff else { return 15 * 60 }
        return min(15 * 60, max(30, nextKickoff.timeIntervalSince(now)))
    }

    /// Refreshes the locked active-gameweek picks, profile, fixture state, and official live points
    /// without repeating league or authenticated-team work.
    /// Returns true when FPL has just confirmed the gameweek via `data_checked`.
    func refreshCurrentScores() async -> Bool {
        guard !isLoading, !isRefreshing, !isRefreshingCurrentScores,
              let snapshot = currentSquadSnapshot,
              let entryID = authenticatedEntryID,
              currentSquadBootstrap != nil else {
            return false
        }

        isRefreshingCurrentScores = true
        defer { isRefreshingCurrentScores = false }
        let refreshToken = rivalRefreshToken

        do {
            async let refreshedProfileTask = fetchMyProfile(entryID: entryID)
            let refreshedBootstrap = try await timed("current_score_bootstrap") {
                try await fantasyPublicClient.fetchBootstrapStatic()
            }
            let refreshedGameweek = refreshedBootstrap.events.first(where: { $0.id == snapshot.gameweek.id })
                ?? snapshot.gameweek
            // Re-fetch locked picks at the deadline, including last-minute changes.
            if let deadline = privatePitchDeadline, deadline <= Date() { return true }
            let previousDataChecked = snapshot.gameweek.dataChecked == true

            let refreshedSnapshot = try await fetchCurrentScoreSnapshot(
                gameweek: refreshedGameweek,
                picksResponse: snapshot.picksResponse
            )
            let refreshedPicks = refreshedSnapshot.picksResponse
            let refreshedLive = refreshedSnapshot.liveResponse
            let refreshedFixtures = refreshedSnapshot.fixtures

            let mergedSeasonFixtures = Self.mergingFixtures(
                refreshedFixtures,
                into: currentSquadSeasonFixtures
            )
            let refreshedData = await buildSquadDisplayData(
                gameweek: refreshedGameweek,
                picksResponse: refreshedPicks,
                liveResponse: refreshedLive,
                fixtures: refreshedFixtures,
                seasonFixtures: mergedSeasonFixtures,
                bootstrap: refreshedBootstrap
            )

            guard !Task.isCancelled, rivalRefreshToken == refreshToken else { return false }
            currentSquadSnapshot = refreshedSnapshot
            currentSquadBootstrap = refreshedBootstrap
            currentSquadSeasonFixtures = mergedSeasonFixtures
            cachedBootstrapLookup = refreshedBootstrap
            cachedBootstrapFetchedAt = Date()
            cachedSeasonFixtures = mergedSeasonFixtures
            cachedSeasonFixturesFetchedAt = Date()
            let refreshedProfile = await refreshedProfileTask
            guard !Task.isCancelled, rivalRefreshToken == refreshToken else { return false }
            myProfile = fantasyStableEntryProfile(
                existing: myProfile,
                candidate: refreshedProfile,
                gameweekDataChecked: refreshedGameweek.dataChecked == true
            )
            data = refreshedData
            pitchRevision += 1
            if !configuredRivals.isEmpty, rivalRefreshTask == nil {
                let rivalSnapshot = (FantasyTeamGameweekResolver.isLiveScoringGameweek(refreshedGameweek)
                    || refreshedGameweek.dataChecked == true) ? refreshedSnapshot : previousSquadSnapshot
                if let rivalSnapshot {
                    prepareRivalScores(accountID: entryID, gameweekID: rivalSnapshot.gameweek.id, rivals: configuredRivals)
                    await refreshRivalScores(
                        rivals: configuredRivals,
                        gameweek: rivalSnapshot.gameweek,
                        liveResponse: rivalSnapshot.liveResponse,
                        fixtures: rivalSnapshot.fixtures,
                        seasonFixtures: mergedSeasonFixtures,
                        bootstrapLookup: refreshedBootstrap
                    )
                }
            }
            lastUpdated = Date()
            await persistHistoricalSnapshot(
                managerEntryID: entryID,
                snapshot: refreshedSnapshot,
                bootstrap: refreshedBootstrap
            )
            rebuildMatchRowContext()
            errorMessage = nil

            return !previousDataChecked && (refreshedGameweek.dataChecked == true ||
                (refreshedSnapshot.fixtures != snapshot.fixtures &&
                 FantasyTeamGameweekResolver.pitchRollover(after: refreshedSnapshot.fixtures) != nil))
        } catch {
            if !Self.isCancellationError(error), rivalRefreshToken == refreshToken {
                staleRivalEntryIDs.formUnion(configuredRivals.map(\.entryID))
                logPerf("current_score_refresh_failed error=\"\(error.localizedDescription)\"")
            }
            return false
        }
    }

    func fetchCurrentScoreSnapshot(
        gameweek: FantasyGameweek,
        picksResponse: FantasyPicksResponse
    ) async throws -> FantasySquadSnapshot {
        // Points and fixture flags must advance together; kickoff-time inference
        // expires after three hours and cannot replace an actual final status.
        async let fixtures = timed("current_score_fixtures event_id=\(gameweek.id)") {
            try await fantasyPublicClient.fetchEventFixtures(eventID: gameweek.id)
        }
        let live: FantasyEventLiveResponse
        if FantasyTeamGameweekResolver.isLiveScoringGameweek(gameweek) || gameweek.dataChecked == true {
            live = try await timed("current_score_live event_id=\(gameweek.id)") {
                try await fantasyPublicClient.fetchEventLive(eventID: gameweek.id)
            }
        } else {
            live = FantasyEventLiveResponse(elements: [])
        }
        return try await FantasySquadSnapshot(
            gameweek: gameweek,
            picksResponse: picksResponse,
            liveResponse: live,
            fixtures: fixtures
        )
    }

    private func squadTeamIDs(in snapshot: FantasySquadSnapshot) -> Set<Int> {
        guard let bootstrap = currentSquadBootstrap else { return [] }
        let elementsByID = Dictionary(uniqueKeysWithValues: bootstrap.elements.map { ($0.id, $0) })
        return Set(snapshot.picksResponse.picks.compactMap { elementsByID[$0.element]?.team })
    }

    private static func mergingFixtures(
        _ refreshedFixtures: [FantasyFixture],
        into seasonFixtures: [FantasyFixture]
    ) -> [FantasyFixture] {
        let refreshedByID = Dictionary(uniqueKeysWithValues: refreshedFixtures.map { ($0.id, $0) })
        let refreshedIDs = Set(refreshedByID.keys)
        return seasonFixtures.filter { !refreshedIDs.contains($0.id) } + refreshedFixtures
    }

    private static func parseISO8601Date(_ value: String?) -> Date? {
        guard let value else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        return ISO8601DateFormatter().date(from: value)
    }

    func isEligibleFantasyFixture(_ match: Match) -> Bool {
        guard match.league.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("Premier League") == .orderedSame
        else {
            return false
        }

        let premierLeagueTeamKeys = Set(
            (cachedBootstrapLookup?.teams ?? []).flatMap { team in
                fantasyTeamLookupKeys(team.name)
            }
        )

        guard !premierLeagueTeamKeys.isEmpty else {
            return true
        }

        let homeTeamKeys = fantasyTeamLookupKeys(match.homeTeam)
        let awayTeamKeys = fantasyTeamLookupKeys(match.awayTeam)

        return !homeTeamKeys.isDisjoint(with: premierLeagueTeamKeys) &&
            !awayTeamKeys.isDisjoint(with: premierLeagueTeamKeys)
    }

    func matchFixtureContext(
        for match: Match,
        managerEntryID rawManagerEntryID: String
    ) -> FantasyMatchFixtureContext? {
        let trimmedManagerEntryID = rawManagerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !match.isPostponed,
              isPremierLeagueMatch(match),
              let managerEntryID = Int(trimmedManagerEntryID),
              managerEntryID > 0 else {
            return nil
        }

        if match.isFinished {
            guard loadedHistoryEntryID == managerEntryID else { return nil }
            return preparedHistoricalMatchContexts[match.id]
        }

        if authenticatedEntryID == managerEntryID,
           let context = inMemoryMatchFixtureContext(for: match) {
            return context
        }

        return loadedHistoryEntryID == managerEntryID
            ? preparedHistoricalMatchContexts[match.id]
            : nil
    }

    func prepareMatchHistory(
        for match: Match,
        managerEntryID rawManagerEntryID: String
    ) async {
        let trimmedManagerEntryID = rawManagerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !match.isPostponed,
              isPremierLeagueMatch(match),
              let managerEntryID = Int(trimmedManagerEntryID),
              managerEntryID > 0 else {
            return
        }

        await loadPersistedMatchHistoryIfNeeded(managerEntryID: managerEntryID)
        guard !Task.isCancelled, loadedHistoryEntryID == managerEntryID else { return }

        let cachedMatch = historicalRecordMatch(for: match)
        if let cachedMatch {
            await prepareHistoricalMatchContext(
                record: cachedMatch.record,
                fixture: cachedMatch.fixture,
                match: match
            )
            if cachedMatch.record.hasCompleteFinalData {
                return
            }
        } else if !match.isFinished,
                  authenticatedEntryID == managerEntryID,
                  inMemoryMatchFixtureContext(for: match) != nil {
            return
        }

        guard let bootstrap = currentSquadBootstrap,
              let homeTeamID = fantasyTeamID(for: match.homeTeam, in: bootstrap),
              let awayTeamID = fantasyTeamID(for: match.awayTeam, in: bootstrap),
              let fixture = matchingFixture(
                  in: currentSquadSeasonFixtures,
                  homeTeamID: homeTeamID,
                  awayTeamID: awayTeamID,
                  match: match,
                  allowMissingKickoffFallback: false
              ),
              let gameweekID = fixture.event,
              let gameweek = bootstrap.events.first(where: { $0.id == gameweekID }) else {
            return
        }

        do {
            let snapshot = try await fetchSquadSnapshot(
                entryID: managerEntryID,
                gameweek: gameweek,
                labelPrefix: "history"
            )
            guard !Task.isCancelled, loadedHistoryEntryID == managerEntryID else { return }
            let record = await persistHistoricalSnapshot(
                managerEntryID: managerEntryID,
                snapshot: snapshot,
                bootstrap: bootstrap
            )
            guard let storedFixture = record.fixtures.first(where: { $0.id == fixture.id }) else {
                return
            }
            await prepareHistoricalMatchContext(
                record: record,
                fixture: storedFixture,
                match: match
            )
        } catch {
            if !Self.isCancellationError(error) {
                logPerf(
                    "history_match_unavailable event_id=\(gameweekID) error=\"\(error.localizedDescription)\""
                )
            }
        }
    }

    private func inMemoryMatchFixtureContext(for match: Match) -> FantasyMatchFixtureContext? {
        guard isEligibleFantasyFixture(match),
              let bootstrap = currentSquadBootstrap,
              let homeTeamID = fantasyTeamID(for: match.homeTeam, in: bootstrap),
              let awayTeamID = fantasyTeamID(for: match.awayTeam, in: bootstrap) else {
            return nil
        }

        let candidates: [(FantasySquadDisplayData?, FantasySquadSnapshot?)] = [
            (data, currentSquadSnapshot),
            (previousTeamData, previousSquadSnapshot)
        ]

        for (squad, snapshot) in candidates {
            guard let squad, let snapshot else {
                continue
            }
            guard let fixture = matchingFixture(
                in: snapshot.fixtures,
                homeTeamID: homeTeamID,
                awayTeamID: awayTeamID,
                match: match
            ) else {
                continue
            }

            return makeMatchFixtureContext(
                squad: squad,
                gameweek: snapshot.gameweek,
                liveResponse: snapshot.liveResponse,
                fixtures: snapshot.fixtures,
                fixture: fixture,
                bootstrap: bootstrap,
                match: match
            )
        }

        return nil
    }

    private func isPremierLeagueMatch(_ match: Match) -> Bool {
        match.league.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("Premier League") == .orderedSame
    }

    private func matchingFixture(
        in fixtures: [FantasyFixture],
        homeTeamID: Int,
        awayTeamID: Int,
        match: Match,
        allowMissingKickoffFallback: Bool = true
    ) -> FantasyFixture? {
        let teamFixtures = fixtures.filter {
            $0.teamH == homeTeamID && $0.teamA == awayTeamID
        }
        if let exactFixture = teamFixtures.first(where: {
            fantasyFixtureMatchesMatch(
                $0,
                homeTeamID: homeTeamID,
                awayTeamID: awayTeamID,
                fixtureKickoff: Self.parseISO8601Date($0.kickoffTime),
                matchKickoff: match.dateTime
            )
        }) {
            return exactFixture
        }
        guard allowMissingKickoffFallback,
              teamFixtures.count == 1,
              match.dateTime == nil || teamFixtures[0].kickoffTime == nil else {
            return nil
        }
        return teamFixtures[0]
    }

    private func fantasyTeamID(
        for teamName: String,
        in bootstrap: FantasyBootstrapLookup
    ) -> Int? {
        let matchKeys = fantasyTeamLookupKeys(teamName)
        return bootstrap.teams.first(where: {
            !fantasyTeamLookupKeys($0.name).isDisjoint(with: matchKeys)
        })?.id
    }

    private func makeMatchFixtureContext(
        squad: FantasySquadDisplayData,
        gameweek: FantasyGameweek,
        liveResponse: FantasyEventLiveResponse,
        fixtures: [FantasyFixture],
        fixture: FantasyFixture,
        bootstrap: FantasyBootstrapLookup,
        match: Match
    ) -> FantasyMatchFixtureContext {
        let elementsByID = Dictionary(uniqueKeysWithValues: bootstrap.elements.map { ($0.id, $0) })
        let liveByElementID = Dictionary(uniqueKeysWithValues: liveResponse.elements.map { ($0.id, $0) })
        let effectiveMultipliersByElementID = squad.effectivePlayerMultipliersByElementID
        let fixtureCountsByTeamID = fixtures.reduce(into: [Int: Int]()) { counts, fixture in
            counts[fixture.teamH, default: 0] += 1
            counts[fixture.teamA, default: 0] += 1
        }
        let fixtureBPSByElementID = liveResponse.elements.reduce(into: [Int: Int]()) { values, liveElement in
            guard let teamID = elementsByID[liveElement.id]?.team,
                  teamID == fixture.teamH || teamID == fixture.teamA else {
                return
            }
            let hasSingleFixture = fixtureCountsByTeamID[teamID] == 1
            let minutes = liveElement.statValue("minutes", forFixtureID: fixture.id)
                ?? (hasSingleFixture ? liveElement.stats.minutes : nil)
                ?? 0
            let bps = liveElement.statValue("bps", forFixtureID: fixture.id)
                ?? (hasSingleFixture ? liveElement.stats.bps : nil)
            guard minutes > 0, let bps else { return }
            values[liveElement.id] = bps
        }
        let provisionalBonusByElementID = FantasyProvisionalBonusResolver.bonusByElementID(
            bpsByElementID: fixtureBPSByElementID
        )

        var expectedPointsByElementID: [Int: Double] = [:]
        var pointsByElementID: [Int: Int] = [:]

        for player in squad.allPlayers {
            let teamID = elementsByID[player.elementID]?.team
            if let teamID,
               let fixtureCount = fixtureCountsByTeamID[teamID],
               fixtureCount > 0 {
                // FPL exposes ep_this for the gameweek rather than per fixture.
                // Split it evenly in a double gameweek so every match retains a
                // useful estimate without repeating the full projection.
                let officialGameweekExpectedPoints = elementsByID[player.elementID]?
                    .expectedPoints(for: gameweek)
                let gameweekExpectedPoints = officialGameweekExpectedPoints ?? {
                    fixtureCount == 1 ? player.expectedPointsThisGameweek : nil
                }()
                if let gameweekExpectedPoints {
                    let expectedFixturePoints = gameweekExpectedPoints / Double(fixtureCount)
                    let multiplier = effectiveMultipliersByElementID[player.elementID] ?? 0
                    expectedPointsByElementID[player.elementID] = expectedFixturePoints * Double(multiplier)
                }
            }

            let rawFixturePoints: Int
            if match.isInProgress,
               let teamID,
               teamID == fixture.teamH || teamID == fixture.teamA {
                rawFixturePoints = FantasyLiveScoringEngine.score(
                    player: player,
                    liveElement: liveByElementID[player.elementID],
                    fixtureID: fixture.id,
                    hasSingleGameweekFixture: fixtureCountsByTeamID[teamID] == 1,
                    match: match,
                    isHomeTeam: teamID == fixture.teamH,
                    provisionalBonus: provisionalBonusByElementID[player.elementID]
                ).total
            } else if let explainedPoints = liveByElementID[player.elementID]?.points(forFixtureID: fixture.id) {
                rawFixturePoints = explainedPoints
            } else if let teamID, fixtureCountsByTeamID[teamID] == 1 {
                // Older cached payloads may predate decoding `explain`; the
                // gameweek total is still exact when the club has one fixture.
                rawFixturePoints = player.rawPoints
            } else {
                rawFixturePoints = 0
            }
            let effectiveMultiplier = effectiveMultipliersByElementID[player.elementID] ?? 0
            pointsByElementID[player.elementID] = rawFixturePoints * effectiveMultiplier
        }

        return FantasyMatchFixtureContext(
            squad: squad,
            fixtureID: fixture.id,
            seasonKey: FantasyMatchHistoryRecord.seasonKey(
                gameweek: gameweek,
                events: bootstrap.events,
                fixtures: fixtures
            ),
            expectedPointsByElementID: expectedPointsByElementID,
            pointsByElementID: pointsByElementID
        )
    }

    private func loadPersistedMatchHistoryIfNeeded(managerEntryID: Int) async {
        guard loadedHistoryEntryID != managerEntryID else { return }
        loadedHistoryEntryID = managerEntryID
        historicalMatchRecordsByKey = [:]
        preparedHistoricalMatchContexts = [:]
        preparedHistoricalRecordDates = [:]
        matchHistoryRevision += 1

        let records = await FantasyMatchHistoryStore.shared.loadRecords(
            managerEntryID: managerEntryID
        )
        guard loadedHistoryEntryID == managerEntryID else { return }
        historicalMatchRecordsByKey = Dictionary(
            records.map { ($0.storageKey, $0) },
            uniquingKeysWith: { existing, candidate in
                candidate.savedAt > existing.savedAt ? candidate : existing
            }
        )
        matchHistoryRevision += 1
    }

    private func historicalRecordMatch(
        for match: Match
    ) -> (record: FantasyMatchHistoryRecord, fixture: FantasyFixture)? {
        var exactMatches: [(FantasyMatchHistoryRecord, FantasyFixture, TimeInterval)] = []
        var missingKickoffMatches: [(FantasyMatchHistoryRecord, FantasyFixture)] = []

        for record in historicalMatchRecordsByKey.values {
            guard let homeTeamID = fantasyTeamID(for: match.homeTeam, in: record.bootstrap),
                  let awayTeamID = fantasyTeamID(for: match.awayTeam, in: record.bootstrap) else {
                continue
            }
            let teamFixtures = record.fixtures.filter {
                $0.teamH == homeTeamID && $0.teamA == awayTeamID
            }
            for fixture in teamFixtures {
                let fixtureKickoff = Self.parseISO8601Date(fixture.kickoffTime)
                if fantasyFixtureMatchesMatch(
                    fixture,
                    homeTeamID: homeTeamID,
                    awayTeamID: awayTeamID,
                    fixtureKickoff: fixtureKickoff,
                    matchKickoff: match.dateTime
                ), let fixtureKickoff, let matchKickoff = match.dateTime {
                    exactMatches.append((record, fixture, abs(fixtureKickoff.timeIntervalSince(matchKickoff))))
                } else if teamFixtures.count == 1,
                          match.dateTime == nil || fixture.kickoffTime == nil {
                    missingKickoffMatches.append((record, fixture))
                }
            }
        }

        if let exactMatch = exactMatches.min(by: { $0.2 < $1.2 }) {
            return (exactMatch.0, exactMatch.1)
        }
        guard missingKickoffMatches.count == 1, let match = missingKickoffMatches.first else {
            return nil
        }
        return (match.0, match.1)
    }

    private func prepareHistoricalMatchContext(
        record: FantasyMatchHistoryRecord,
        fixture: FantasyFixture,
        match: Match
    ) async {
        guard !Task.isCancelled,
              loadedHistoryEntryID == record.managerEntryID,
              historicalMatchRecordsByKey[record.storageKey]?.savedAt == record.savedAt else {
            return
        }
        if preparedHistoricalRecordDates[match.id] == record.savedAt,
           preparedHistoricalMatchContexts[match.id] != nil {
            return
        }
        let squad = await buildSquadDisplayData(
            gameweek: record.gameweek,
            picksResponse: record.picksResponse,
            liveResponse: record.liveResponse,
            fixtures: record.fixtures,
            seasonFixtures: record.fixtures,
            bootstrap: record.bootstrap
        )
        guard !Task.isCancelled,
              loadedHistoryEntryID == record.managerEntryID,
              historicalMatchRecordsByKey[record.storageKey]?.savedAt == record.savedAt else {
            return
        }
        preparedHistoricalMatchContexts[match.id] = makeMatchFixtureContext(
            squad: squad,
            gameweek: record.gameweek,
            liveResponse: record.liveResponse,
            fixtures: record.fixtures,
            fixture: fixture,
            bootstrap: record.bootstrap,
            match: match
        )
        preparedHistoricalRecordDates[match.id] = record.savedAt
        matchHistoryRevision += 1
    }

    @discardableResult
    private func persistHistoricalSnapshot(
        managerEntryID: Int,
        snapshot: FantasySquadSnapshot,
        bootstrap: FantasyBootstrapLookup
    ) async -> FantasyMatchHistoryRecord {
        await loadPersistedMatchHistoryIfNeeded(managerEntryID: managerEntryID)
        let proposedRecord = FantasyMatchHistoryRecord(
            managerEntryID: managerEntryID,
            gameweek: snapshot.gameweek,
            picksResponse: snapshot.picksResponse,
            liveResponse: snapshot.liveResponse,
            fixtures: snapshot.fixtures,
            bootstrap: bootstrap
        )
        let storedRecord = await FantasyMatchHistoryStore.shared.save(proposedRecord)
        guard loadedHistoryEntryID == managerEntryID else { return storedRecord }
        historicalMatchRecordsByKey[storedRecord.storageKey] = storedRecord
        matchHistoryRevision += 1
        return storedRecord
    }

    func refresh(
        managerEntryID: String,
        apiBaseURL: String,
        rivalManagers: [FantasyRivalManager],
        trackedLeagues: [FantasyTrackedLeague]
    ) async {
        let signpost = PerformanceSignposter.fantasy.beginInterval("FantasyRefresh")
        defer { PerformanceSignposter.fantasy.endInterval("FantasyRefresh", signpost) }

        let refreshStartedAt = Date()
        let trimmedManagerID = managerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let entryID = Int(trimmedManagerID), entryID > 0 else {
            shouldAutomaticallyRetry = false
            errorMessage = "Stored manager ID is invalid. Please relink your Fantasy account."
            return
        }

        guard let baseURL = URL(string: apiBaseURL) else {
            shouldAutomaticallyRetry = false
            errorMessage = "Invalid API base URL in preferences."
            return
        }

        guard !isLoading, !isRefreshing else {
            logPerf("refresh_skipped entry_id=\(entryID) reason=already_refreshing")
            return
        }

        let hadExistingData = data != nil
        if hadExistingData {
            isRefreshing = true
        } else {
            isLoading = true
        }
        requiresAuthentication = false

        defer {
            isLoading = false
            isRefreshing = false
        }

        await loadPersistedMatchHistoryIfNeeded(managerEntryID: entryID)

        do {
            cancelBackgroundRefreshWork()
            configuredRivals = deduplicatedRivals(rivalManagers: rivalManagers, excludingEntryID: entryID)
            let serverClient = APIClient(baseURL: baseURL)
            logPerf("refresh_start entry_id=\(entryID) rivals=\(rivalManagers.count) leagues=\(trackedLeagues.count)")

            let bootstrapBaseURLKey = baseURL.absoluteString
            async let bootstrapLookupTask = fetchBootstrapLookup(
                serverClient: serverClient,
                baseURLKey: bootstrapBaseURLKey
            )
            async let seasonFixturesTask = fetchSeasonFixtures()
            async let seasonActiveTask: Void = refreshSeasonActiveIfNeeded(serverClient: serverClient)
            let currentTeamResult = try await timed("current_team entry_id=\(entryID)") {
                try await fantasyAuthenticatedClient.fetchCurrentTeam(entryID: entryID)
            }
            let activeEntryID = currentTeamResult.entryID
            async let myProfileTask = fetchMyProfile(entryID: activeEntryID)

            let (bootstrapLookup, fetchedMyProfile, seasonFixtures, _) = try await (
                bootstrapLookupTask,
                myProfileTask,
                seasonFixturesTask,
                seasonActiveTask
            )

            if let gw = bootstrapLookup.events.first(where: { event in
                guard let time = event.deadlineTime, let date = ISO8601DateFormatter().date(from: time) else { return false }
                return date > Date()
            })?.id, let team = currentTeamResult.scout?.team(for: gw, prices: Dictionary(uniqueKeysWithValues: bootstrapLookup.elements.compactMap { element in element.nowCost.map { (element.id, $0) } })) {
                Task { await FantasyPreferenceSync.shared.publishScout(manager: activeEntryID, gameweek: gw, team: team) }
            }
            let published = FantasyTeamGameweekResolver.publishedWeek(bootstrapLookup.events)
            let next = bootstrapLookup.events.first { $0.id == (published?.id ?? 0) + 1 }
            let completed = published.map { week in
                week.dataChecked == true || FantasyTeamGameweekResolver.pitchRollover(
                    after: seasonFixtures.filter { $0.event == week.id }
                ) != nil
            } ?? false
            let currentTeamGameweek = (completed ? next : nil) ?? published
                ?? resolvedCurrentTeamGameweek(events: bootstrapLookup.events)
            let usePublished = published?.id == currentTeamGameweek.id ||
                FantasyTeamGameweekResolver.isLiveScoringGameweek(currentTeamGameweek)
            self.myProfile = fantasyStableEntryProfile(
                existing: self.myProfile,
                candidate: fetchedMyProfile,
                gameweekDataChecked: currentTeamGameweek.dataChecked == true
            )
            let resolvedMyProfile = self.myProfile
            let currentSnapshot: FantasySquadSnapshot
            if usePublished {
                currentSnapshot = try await fetchSquadSnapshot(
                    entryID: activeEntryID,
                    gameweek: currentTeamGameweek,
                    labelPrefix: "current"
                )
            } else {
                currentSnapshot = FantasySquadSnapshot(
                    gameweek: currentTeamGameweek,
                    picksResponse: currentTeamResult.team.asPicksResponse(
                        eventID: currentTeamGameweek.id,
                        activeChip: currentTeamResult.scout?.team(for: currentTeamGameweek.id)?.active
                    ),
                    liveResponse: FantasyEventLiveResponse(elements: []),
                    fixtures: seasonFixtures.filter { $0.event == currentTeamGameweek.id }
                )
            }
            let mergedSeasonFixtures = Self.mergingFixtures(
                currentSnapshot.fixtures,
                into: seasonFixtures
            )
            data = await buildSquadDisplayData(
                gameweek: currentTeamGameweek,
                picksResponse: currentSnapshot.picksResponse,
                liveResponse: currentSnapshot.liveResponse,
                fixtures: currentSnapshot.fixtures,
                seasonFixtures: mergedSeasonFixtures,
                bootstrap: bootstrapLookup
            )
            privatePitchDeadline = usePublished ? nil : currentTeamGameweek.deadlineTime.flatMap { ISO8601DateFormatter().date(from: $0) }
            currentSquadSnapshot = currentSnapshot
            currentSquadBootstrap = bootstrapLookup
            currentSquadSeasonFixtures = mergedSeasonFixtures
            if usePublished {
                prepareRivalScores(
                    accountID: activeEntryID,
                    gameweekID: currentTeamGameweek.id,
                    rivals: deduplicatedRivals(rivalManagers: rivalManagers, excludingEntryID: activeEntryID)
                )
            }
            await persistHistoricalSnapshot(
                managerEntryID: activeEntryID,
                snapshot: currentSnapshot,
                bootstrap: bootstrapLookup
            )
            rebuildMatchRowContext()
            detailedExpectedPointsTask?.cancel()
            detailedExpectedPointsTask = Task(priority: .utility) { [weak self] in
                guard let self else { return }
                await self.populateDetailedExpectedPoints(
                    gameweekID: currentTeamGameweek.id,
                    apiBaseURL: apiBaseURL
                )
            }

            let previousSnapshot: FantasySquadSnapshot?
            if let previousGameweek = bootstrapLookup.events.first(where: { $0.id == currentTeamGameweek.id - 1 }) {
                do {
                    let snapshot = try await fetchSquadSnapshot(
                        entryID: activeEntryID,
                        gameweek: previousGameweek,
                        labelPrefix: "previous"
                    )
                    previousTeamData = await buildSquadDisplayData(
                        gameweek: snapshot.gameweek,
                        picksResponse: snapshot.picksResponse,
                        liveResponse: snapshot.liveResponse,
                        fixtures: snapshot.fixtures,
                        seasonFixtures: mergedSeasonFixtures,
                        bootstrap: bootstrapLookup
                    )
                    await persistHistoricalSnapshot(
                        managerEntryID: activeEntryID,
                        snapshot: snapshot,
                        bootstrap: bootstrapLookup
                    )
                    previousSnapshot = snapshot
                } catch {
                    logPerf("previous_team_unavailable error=\"\(error.localizedDescription)\"")
                    previousTeamData = nil
                    previousSnapshot = nil
                }
            } else {
                previousTeamData = nil
                previousSnapshot = nil
            }
            previousSquadSnapshot = previousSnapshot
            pitchRevision += 1

            let normalizedRivals = deduplicatedRivals(
                rivalManagers: rivalManagers,
                excludingEntryID: activeEntryID
            )
            let shouldUseCurrentRivalStandings = usePublished
            let rivalStandingsSnapshot = shouldUseCurrentRivalStandings
                ? currentSnapshot
                : previousSnapshot
            configuredRivals = normalizedRivals
            if normalizedRivals.isEmpty {
                rivalSquads = []
                rivalScoreSnapshots = [:]
                staleRivalEntryIDs = []
            } else if let rivalStandingsSnapshot {
                prepareRivalScores(accountID: activeEntryID, gameweekID: rivalStandingsSnapshot.gameweek.id, rivals: normalizedRivals)
                let refreshToken = UUID()
                rivalRefreshToken = refreshToken
                rivalRefreshTask = Task(priority: .utility) { [weak self] in
                    guard let self else { return }
                    await self.refreshRivalScores(
                        rivals: normalizedRivals,
                        gameweek: rivalStandingsSnapshot.gameweek,
                        liveResponse: rivalStandingsSnapshot.liveResponse,
                        fixtures: rivalStandingsSnapshot.fixtures,
                        seasonFixtures: mergedSeasonFixtures,
                        bootstrapLookup: bootstrapLookup
                    )
                    guard self.rivalRefreshToken == refreshToken else { return }
                    self.rivalRefreshTask = nil
                    self.logPerf("rivals_complete count=\(self.rivalSquads.count)")
                    await self.populateRivalExpectedPoints(
                        apiBaseURL: apiBaseURL,
                        refreshToken: refreshToken
                    )
                }
            } else {
                staleRivalEntryIDs.formUnion(normalizedRivals.map(\.entryID))
            }

            let normalizedTrackedLeagues = deduplicatedTrackedLeagues(trackedLeagues: trackedLeagues)
            if normalizedTrackedLeagues.isEmpty {
                trackedLeagueStandings = []
            } else {
                let refreshToken = UUID()
                leagueRefreshToken = refreshToken
                leagueRefreshTask = Task(priority: .utility) { [weak self] in
                    guard let self else { return }
                    let refreshedLeagues = await self.fetchTrackedLeagueStandings(
                        trackedLeagues: normalizedTrackedLeagues,
                        managerEntryID: activeEntryID,
                        managerProfile: resolvedMyProfile
                    )
                    guard self.leagueRefreshToken == refreshToken else { return }
                    self.trackedLeagueStandings = refreshedLeagues
                    self.logPerf("leagues_complete count=\(refreshedLeagues.count)")
                }
            }
            lastUpdated = Date()
            shouldAutomaticallyRetry = !normalizedRivals.isEmpty && rivalStandingsSnapshot == nil
            errorMessage = nil
            requiresAuthentication = false
            authenticatedEntryID = activeEntryID
            let totalDurationMs = Date().timeIntervalSince(refreshStartedAt) * 1000
            logPerf("refresh_complete entry_id=\(activeEntryID) rivals_loaded=\(rivalSquads.count) duration_ms=\(Int(totalDurationMs))")
        } catch {
            if Self.isCancellationError(error) {
                logPerf("refresh_cancelled entry_id=\(entryID)")
                return
            }
            let totalDurationMs = Date().timeIntervalSince(refreshStartedAt) * 1000
            logPerf("refresh_failed entry_id=\(entryID) duration_ms=\(Int(totalDurationMs)) error=\"\(error.localizedDescription)\"")
            if let fantasyError = error as? FantasyPublicAPIError,
               case .authenticationRequired = fantasyError {
                requiresAuthentication = true
            }
            staleRivalEntryIDs.formUnion(configuredRivals.map(\.entryID))
            serviceStatus = FantasyServiceStatus(error: error)
            shouldAutomaticallyRetry = fantasyLoadFailureShouldAutomaticallyRetry(error)
            errorMessage = fantasyUserFriendlyLoadErrorMessage(for: error)
        }
    }

    func validateRivalEntryID(_ rawEntryID: String) async throws -> FantasyEntryProfile {
        let trimmed = rawEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw RivalValidationError.empty
        }
        guard trimmed.allSatisfy(\.isNumber) else {
            throw RivalValidationError.nonNumeric
        }
        guard let entryID = Int(trimmed), entryID > 0 else {
            throw RivalValidationError.invalidNumber
        }
        return try await fantasyPublicClient.fetchEntryProfile(entryID: entryID)
    }

    func validateLeagueID(_ rawLeagueID: String, managerEntryID: String) async throws -> FantasyTrackedLeagueStanding {
        let trimmedLeagueID = rawLeagueID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLeagueID.isEmpty else {
            throw LeagueValidationError.empty
        }
        guard trimmedLeagueID.allSatisfy(\.isNumber) else {
            throw LeagueValidationError.nonNumeric
        }
        guard let leagueID = Int(trimmedLeagueID), leagueID > 0 else {
            throw LeagueValidationError.invalidNumber
        }

        let trimmedManagerID = managerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let myEntryID = Int(trimmedManagerID), myEntryID > 0 else {
            throw LeagueValidationError.missingManager
        }

        return try await fetchLeagueStandingSnapshot(leagueID: leagueID, managerEntryID: myEntryID)
    }

    func prepareInitialSetup(managerEntryID: String) async throws -> FantasyInitialSetupPayload {
        let trimmedManagerID = managerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let entryID = Int(trimmedManagerID), entryID > 0 else {
            throw RivalValidationError.invalidNumber
        }

        let managerProfile = try await fantasyPublicClient.fetchEntryProfile(entryID: entryID)
        let trackedLeagues = deduplicatedTrackedLeagues(
            trackedLeagues: (managerProfile.leagues?.classic ?? []).map { FantasyTrackedLeague(leagueID: $0.id) }
        )
        let rivalCandidates = try await buildSetupRivalCandidates(
            managerEntryID: entryID,
            managerProfile: managerProfile
        )

        return FantasyInitialSetupPayload(
            managerProfile: managerProfile,
            trackedLeagues: trackedLeagues,
            rivalCandidates: rivalCandidates
        )
    }

    func loadLeagueStandingDetails(
        leagueID: Int,
        managerEntryID: String
    ) async throws -> FantasyTrackedLeagueStanding {
        let trimmedManagerID = managerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let entryID = Int(trimmedManagerID), entryID > 0 else {
            throw LeagueValidationError.missingManager
        }
        return try await fetchLeagueStandingSnapshot(leagueID: leagueID, managerEntryID: entryID)
    }

    func loadLeagueMemberSquad(
        _ member: FantasyClassicLeagueStandingEntry
    ) async throws -> FantasyRivalSquad {
        if member.entry == authenticatedEntryID, let data {
            return FantasyRivalSquad(
                entryID: member.entry,
                teamName: member.entryName,
                managerName: member.playerName,
                clubBadgeSrc: myProfile?.clubBadgeSrc ?? member.clubBadgeSrc,
                squad: data,
                allGameweeksPoints: data.seasonTotalPoints
                    ?? myProfile?.summaryOverallPoints
                    ?? member.total,
                projectedGameweekPoints: currentSquadProjectedGameweekPoints,
                expectedPointsSection: nil,
                isExpectedPointsLoading: false
            )
        }

        guard let bootstrap = currentSquadBootstrap,
              let gameweek = FantasyTeamGameweekResolver.latestPublicTeamGameweek(
                from: bootstrap.events
              ) else {
            throw FantasyLeagueMemberSquadError.noPublicGameweek
        }

        async let profileTask = fetchMyProfile(entryID: member.entry)
        let snapshot: FantasySquadSnapshot
        if let currentSnapshot = currentSquadSnapshot,
           currentSnapshot.gameweek.id == gameweek.id {
            let picks = try await timed(
                "league_member_picks entry_id=\(member.entry) event_id=\(gameweek.id)"
            ) {
                try await fantasyPublicClient.fetchPicks(
                    entryID: member.entry,
                    eventID: gameweek.id
                )
            }
            snapshot = FantasySquadSnapshot(
                gameweek: gameweek,
                picksResponse: picks,
                liveResponse: currentSnapshot.liveResponse,
                fixtures: currentSnapshot.fixtures
            )
        } else {
            snapshot = try await fetchSquadSnapshot(
                entryID: member.entry,
                gameweek: gameweek,
                labelPrefix: "league_member"
            )
        }

        let squad = await buildSquadDisplayData(
            gameweek: snapshot.gameweek,
            picksResponse: snapshot.picksResponse,
            liveResponse: snapshot.liveResponse,
            fixtures: snapshot.fixtures,
            seasonFixtures: currentSquadSeasonFixtures,
            bootstrap: bootstrap
        )
        let profile = await profileTask

        return FantasyRivalSquad(
            entryID: member.entry,
            teamName: member.entryName,
            managerName: member.playerName,
            clubBadgeSrc: profile?.clubBadgeSrc ?? member.clubBadgeSrc,
            squad: squad,
            allGameweeksPoints: squad.seasonTotalPoints
                ?? profile?.summaryOverallPoints
                ?? member.total,
            projectedGameweekPoints: nil,
            expectedPointsSection: nil,
            isExpectedPointsLoading: false
        )
    }

    func loadPlayerDetails(
        elementID: Int,
        gameweekID: Int,
        apiBaseURL: String
    ) async throws -> FantasyPlayerDetailsData {
        let cachedDetailsBootstrap = cachedPlayerDetailsBootstrap ?? currentSquadBootstrap ?? cachedBootstrapLookup
        let cachedHasAvailabilityIssue = fantasyPlayerHasAvailabilityIssue(
            elementID: elementID,
            in: cachedDetailsBootstrap
        )
        let cachedTeamName = cachedHasAvailabilityIssue
            ? fantasyTeamName(for: elementID, in: cachedDetailsBootstrap)
            : nil
        async let bootstrapLookupTask = fetchPlayerDetailsBootstrapLookup(apiBaseURL: apiBaseURL)
        async let elementSummaryTask = timed("element_summary element_id=\(elementID)") {
            try await fantasyPublicClient.fetchElementSummary(elementID: elementID)
        }
        async let cachedExpectedReturnTask = fetchFantasyPlayerInjuryExpectedReturn(
            elementID: elementID,
            teamName: cachedTeamName,
            apiBaseURL: apiBaseURL
        )

        let (bootstrapLookup, elementSummary) = try await (bootstrapLookupTask, elementSummaryTask)
        let cachedExpectedReturn = await cachedExpectedReturnTask
        let resolvedTeamName = fantasyTeamName(for: elementID, in: bootstrapLookup)
        let resolvedHasAvailabilityIssue = fantasyPlayerHasAvailabilityIssue(
            elementID: elementID,
            in: bootstrapLookup
        )
        let injuryExpectedReturn: String?
        if !resolvedHasAvailabilityIssue {
            injuryExpectedReturn = nil
        } else if let cachedTeamName,
           let resolvedTeamName,
           !fantasyTeamLookupKeys(cachedTeamName).isDisjoint(
                with: fantasyTeamLookupKeys(resolvedTeamName)
           ) {
            injuryExpectedReturn = cachedExpectedReturn
        } else if cachedTeamName != nil, resolvedTeamName == nil {
            injuryExpectedReturn = cachedExpectedReturn
        } else {
            injuryExpectedReturn = await fetchFantasyPlayerInjuryExpectedReturn(
                elementID: elementID,
                teamName: resolvedTeamName,
                apiBaseURL: apiBaseURL
            )
        }
        return try FantasyPlayerDetailsBuilder.build(
            elementID: elementID,
            gameweekID: gameweekID,
            bootstrap: bootstrapLookup,
            summary: elementSummary,
            injuryExpectedReturn: injuryExpectedReturn
        )
    }

    private func fantasyTeamName(
        for elementID: Int,
        in bootstrap: FantasyBootstrapLookup?
    ) -> String? {
        guard let bootstrap,
              let teamID = bootstrap.elements.first(where: { $0.id == elementID })?.team else {
            return nil
        }
        return bootstrap.teams.first(where: { $0.id == teamID })?.name
    }

    private func fantasyPlayerHasAvailabilityIssue(
        elementID: Int,
        in bootstrap: FantasyBootstrapLookup?
    ) -> Bool {
        guard let element = bootstrap?.elements.first(where: { $0.id == elementID }) else {
            return false
        }
        let status = (element.status ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let chance = element.chanceOfPlayingNextRound ?? element.chanceOfPlayingThisRound
        return status == "i" || status == "d" || (chance ?? 100) < 100
    }

    private func fetchFantasyPlayerInjuryExpectedReturn(
        elementID: Int,
        teamName: String?,
        apiBaseURL: String
    ) async -> String? {
        guard let teamName,
              let baseURL = URL(string: apiBaseURL) else {
            return nil
        }

        do {
            let client = APIClient(baseURL: baseURL)
            let catalog = try await client.fetchTeamCatalog(query: teamName, limit: 20)
            guard let bsdTeamID = FantasyPlayerAvailabilityResolver.bsdTeamID(
                forFPLTeamName: teamName,
                in: catalog
            ) else {
                return nil
            }
            let squad = try await client.fetchTeamSquad(teamId: bsdTeamID)
            return FantasyPlayerAvailabilityResolver.injuryExpectedReturn(
                forElementID: elementID,
                in: squad
            )
        } catch {
            logPerf(
                "player_injury_expected_return_failed element_id=\(elementID) error=\"\(error.localizedDescription)\""
            )
            return nil
        }
    }

    private func populateDetailedExpectedPoints(
        gameweekID: Int,
        apiBaseURL: String
    ) async {
        guard let squad = data else { return }
        let playerIDs = squad.allPlayers
            .filter(\.hasRemainingFixtureThisGameweek)
            .map(\.elementID)

        guard !playerIDs.isEmpty else { return }

        var expectedPointsByElementID: [Int: Double] = [:]
        for elementID in playerIDs {
            guard !Task.isCancelled else { return }
            do {
                let details = try await loadPlayerDetails(
                    elementID: elementID,
                    gameweekID: gameweekID,
                    apiBaseURL: apiBaseURL
                )
                guard let fixtureIndex = details.upcomingFixtures.firstIndex(where: {
                    !$0.isBlank && $0.gameweek == gameweekID
                }) else {
                    continue
                }
                let fixture = details.upcomingFixtures[fixtureIndex]
                expectedPointsByElementID[elementID] = FantasyExpectedPointsEstimator.estimate(
                    details: details,
                    fixture: fixture,
                    fixtureIndex: fixtureIndex
                )
            } catch {
                logPerf("pitch_expected_points_unavailable element_id=\(elementID)")
            }
        }

        guard !Task.isCancelled,
              !expectedPointsByElementID.isEmpty,
              data?.gameweekID == squad.gameweekID else {
            return
        }
        data = squad.applyingExpectedPoints(expectedPointsByElementID)
        rebuildMatchRowContext()
    }

    func fetchTransferRecommendations(
        elementID: Int,
        gameweekID: Int,
        apiBaseURL: String
    ) async throws -> FantasyTransferRecommendationsResponse {
        guard let baseURL = URL(string: apiBaseURL) else {
            throw FantasyPublicAPIError.invalidURL
        }

        let cacheKey = "\(baseURL.absoluteString)|\(gameweekID)|\(elementID)"
        let now = Date()
        if let cached = cachedTransferRecommendations[cacheKey],
           now.timeIntervalSince(cached.fetchedAt) < transferRecommendationsCacheTTL {
            let age = Int(now.timeIntervalSince(cached.fetchedAt))
            logPerf("transfer_recommendations_cache_hit element_id=\(elementID) gameweek_id=\(gameweekID) age_s=\(age)")
            return cached.payload
        }

        let serverClient = APIClient(baseURL: baseURL)
        let response = try await timed("transfer_recommendations element_id=\(elementID)") {
            try await serverClient.fetchFantasyTransferRecommendations(elementID: elementID)
        }
        cachedTransferRecommendations[cacheKey] = (payload: response, fetchedAt: now)
        return response
    }

    func fetchAssistantManager(
        entryID: Int,
        apiBaseURL: String,
        forceRefresh: Bool = false
    ) async throws -> FantasyAssistantManagerResponse {
        let response = try await loadAssistantManagerResponse(
            entryID: entryID,
            apiBaseURL: apiBaseURL,
            forceRefresh: forceRefresh
        )
        if isFreshAssistantManagerResponse(response) {
            rebuildMatchRowContext()
        }
        return response
    }

    private func loadAssistantManagerResponse(
        entryID: Int,
        apiBaseURL: String,
        forceRefresh: Bool = false
    ) async throws -> FantasyAssistantManagerResponse {
        guard let baseURL = URL(string: apiBaseURL) else {
            throw FantasyPublicAPIError.invalidURL
        }

        let cacheKey = "\(baseURL.absoluteString)|assistant|\(entryID)"
        let now = Date()
        if !forceRefresh,
           let cached = cachedAssistantManagerResponses[cacheKey],
           now.timeIntervalSince(cached.fetchedAt) < assistantManagerCacheTTL {
            let age = Int(now.timeIntervalSince(cached.fetchedAt))
            logPerf("assistant_manager_cache_hit entry_id=\(entryID) age_s=\(age)")
            return cached.payload
        }

        let serverClient = APIClient(baseURL: baseURL)
        let response = try await timed("assistant_manager entry_id=\(entryID)") {
            try await serverClient.fetchFantasyAssistantManager(entryID: entryID)
        }
        if isFreshAssistantManagerResponse(response) {
            cachedAssistantManagerResponses[cacheKey] = (payload: response, fetchedAt: now)
        } else {
            cachedAssistantManagerResponses.removeValue(forKey: cacheKey)
        }
        return response
    }

    private func syncAssistantManagerResponse(
        entryID: Int,
        apiBaseURL: String
    ) async throws -> FantasyAssistantManagerResponse {
        guard let baseURL = URL(string: apiBaseURL) else {
            throw FantasyPublicAPIError.invalidURL
        }

        let cacheKey = "\(baseURL.absoluteString)|assistant|\(entryID)"
        let serverClient = APIClient(baseURL: baseURL)
        let response = try await timed("assistant_manager_sync entry_id=\(entryID)") {
            try await serverClient.syncFantasyAssistantManager(entryID: entryID)
        }
        if isFreshAssistantManagerResponse(response) {
            cachedAssistantManagerResponses[cacheKey] = (payload: response, fetchedAt: Date())
        } else {
            cachedAssistantManagerResponses.removeValue(forKey: cacheKey)
        }
        return response
    }

    func prewarmAssistantManagerCache(
        entryID: Int,
        apiBaseURL: String,
        force: Bool = false
    ) async {
        guard let baseURL = URL(string: apiBaseURL) else { return }

        let cacheKey = "\(baseURL.absoluteString)|assistant|\(entryID)"
        let now = Date()
        if !force,
           let startedAt = assistantManagerSyncStartedAtByKey[cacheKey],
           now.timeIntervalSince(startedAt) < assistantManagerSyncCooldown {
            return
        }

        assistantManagerSyncStartedAtByKey[cacheKey] = now
        let serverClient = APIClient(baseURL: baseURL)

        do {
            var response = try await timed("assistant_manager_sync entry_id=\(entryID)") {
                try await serverClient.syncFantasyAssistantManager(entryID: entryID)
            }

            // A sync can legitimately return while the server is still warming its
            // in-memory prediction cache. Poll the read endpoint briefly so the
            // current-team summary resolves instead of leaving its xP spinner up
            // until the next manual refresh.
            for _ in 0..<5 where !isFreshAssistantManagerResponse(response) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                response = try await timed("assistant_manager_poll entry_id=\(entryID)") {
                    try await serverClient.fetchFantasyAssistantManager(entryID: entryID)
                }
            }

            if isFreshAssistantManagerResponse(response) {
                cachedAssistantManagerResponses[cacheKey] = (payload: response, fetchedAt: Date())
                rebuildMatchRowContext()
            } else {
                cachedAssistantManagerResponses.removeValue(forKey: cacheKey)
            }
        } catch {
            logPerf("assistant_manager_sync_failed entry_id=\(entryID) error=\"\(error.localizedDescription)\"")
        }
    }

    private func fetchPlayerDetailsBootstrapLookup(apiBaseURL: String) async throws -> FantasyBootstrapLookup {
        let now = Date()
        if let cachedPlayerDetailsBootstrap,
           let cachedPlayerDetailsBootstrapFetchedAt,
           now.timeIntervalSince(cachedPlayerDetailsBootstrapFetchedAt) < playerDetailsBootstrapCacheTTL {
            let age = Int(now.timeIntervalSince(cachedPlayerDetailsBootstrapFetchedAt))
            logPerf("bootstrap_static_details_cache_hit age_s=\(age)")
            return cachedPlayerDetailsBootstrap
        }

        do {
            let fullBootstrap = try await timed("bootstrap_static_details_fetch") {
                try await fantasyPublicClient.fetchBootstrapStatic()
            }
            cachedPlayerDetailsBootstrap = fullBootstrap
            cachedPlayerDetailsBootstrapFetchedAt = now
            return fullBootstrap
        } catch {
            logPerf("bootstrap_static_details_fetch_failed fallback=server_lookup error=\"\(error.localizedDescription)\"")
            guard let baseURL = URL(string: apiBaseURL) else {
                throw FantasyPublicAPIError.invalidURL
            }
            let serverClient = APIClient(baseURL: baseURL)
            let bootstrapBaseURLKey = baseURL.absoluteString
            return try await fetchBootstrapLookup(
                serverClient: serverClient,
                baseURLKey: bootstrapBaseURLKey
            )
        }
    }

    func ownTeamPickedPlayer(elementID: Int, gameweekID: Int, entryID: Int) -> Bool? {
        if authenticatedEntryID == entryID,
           let squad = [data, previousTeamData].compactMap({ $0 }).first(where: { $0.gameweekID == gameweekID }) {
            return squad.allPlayers.contains { $0.elementID == elementID }
        }
        let key = "\(entryID)|\(activeFantasySeasonKey)|\(gameweekID)"
        return historicalMatchRecordsByKey[key]?.picksResponse.picks.contains { $0.element == elementID }
    }

    func rivalsPickingPlayer(
        elementID: Int, gameweekID: Int, historicalPicks: [Int: Set<Int>]
    ) -> (owners: [FantasyRivalManager], incomplete: Bool) {
        var selections = historicalPicks.mapValues { $0.contains(elementID) }
        for rival in rivalSquads where rival.squad.gameweekID == gameweekID {
            selections[rival.entryID] = rival.squad.allPlayers.contains { $0.elementID == elementID }
        }
        return (
            configuredRivals.filter { selections[$0.entryID] == true },
            configuredRivals.contains { selections[$0.entryID] == nil }
        )
    }

    func publishedPlayerPicks(entryID: Int, gameweekID: Int) async throws -> Set<Int> {
        let picks = try await fantasyPublicClient.fetchPicks(entryID: entryID, eventID: gameweekID)
        return Set(picks.picks.map(\.element))
    }

    private func deduplicatedRivals(
        rivalManagers: [FantasyRivalManager],
        excludingEntryID: Int
    ) -> [FantasyRivalManager] {
        var seen = Set<Int>()
        var result: [FantasyRivalManager] = []

        for rival in rivalManagers {
            guard rival.entryID > 0 else { continue }
            guard rival.entryID != excludingEntryID else { continue }
            guard !seen.contains(rival.entryID) else { continue }
            seen.insert(rival.entryID)
            result.append(rival)
        }

        return result
    }

    private func deduplicatedTrackedLeagues(trackedLeagues: [FantasyTrackedLeague]) -> [FantasyTrackedLeague] {
        var seen = Set<Int>()
        var result: [FantasyTrackedLeague] = []

        for trackedLeague in trackedLeagues {
            guard trackedLeague.leagueID > 0 else { continue }
            guard !seen.contains(trackedLeague.leagueID) else { continue }
            seen.insert(trackedLeague.leagueID)
            result.append(trackedLeague)
        }

        return result
    }

    private func resolvedCurrentTeamGameweek(events: [FantasyGameweek]) -> FantasyGameweek {
        if let resolved = FantasyTeamGameweekResolver.currentTeamGameweek(from: events) {
            return resolved
        }

        return FantasyGameweek(
            id: 1,
            name: "Gameweek 1",
            isCurrent: false,
            isNext: true,
            finished: false,
            deadlineTime: nil
        )
    }

    private func fetchSquadSnapshot(
        entryID: Int,
        gameweek: FantasyGameweek,
        labelPrefix: String
    ) async throws -> FantasySquadSnapshot {
        async let picksTask = timed("\(labelPrefix)_picks entry_id=\(entryID) event_id=\(gameweek.id)") {
            try await fantasyPublicClient.fetchPicks(
                entryID: entryID,
                eventID: gameweek.id
            )
        }
        async let liveTask = timed("\(labelPrefix)_live event_id=\(gameweek.id)") {
            try await fantasyPublicClient.fetchEventLive(eventID: gameweek.id)
        }
        async let fixturesTask = timed("\(labelPrefix)_fixtures event_id=\(gameweek.id)") {
            try await fantasyPublicClient.fetchEventFixtures(eventID: gameweek.id)
        }

        let (picksResponse, liveResponse, fixtures) = try await (
            picksTask,
            liveTask,
            fixturesTask
        )
        return FantasySquadSnapshot(
            gameweek: gameweek,
            picksResponse: picksResponse,
            liveResponse: liveResponse,
            fixtures: fixtures
        )
    }

    func prepareRivalScores(accountID: Int, gameweekID: Int, rivals: [FantasyRivalManager]) {
        configuredRivals = rivals
        rivalScoreGameweekID = gameweekID
        let key = FantasyRivalScoreSnapshot.storageKey(
            accountID: accountID, season: activeFantasySeasonKey, gameweekID: gameweekID
        )
        if rivalScoreStorageKey != key {
            rivalScoreStorageKey = key
            rivalSquads = []
            rivalScoreSnapshots = rivalScoreDefaults.data(forKey: key)
                .flatMap { try? JSONDecoder().decode([Int: FantasyRivalScoreSnapshot].self, from: $0) } ?? [:]
            staleRivalEntryIDs = Set(rivalScoreSnapshots.keys)
        }
        let ids = Set(configuredRivals.map(\.entryID))
        rivalSquads.removeAll { !ids.contains($0.entryID) || $0.squad.gameweekID != gameweekID }
        rivalScoreSnapshots = rivalScoreSnapshots.filter { ids.contains($0.key) }
        staleRivalEntryIDs.formIntersection(ids)
    }

    func refreshRivalScores(
        rivals: [FantasyRivalManager],
        gameweek: FantasyGameweek,
        liveResponse: FantasyEventLiveResponse,
        fixtures: [FantasyFixture],
        seasonFixtures: [FantasyFixture],
        bootstrapLookup: FantasyBootstrapLookup
    ) async {
        let refreshToken = rivalRefreshToken
        guard !Task.isCancelled else { return }
        let signpost = PerformanceSignposter.fantasy.beginInterval("FantasyFetchRivalSquads")
        defer { PerformanceSignposter.fantasy.endInterval("FantasyFetchRivalSquads", signpost) }
        let publicClient = fantasyPublicClient
        loadingRivalEntryIDs = Set(rivals.map(\.entryID))
        // Picks contain season totals. Badge/profile enrichment must not delay scores.
        await withTaskGroup(of: (Int, FantasyPicksResponse?, String?).self) { group in
            var nextIndex = 0
            func enqueue(_ index: Int) {
                let entryID = rivals[index].entryID
                group.addTask {
                    do {
                        let picks = try await publicClient.fetchPicks(entryID: entryID, eventID: gameweek.id)
                        return (entryID, picks, nil)
                    } catch {
                        return (entryID, nil, error.localizedDescription)
                    }
                }
            }
            for index in 0..<min(3, rivals.count) {
                enqueue(index)
                nextIndex += 1
            }
            while let (entryID, picks, failure) = await group.next() {
                guard !Task.isCancelled, rivalRefreshToken == refreshToken else {
                    group.cancelAll()
                    break
                }
                if let picks, let rival = rivals.first(where: { $0.entryID == entryID }) {
                    let squad = await buildSquadDisplayData(
                        gameweek: gameweek, picksResponse: picks, liveResponse: liveResponse,
                        fixtures: fixtures, seasonFixtures: seasonFixtures, bootstrap: bootstrapLookup
                    )
                    guard !Task.isCancelled, rivalRefreshToken == refreshToken else {
                        group.cancelAll()
                        break
                    }
                    let existing = rivalSquads.first { $0.entryID == entryID }
                    let refreshed = FantasyRivalSquad(
                        entryID: entryID, teamName: rival.teamName, managerName: rival.managerDisplayName,
                        clubBadgeSrc: existing?.clubBadgeSrc ?? rival.clubBadgeSrc,
                        squad: squad,
                        allGameweeksPoints: squad.seasonTotalPoints ?? existing?.allGameweeksPoints ?? rival.overallPoints,
                        projectedGameweekPoints: existing?.projectedGameweekPoints,
                        expectedPointsSection: existing?.expectedPointsSection,
                        isExpectedPointsLoading: existing?.isExpectedPointsLoading ?? false
                    )
                    rivalSquads.removeAll { $0.entryID == entryID }
                    rivalSquads.append(refreshed)
                    rivalScoreSnapshots[entryID] = FantasyRivalScoreSnapshot(
                        currentPoints: refreshed.currentScore, seasonPoints: refreshed.allGameweeksPoints,
                        updatedAt: Date()
                    )
                    staleRivalEntryIDs.remove(entryID)
                    if let key = rivalScoreStorageKey,
                       let encoded = try? JSONEncoder().encode(rivalScoreSnapshots) {
                        rivalScoreDefaults.set(encoded, forKey: key)
                    }
                } else {
                    // A failed update never removes the last successful score.
                    staleRivalEntryIDs.insert(entryID)
                    logPerf("rival_score_unavailable entry_id=\(entryID) error=\(failure ?? "unknown")")
                }
                loadingRivalEntryIDs.remove(entryID)
                if nextIndex < rivals.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
        }
        if rivalRefreshToken == refreshToken {
            staleRivalEntryIDs.formUnion(loadingRivalEntryIDs)
            loadingRivalEntryIDs = []
        }
    }

    private func populateRivalExpectedPoints(
        apiBaseURL: String,
        refreshToken: UUID
    ) async {
        let rivalsSnapshot = rivalSquads

        for rival in rivalsSnapshot {
            if Task.isCancelled { return }
            guard rivalRefreshToken == refreshToken else { return }

            let response: FantasyAssistantManagerResponse?
            do {
                let loaded = try await loadAssistantManagerResponse(
                    entryID: rival.entryID,
                    apiBaseURL: apiBaseURL,
                    forceRefresh: false
                )
                if loaded.ready {
                    response = loaded
                } else {
                    let synced = try? await syncAssistantManagerResponse(
                        entryID: rival.entryID,
                        apiBaseURL: apiBaseURL
                    )
                    response = synced?.ready == true ? synced : nil
                }
            } catch {
                response = nil
            }

            if Task.isCancelled { return }
            guard rivalRefreshToken == refreshToken else { return }
            guard let index = rivalSquads.firstIndex(where: { $0.entryID == rival.entryID }) else { continue }

            let projectedGameweekPoints = response?.expectedPoints.map { section in
                rivalSquads[index].squad.projectedGameweekPoints(using: section)
            }
            let updated = FantasyRivalSquad(
                entryID: rivalSquads[index].entryID,
                teamName: rivalSquads[index].teamName,
                managerName: rivalSquads[index].managerName,
                clubBadgeSrc: rivalSquads[index].clubBadgeSrc,
                squad: rivalSquads[index].squad,
                allGameweeksPoints: rivalSquads[index].allGameweeksPoints,
                projectedGameweekPoints: projectedGameweekPoints,
                expectedPointsSection: response?.expectedPoints,
                isExpectedPointsLoading: projectedGameweekPoints == nil
            )
            rivalSquads[index] = updated
        }
    }

    private func fetchTrackedLeagueStandings(
        trackedLeagues: [FantasyTrackedLeague],
        managerEntryID: Int,
        managerProfile: FantasyEntryProfile?
    ) async -> [FantasyTrackedLeagueStanding] {
        let signpost = PerformanceSignposter.fantasy.beginInterval("FantasyFetchTrackedLeagues")
        defer { PerformanceSignposter.fantasy.endInterval("FantasyFetchTrackedLeagues", signpost) }

        var snapshots: [FantasyTrackedLeagueStanding] = []
        let leagueMetadataByID = Dictionary(
            uniqueKeysWithValues: (managerProfile?.leagues?.classic ?? []).map { ($0.id, $0) }
        )

        for trackedLeague in trackedLeagues {
            if Task.isCancelled { break }
            guard let leagueMetadata = leagueMetadataByID[trackedLeague.leagueID] else {
                continue
            }

            var standings: [FantasyClassicLeagueStandingEntry] = []
            if leagueMetadata.leagueType == "x" {
                do {
                    standings = try await fetchLeagueStandingWindow(
                        leagueID: leagueMetadata.id,
                        aroundRank: leagueMetadata.resolvedEntryRank,
                        pageWindowRadius: trackedLeaguePageWindowRadius
                    )
                } catch {
                    standings = []
                }
            }

            snapshots.append(
                trackedLeagueStanding(
                    from: leagueMetadata,
                    managerEntryID: managerEntryID,
                    standings: standings
                )
            )
        }

        return snapshots.sorted { lhs, rhs in
            if lhs.leagueName.localizedCaseInsensitiveCompare(rhs.leagueName) != .orderedSame {
                return lhs.leagueName.localizedCaseInsensitiveCompare(rhs.leagueName) == .orderedAscending
            }
            return lhs.leagueID < rhs.leagueID
        }
    }

    private func fetchLeagueStandingSnapshot(
        leagueID: Int,
        managerEntryID: Int
    ) async throws -> FantasyTrackedLeagueStanding {
        let response = try await fetchFullLeagueStandings(leagueID: leagueID)
        let myEntry = response.standings.results.first(where: { $0.entry == managerEntryID })
        return FantasyTrackedLeagueStanding(
            leagueID: response.league.id,
            leagueName: response.league.name,
            myEntryID: managerEntryID,
            myRank: myEntry?.rank,
            myLastRank: myEntry?.lastRank,
            myEventTotal: myEntry?.eventTotal,
            myOverallTotal: myEntry?.total,
            myEntryName: myEntry?.entryName,
            standings: response.standings.results,
            leagueType: nil,
            rankCount: response.standings.results.count
        )
    }

    private func trackedLeagueStanding(
        from league: FantasyEntryClassicLeague,
        managerEntryID: Int,
        standings: [FantasyClassicLeagueStandingEntry]
    ) -> FantasyTrackedLeagueStanding {
        let myStandingEntry = standings.first(where: { $0.entry == managerEntryID })
        return FantasyTrackedLeagueStanding(
            leagueID: league.id,
            leagueName: league.name,
            myEntryID: managerEntryID,
            myRank: myStandingEntry?.rank ?? league.resolvedEntryRank,
            myLastRank: myStandingEntry?.lastRank ?? league.resolvedEntryLastRank,
            myEventTotal: myStandingEntry?.eventTotal,
            myOverallTotal: myStandingEntry?.total ?? league.resolvedTotalPoints,
            myEntryName: myStandingEntry?.entryName,
            standings: standings,
            leagueType: league.leagueType,
            rankCount: league.rankCount
        )
    }

    private func buildSetupRivalCandidates(
        managerEntryID: Int,
        managerProfile: FantasyEntryProfile
    ) async throws -> [FantasySetupRivalCandidate] {
        let playerCreatedLeagues = (managerProfile.leagues?.classic ?? [])
            .filter { $0.leagueType == "x" }
        guard !playerCreatedLeagues.isEmpty else { return [] }

        var candidatesByEntryID: [Int: SetupRivalAccumulator] = [:]

        for league in playerCreatedLeagues {
            let standings: [FantasyClassicLeagueStandingEntry]
            do {
                standings = try await fetchLeagueStandingWindow(
                    leagueID: league.id,
                    aroundRank: league.resolvedEntryRank,
                    pageWindowRadius: setupRivalPageWindowRadius
                )
            } catch {
                continue
            }
            let managerRank = standings.first(where: { $0.entry == managerEntryID })?.rank
                ?? league.resolvedEntryRank
            for standing in standings {
                guard standing.entry != managerEntryID else { continue }
                let rankGap = {
                    guard let managerRank else { return Int.max }
                    return abs(standing.rank - managerRank)
                }()
                if let existing = candidatesByEntryID[standing.entry] {
                    candidatesByEntryID[standing.entry] = existing.merged(with: standing, rankGap: rankGap)
                } else {
                    candidatesByEntryID[standing.entry] = SetupRivalAccumulator(
                        entryID: standing.entry,
                        teamName: standing.entryName,
                        managerName: standing.playerName,
                        totalPoints: standing.total,
                        eventPoints: standing.eventTotal,
                        clubBadgeSrc: standing.clubBadgeSrc,
                        sharedLeagueCount: 1,
                        closestRankGap: rankGap
                    )
                }
            }
        }

        return candidatesByEntryID.values
            .map(\.candidate)
            .sorted { lhs, rhs in
                if lhs.closestRankGap != rhs.closestRankGap {
                    return lhs.closestRankGap < rhs.closestRankGap
                }
                if lhs.sharedLeagueCount != rhs.sharedLeagueCount {
                    return lhs.sharedLeagueCount > rhs.sharedLeagueCount
                }
                if lhs.totalPoints != rhs.totalPoints {
                    return lhs.totalPoints > rhs.totalPoints
                }
                let leftManager = lhs.managerName.trimmingCharacters(in: .whitespacesAndNewlines)
                let rightManager = rhs.managerName.trimmingCharacters(in: .whitespacesAndNewlines)
                if leftManager.localizedCaseInsensitiveCompare(rightManager) != .orderedSame {
                    return leftManager.localizedCaseInsensitiveCompare(rightManager) == .orderedAscending
                }
                let leftTeam = lhs.teamName.trimmingCharacters(in: .whitespacesAndNewlines)
                let rightTeam = rhs.teamName.trimmingCharacters(in: .whitespacesAndNewlines)
                if leftTeam.localizedCaseInsensitiveCompare(rightTeam) != .orderedSame {
                    return leftTeam.localizedCaseInsensitiveCompare(rightTeam) == .orderedAscending
                }
                return lhs.entryID < rhs.entryID
            }
            .prefix(setupRivalCandidateLimit)
            .map { $0 }
    }

    private func fetchLeagueStandingWindow(
        leagueID: Int,
        aroundRank: Int?,
        pageWindowRadius: Int
    ) async throws -> [FantasyClassicLeagueStandingEntry] {
        let targetPage = page(forRank: aroundRank)
        let pageRange = max(1, targetPage - pageWindowRadius)...max(1, targetPage + pageWindowRadius)
        var combinedResults: [FantasyClassicLeagueStandingEntry] = []

        for page in pageRange {
            let response = try await timed("league_standings league_id=\(leagueID) page=\(page)") {
                try await fantasyPublicClient.fetchLeagueStandings(leagueID: leagueID, page: page)
            }
            combinedResults.append(contentsOf: response.standings.results)
            if !response.standings.hasNext {
                break
            }
        }

        var seen = Set<Int>()
        return combinedResults.filter { entry in
            guard !seen.contains(entry.entry) else { return false }
            seen.insert(entry.entry)
            return true
        }
    }

    private func buildSquadDisplayData(
        gameweek: FantasyGameweek,
        picksResponse: FantasyPicksResponse,
        liveResponse: FantasyEventLiveResponse,
        fixtures: [FantasyFixture],
        seasonFixtures: [FantasyFixture],
        bootstrap: FantasyBootstrapLookup,
        calculateWithoutEntry: Bool = false
    ) async -> FantasySquadDisplayData {
        let gameweekCopy = gameweek
        let picksResponseCopy = picksResponse
        let liveResponseCopy = liveResponse
        let fixturesCopy = fixtures
        let seasonFixturesCopy = seasonFixtures
        let bootstrapCopy = bootstrap
        return await Task.detached(priority: .utility) {
            let signpost = PerformanceSignposter.fantasy.beginInterval("FantasyBuildSquadDisplayData")
            defer { PerformanceSignposter.fantasy.endInterval("FantasyBuildSquadDisplayData", signpost) }
            return FantasySquadBuilder.build(
                gameweek: gameweekCopy,
                picksResponse: picksResponseCopy,
                liveResponse: liveResponseCopy,
                fixtures: fixturesCopy,
                seasonFixtures: seasonFixturesCopy,
                bootstrap: bootstrapCopy,
                calculateWithoutEntry: calculateWithoutEntry
            )
        }.value
    }

    private func page(forRank rank: Int?) -> Int {
        guard let rank, rank > 0 else { return 1 }
        return max(1, Int(ceil(Double(rank) / Double(leagueStandingsPageSize))))
    }

    private func fetchFullLeagueStandings(leagueID: Int) async throws -> FantasyLeagueStandingsResponse {
        var page = 1
        var combinedResults: [FantasyClassicLeagueStandingEntry] = []
        var firstResponse: FantasyLeagueStandingsResponse?

        while true {
            let response = try await timed("league_standings league_id=\(leagueID) page=\(page)") {
                try await fantasyPublicClient.fetchLeagueStandings(leagueID: leagueID, page: page)
            }
            if firstResponse == nil {
                firstResponse = response
            }
            combinedResults.append(contentsOf: response.standings.results)

            guard response.standings.hasNext else { break }
            page += 1
            if page > 30 {
                break
            }
        }

        guard let firstResponse else {
            throw FantasyPublicAPIError.invalidHTTPResponse
        }

        return FantasyLeagueStandingsResponse(
            newEntries: firstResponse.newEntries,
            lastUpdatedData: firstResponse.lastUpdatedData,
            league: firstResponse.league,
            standings: FantasyClassicLeagueStandings(
                hasNext: false,
                page: 1,
                results: combinedResults
            )
        )
    }

    // Best-effort: a stale or missing flag should never block the rest of the
    // fantasy refresh. The presentation fails closed until a fresh server check exists.
    private func refreshSeasonActiveIfNeeded(serverClient: APIClient) async {
        let defaults = UserDefaults.standard
        let now = Date()
        let checkedAt = defaults.object(forKey: seasonActiveCheckedAtDefaultsKey) as? Date
        if let checkedAt, now.timeIntervalSince(checkedAt) < seasonActiveCacheTTL {
            isSeasonActive = defaults.bool(forKey: seasonActiveDefaultsKey)
            return
        }

        do {
            let status = try await serverClient.fetchFantasySeasonActive()
            guard let serverCheckedAt = Self.parseSeasonStatusCheckedAt(status.checkedAt) else {
                isSeasonActive = false
                return
            }
            defaults.set(status.active, forKey: seasonActiveDefaultsKey)
            defaults.set(serverCheckedAt, forKey: seasonActiveCheckedAtDefaultsKey)
            isSeasonActive = status.active
        } catch {
            if let checkedAt, now.timeIntervalSince(checkedAt) < seasonActiveCacheTTL {
                isSeasonActive = defaults.bool(forKey: seasonActiveDefaultsKey)
            } else {
                isSeasonActive = false
            }
            logPerf("season_active_fetch_failed error=\(error)")
        }
    }

    private func fetchSeasonFixtures() async throws -> [FantasyFixture] {
        let now = Date()
        if let cachedSeasonFixturesFetchedAt,
           now.timeIntervalSince(cachedSeasonFixturesFetchedAt) < seasonFixturesCacheTTL,
           !cachedSeasonFixtures.isEmpty {
            let age = Int(now.timeIntervalSince(cachedSeasonFixturesFetchedAt))
            logPerf("season_fixtures_cache_hit age_s=\(age)")
            return cachedSeasonFixtures
        }

        let fixtures = try await timed("season_fixtures") {
            try await fantasyPublicClient.fetchAllFixtures()
        }
        cachedSeasonFixtures = fixtures
        cachedSeasonFixturesFetchedAt = now
        return fixtures
    }

    private func fetchBootstrapLookup(
        serverClient: APIClient,
        baseURLKey: String
    ) async throws -> FantasyBootstrapLookup {
        let now = Date()
        if cachedBootstrapBaseURL == baseURLKey,
           let cachedBootstrapLookup,
           let cachedBootstrapFetchedAt,
           now.timeIntervalSince(cachedBootstrapFetchedAt) < bootstrapCacheTTL {
            if Self.bootstrapLookupHasUsablePlayerCosts(cachedBootstrapLookup),
               Self.bootstrapLookupHasUsableExpectedPoints(cachedBootstrapLookup),
               Self.bootstrapLookupHasUsableGameweekStatus(cachedBootstrapLookup),
               !Self.bootstrapLookupNeedsFreshGameweekStatus(cachedBootstrapLookup) {
                let age = Int(now.timeIntervalSince(cachedBootstrapFetchedAt))
                logPerf("bootstrap_lookup_cache_hit age_s=\(age)")
                return cachedBootstrapLookup
            }
            logPerf("bootstrap_lookup_cache_invalidated reason=missing_player_costs_expected_points_or_gameweek_status")
            self.cachedBootstrapLookup = nil
            self.cachedBootstrapFetchedAt = nil
            rebuildMatchRowContext()
        }

        var lookup = try await timed("bootstrap_lookup_fetch") {
            try await serverClient.fetchFantasyBootstrapLookup()
        }
        if !Self.bootstrapLookupHasUsablePlayerCosts(lookup) ||
            !Self.bootstrapLookupHasUsableExpectedPoints(lookup) ||
            !Self.bootstrapLookupHasUsableGameweekStatus(lookup) ||
            Self.bootstrapLookupNeedsFreshGameweekStatus(lookup) {
            logPerf("bootstrap_lookup_incomplete fallback=bootstrap_static")
            lookup = try await timed("bootstrap_static_fallback_fetch") {
                try await fantasyPublicClient.fetchBootstrapStatic()
            }
        }
        cachedBootstrapLookup = lookup
        cachedBootstrapFetchedAt = now
        cachedBootstrapBaseURL = baseURLKey
        rebuildMatchRowContext()
        return lookup
    }

    private static func bootstrapLookupHasUsablePlayerCosts(_ lookup: FantasyBootstrapLookup) -> Bool {
        lookup.elements.contains { element in
            if let nowCost = element.nowCost {
                return nowCost > 0
            }
            return false
        }
    }

    private static func bootstrapLookupHasUsableExpectedPoints(_ lookup: FantasyBootstrapLookup) -> Bool {
        let hasCurrentProjection = lookup.elements.contains {
            Double($0.expectedPointsThisGameweek ?? "") != nil
        }
        let hasNextProjection = lookup.elements.contains {
            Double($0.expectedPointsNextGameweek ?? "") != nil
        }
        return hasCurrentProjection || hasNextProjection
    }

    private static func bootstrapLookupHasUsableGameweekStatus(_ lookup: FantasyBootstrapLookup) -> Bool {
        lookup.events.contains { $0.dataChecked != nil }
    }

    private static func bootstrapLookupNeedsFreshGameweekStatus(_ lookup: FantasyBootstrapLookup) -> Bool {
        lookup.events.contains { $0.isCurrent == true && $0.dataChecked != true }
    }

    private static func parseSeasonStatusCheckedAt(_ value: String?) -> Date? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: trimmed) {
            return date
        }
        return ISO8601DateFormatter().date(from: trimmed)
    }

    private func fetchMyProfile(entryID: Int) async -> FantasyEntryProfile? {
        do {
            return try await timed("my_profile") {
                try await fantasyPublicClient.fetchEntryProfile(entryID: entryID)
            }
        } catch {
            return nil
        }
    }

    private func timed<T>(_ label: String, operation: () async throws -> T) async throws -> T {
        let started = Date()
        do {
            let value = try await operation()
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            logPerf("\(label) ok duration_ms=\(ms)")
            return value
        } catch {
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            logPerf("\(label) failed duration_ms=\(ms) error=\"\(error.localizedDescription)\"")
            throw error
        }
    }

    private func logPerf(_ message: String) {
        #if DEBUG
        diagnosticPrint("[FantasyPerf] \(message)")
        #endif
    }

    private static func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        return false
    }
}

private enum FantasyLeagueMemberSquadError: LocalizedError {
    case noPublicGameweek

    var errorDescription: String? {
        "This manager's latest team is not public yet. Please try again after the next FPL deadline."
    }
}

private enum RivalValidationError: LocalizedError {
    case empty
    case nonNumeric
    case invalidNumber

    var errorDescription: String? {
        switch self {
        case .empty:
            return "Enter a manager ID to continue."
        case .nonNumeric:
            return "Manager ID must contain numbers only."
        case .invalidNumber:
            return "Manager ID is invalid."
        }
    }
}

private enum LeagueValidationError: LocalizedError {
    case empty
    case nonNumeric
    case invalidNumber
    case missingManager

    var errorDescription: String? {
        switch self {
        case .empty:
            return "Enter a league ID to continue."
        case .nonNumeric:
            return "League ID must contain numbers only."
        case .invalidNumber:
            return "League ID is invalid."
        case .missingManager:
            return "Link your Fantasy manager account before adding leagues."
        }
    }
}
