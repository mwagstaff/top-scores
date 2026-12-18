//
//  Top_ScoresTests.swift
//  Top ScoresTests
//
//  Created by Mike Wagstaff on 11/02/2026.
//

import Foundation
import Testing
import UIKit
@testable import Top_Scores

struct Top_ScoresTests {

    @Test func bundledCompetitionLogos_coverEveryConfiguredCompetition() {
        let configuredCompetitions = [
            ("premier-league", "Premier League"),
            ("uefa-champions-league", "UEFA Champions League"),
            ("fifa-world-cup-2026", "FIFA World Cup 2026"),
            ("uefa-europa-league", "UEFA Europa League"),
            ("uefa-conference-league", "UEFA Conference League"),
            ("uefa-nations-league", "UEFA Nations League"),
            ("uefa-super-cup", "UEFA Super Cup"),
            ("fa-cup", "FA Cup"),
            ("english-league-cup", "EFL Cup"),
            ("la-liga", "La Liga"),
            ("copa-del-rey", "Copa del Rey"),
            ("bundesliga", "Bundesliga"),
            ("german-super-cup", "DFL-Supercup"),
            ("serie-a", "Serie A"),
            ("ligue-1", "Ligue 1"),
            ("championship", "Championship"),
            ("scottish-premiership", "Scottish Premiership"),
            ("scottish-championship", "Scottish Championship"),
            ("scottish-league-one", "Scottish League One"),
            ("scottish-league-two", "Scottish League Two"),
            ("league-one", "EFL League One"),
            ("league-two", "EFL League Two"),
            ("national-league", "National League"),
            ("international-friendly", "International Friendly")
        ]
        for (competitionID, competitionName) in configuredCompetitions {
            #expect(
                BundledCompetitionLogo.assetName(
                    competitionID: competitionID,
                    competitionName: competitionName
                ) != nil,
                "Missing logo mapping for \(competitionName)"
            )
        }

        let requiredAssetNames = [
            "CompetitionLogo3",
            "CompetitionLogo4",
            "CompetitionLogo5",
            "CompetitionLogo6",
            "CompetitionLogo7",
            "CompetitionLogo8",
            "CompetitionLogo10",
            "CompetitionLogo12",
            "CompetitionLogo13",
            "CompetitionLogo27",
            "CompetitionLogo39",
            "CompetitionLogo40",
            "CompetitionLogo41",
            "CompetitionLogo42",
            "CompetitionLogo43",
            "CompetitionLogo44",
            "CompetitionLogo64",
            "CompetitionLogo83",
            "CompetitionLogo86",
            "CompetitionLogo87",
            "CompetitionLogo90",
            "CompetitionLogo91",
            "CompetitionLogoGermanSuperCup",
            "CompetitionLogoInternationalFriendly",
            "FantasyPremierLeagueLion"
        ]

        for assetName in requiredAssetNames {
            #expect(
                UIImage(named: assetName) != nil,
                "Missing competition logo asset \(assetName)"
            )
        }
    }

    @Test func fixtureCompetitionRenderWindow_boundsLargeCompetitionInitially() {
        #expect(
            FixtureCompetitionRenderWindow.displayedCount(
                totalCount: 104,
                configuredLimit: nil
            ) == 12
        )
        #expect(
            FixtureCompetitionRenderWindow.nextLimit(
                displayedCount: 12,
                totalCount: 104
            ) == 32
        )
        #expect(
            FixtureCompetitionRenderWindow.nextLimit(
                displayedCount: 92,
                totalCount: 104
            ) == 104
        )
        #expect(
            FixtureCompetitionRenderWindow.displayedCount(
                totalCount: 5,
                configuredLimit: nil
            ) == 5
        )
    }

    @Test func fixtureBrowseGroupingWorkPlan_prioritizesSelectedThenAdjacentFilteredPages() {
        let changedDateKeys: Set<String> = [
            "2026-09-03",
            "2026-09-04",
            "2026-09-05",
            "2026-09-06",
            "2026-09-07",
        ]
        let plan = FixtureBrowseGroupingWorkPlan(
            changedDateKeys: changedDateKeys,
            selectedDateKey: "2026-09-05",
            priorityDateKeys: ["2026-09-04", "2026-09-05", "2026-09-06"]
        )

        #expect(plan.immediateFilteredDateKeys == ["2026-09-05"])
        #expect(plan.priorityFilteredDateKeys == ["2026-09-04", "2026-09-06"])
        #expect(plan.deferredFilteredDateKeys == ["2026-09-03", "2026-09-07"])
        #expect(plan.deferredUnfilteredDateKeys == changedDateKeys)
        #expect(plan.hasDeferredWork)
    }

    @Test func fixtureBrowsePageContentState_distinguishesLoadingFromConfirmedEmpty() {
        #expect(FixtureBrowsePageContentState.resolve(groupedDayCount: nil) == .loading)
        #expect(FixtureBrowsePageContentState.resolve(groupedDayCount: 0) == .empty)
        #expect(FixtureBrowsePageContentState.resolve(groupedDayCount: 2) == .fixtures)
    }

    @Test @MainActor func logoResolver_resolvesLargeUnknownTeamBatchWithoutBlocking() {
        _ = LogoResolver.shared.hasDedicatedLogo(for: "Arsenal")
        let startedAt = Date()

        for index in 0..<208 {
            _ = LogoResolver.shared.hasDedicatedLogo(
                for: "Amateur Cup Side \(index) Uncatalogued"
            )
        }

        #expect(Date().timeIntervalSince(startedAt) < 1)
    }

    @Test @MainActor func logoResolver_retainsFuzzyTypoMatching() {
        #expect(LogoResolver.shared.hasDedicatedLogo(for: "Arsenel"))
    }

    @Test func teamRatingLookup_retainsExactAliasAndFuzzyTypoMatching() {
        let lookup = TeamRatingLookup(
            entries: [
                TeamRankingEntry(
                    name: "Arsenal",
                    points: 1_750,
                    aliases: ["Arsenal FC"]
                ),
                TeamRankingEntry(
                    name: "Real Madrid",
                    points: 1_800,
                    aliases: []
                ),
            ],
            defaultPoints: 1_000
        )

        #expect(lookup.resolvedRating(for: "Arsenal FC") == 1_750)
        #expect(lookup.resolvedRating(for: "Arsenall") == 1_750)
        #expect(lookup.resolvedRating(for: "Unlisted Town") == 1_000)
    }

    @Test func teamRatingLookup_retainsTokenOrderFuzzyMatching() {
        let lookup = TeamRatingLookup(
            entries: [
                TeamRankingEntry(
                    name: "Paris Saint Germain",
                    points: 1_700,
                    aliases: []
                )
            ],
            defaultPoints: 1_000
        )

        #expect(lookup.resolvedRating(for: "Saint Germain Paris") == 1_700)
    }

    @Test func playerDatePresentation_formatsExpectedReturnDateWithOrdinalDay() {
        #expect(
            PlayerDatePresentation.expectedReturnDisplayDate("2026-09-30") ==
                "September 30th"
        )
        #expect(PlayerDatePresentation.expectedReturnDisplayDate("2026-09-01") == "September 1st")
        #expect(PlayerDatePresentation.expectedReturnDisplayDate("not-a-date") == nil)
    }

    @Test @MainActor func fantasyPlayerAvailabilityResolver_mapsFPLPlayerToBSDInjuryDate() {
        let catalog = TeamCatalogResponse(
            teams: [
                TeamCatalogEntry(
                    id: "leeds-united",
                    name: "Leeds United",
                    aliases: ["LEE", "Leeds"],
                    competitionIDs: ["1"],
                    competitionNames: ["Premier League"],
                    sourceTeamIDs: ["19"]
                )
            ],
            count: 1,
            totalCount: 1,
            offset: 0,
            limit: 20,
            hasMore: false,
            updatedAt: nil,
            source: "test"
        )
        let squad = TeamSquadResponse(
            teamID: "19",
            count: 1,
            players: [
                PlayerDetails(
                    id: "363",
                    name: "Joe Rodon",
                    availability: "injured",
                    injuryType: "Hamstring Injury",
                    injuryExpectedReturn: "2026-09-30",
                    fplElementID: 329
                )
            ],
            exchangeRate: nil
        )

        #expect(
            FantasyPlayerAvailabilityResolver.bsdTeamID(
                forFPLTeamName: "Leeds",
                in: catalog
            ) == "19"
        )
        #expect(
            FantasyPlayerAvailabilityResolver.injuryExpectedReturn(
                forElementID: 329,
                in: squad
            ) == "2026-09-30"
        )
        #expect(
            FantasyPlayerAvailabilityResolver.injuryExpectedReturn(
                forElementID: 330,
                in: squad
            ) == nil
        )
    }

    @Test func fantasyEntryInPlaySelection_matchesSelectedPlayerTeamToLiveFixture() {
        let vanDijkElementID = 350
        let salahElementID = 351
        let liverpoolTeamID = 10
        let nottinghamForestTeamID = 15

        let hasLiveSelection = FantasyEntryLiveStatusResolver.hasInPlaySelection(
            selectedElementIDs: [vanDijkElementID],
            teamIDByElementID: [
                vanDijkElementID: liverpoolTeamID,
                salahElementID: liverpoolTeamID,
            ],
            liveTeamIDs: [liverpoolTeamID, nottinghamForestTeamID]
        )
        let hasLiveSelectionAfterFullTime = FantasyEntryLiveStatusResolver.hasInPlaySelection(
            selectedElementIDs: [vanDijkElementID],
            teamIDByElementID: [vanDijkElementID: liverpoolTeamID],
            liveTeamIDs: []
        )

        #expect(hasLiveSelection)
        #expect(!hasLiveSelectionAfterFullTime)
    }

    @Test @MainActor func stadiumBackdrop_rotatesAtLaunchAndAfterOneHour() {
        let suiteName = #function
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set("HeaderStadium01", forKey: "appearance.previousHeaderStadiumAssetName")
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        let store = StadiumBackdropStore(defaults: defaults, now: start)
        let startupAssetName = store.assetName

        #expect(StadiumBackdropStore.assetNames.count == 22)
        #expect(startupAssetName != "HeaderStadium01")

        store.rotateIfNeeded(now: start.addingTimeInterval(3_599))
        #expect(store.assetName == startupAssetName)

        store.rotateIfNeeded(now: start.addingTimeInterval(3_600))
        #expect(store.assetName != startupAssetName)

        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test @MainActor func matchFilters_opensMenuWithoutRevealingCustomFilters() {
        let coordinator = FixturesViewCoordinator()
        #expect(!coordinator.isCompetitionDockExpanded)

        coordinator.toggleMatchFilters(reduceMotion: true)

        #expect(coordinator.isFixtureFavouritesMenuExpanded)
        #expect(!coordinator.isCompetitionDockExpanded)
        #expect(coordinator.hasExpandedPanel)
        #expect(!coordinator.isDateSwipeEnabled)

        coordinator.toggleMatchFilters(reduceMotion: true)

        #expect(!coordinator.hasExpandedPanel)
        #expect(coordinator.isDateSwipeEnabled)
    }

    @Test @MainActor func matchFilters_customOpensDialogAndClosingDiscardsDraft() {
        let coordinator = FixturesViewCoordinator()
        coordinator.toggleMatchFilters(reduceMotion: true)
        coordinator.showCustomFixtureFilters(reduceMotion: true)

        #expect(coordinator.isCustomOptionsPresented)
        #expect(!coordinator.isFixtureFavouritesMenuExpanded)

        coordinator.expandedFixtureRegionID = "england"
        coordinator.fixturePickerDraftOptionIDs = ["competition:39"]
        coordinator.fixturePickerBaselineOptionIDs = ["competition:1"]
        coordinator.toggleMatchFilters(reduceMotion: true)

        #expect(coordinator.isFixtureFavouritesMenuExpanded)
        #expect(!coordinator.isCompetitionDockExpanded)
        #expect(coordinator.expandedFixtureRegionID == nil)
        #expect(coordinator.fixturePickerDraftOptionIDs == nil)
        #expect(coordinator.fixturePickerBaselineOptionIDs == nil)
    }

    @Test @MainActor func matchFilters_resetHidesCustomFiltersOnScoresReentry() {
        let coordinator = FixturesViewCoordinator()
        coordinator.showCustomFixtureFilters(reduceMotion: true)
        coordinator.expandedFixtureRegionID = "england"

        coordinator.resetPresentation()

        #expect(!coordinator.isCompetitionDockExpanded)
        #expect(!coordinator.hasExpandedPanel)
        coordinator.toggleMatchFilters(reduceMotion: true)
        #expect(coordinator.isFixtureFavouritesMenuExpanded)
        #expect(!coordinator.isCompetitionDockExpanded)
    }

    @Test @MainActor func dateSwipeInteraction_blocksMatchNavigationThroughSettlingWindow() async {
        let coordinator = FixturesViewCoordinator()

        #expect(coordinator.allowsMatchNavigation)
        coordinator.beginDateSwipeInteraction()
        #expect(!coordinator.allowsMatchNavigation)

        coordinator.endDateSwipeInteraction(delayNanoseconds: 10_000_000)
        #expect(!coordinator.allowsMatchNavigation)
        try? await Task.sleep(nanoseconds: 30_000_000)

        #expect(coordinator.allowsMatchNavigation)
    }

    @Test @MainActor func dateSwipeInteraction_expiryDoesNotRequireMainActorTask() {
        let coordinator = FixturesViewCoordinator()
        coordinator.beginDateSwipeInteraction()
        coordinator.endDateSwipeInteraction(delayNanoseconds: 10_000_000)
        #expect(!coordinator.allowsMatchNavigation)

        // Simulate rendering occupying the main actor past the settling window.
        // Deliberately do not yield to a queued release task before the next tap.
        Thread.sleep(forTimeInterval: 0.03)
        #expect(coordinator.allowsMatchNavigation)

        coordinator.beginDateSwipeInteraction()
        #expect(!coordinator.allowsMatchNavigation)
        coordinator.resetPresentation()
        #expect(coordinator.allowsMatchNavigation)
    }

    @Test @MainActor func dateSwipeInteraction_failSafeRestoresMatchNavigation() async {
        let coordinator = FixturesViewCoordinator()

        coordinator.beginDateSwipeInteraction(failSafeNanoseconds: 10_000_000)
        #expect(!coordinator.allowsMatchNavigation)
        try? await Task.sleep(nanoseconds: 30_000_000)

        #expect(coordinator.allowsMatchNavigation)
    }

    @Test func fantasyAppearanceThresholds() {
        let minutes = [0, 1, 59, 60, 90, 95]
        #expect(minutes.map { FantasyPlayerDetailsBuilder.appearancePoints(for: $0) } == [0, 1, 1, 2, 2, 2])
    }

    @Test func fantasyPlayerMatchSchedule() throws {
        let bootstrap = FantasyBootstrapLookup(updatedAt: nil,
            elements: [makeFantasyBootstrapElement(id: 1, team: 1, elementType: 2, webName: "Defender")],
            teams: [FantasyBootstrapTeam(id: 2, name: "Chelsea", shortName: "CHE")],
            elementTypes: [], events: [])
        let history = (1...11).map { week in
            ["fixture": week, "round": week, "opponent_team": 2, "was_home": false,
             "team_h_score": 2, "team_a_score": 0, "total_points": -1] as [String: Any]
        }
        let fixtures = [11,12,13,14,15].map { id in
            ["id": id, "event": id == 15 ? NSNull() : (id == 14 ? 14 : 12) as Any,
             "opponent_team": 2, "is_home": true] as [String: Any]
        }
        let json = try JSONSerialization.data(withJSONObject: ["history": history, "fixtures": fixtures])
        let summary = try JSONDecoder().decode(FantasyElementSummaryResponse.self, from: json)
        let details = try FantasyPlayerDetailsBuilder.build(elementID: 1, gameweekID: 12,
                                                            bootstrap: bootstrap, summary: summary)
        #expect(details.historyRows.count == 11)
        #expect(details.historyRows.first?.result == "L 0–2")
        #expect(details.historyRows.first?.points == -1)
        #expect(details.upcomingFixtures.compactMap(\.fixtureID) == [12,13,14,15])
        #expect(details.upcomingFixtures.filter(\.isBlank).map(\.gameweek) == [13])
        #expect(details.upcomingFixtures.last?.gameweek == 0)
        #expect(details.upcomingFixtures.first?.difficulty == nil)
        // Keep the simulated half-time match inside the live status window.
        let kickoff = Date().addingTimeInterval(-45 * 60).ISO8601Format()
        let match = makeMatch(date: String(kickoff.prefix(10)), time: String(kickoff.dropFirst(11).prefix(5)),
                              homeScore: 1, awayScore: 0, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: "HT")
        let update = PlayerLiveMatch(match: match, stats: nil, fpl_fixture_id: 13, fpl_points: 4, details_available: true)
        #expect(update.livePoints == 4)
        let incident = Data(#"{"substituted_off_at":"90+3'","fpl_points":6}"#.utf8)
        let decoded = try JSONDecoder().decode(PlayerLiveMatch.self, from: incident)
        #expect(decoded.substituted_off_at == "90+3'")
        #expect(decoded.livePoints == nil)
        let live = details.including(update)
        #expect(live.historyRows.first?.id == "fixture-13")
        #expect(live.historyRows.first?.result == "HT 1–0")
        #expect(live.historyRows.first?.points == 4)
        #expect(live.historyRows.first?.appearancePoints == nil)
        #expect(live.upcomingFixtures.compactMap(\.fixtureID) == [12,14,15])
        #expect(live.including(update).historyRows.count == 12)
        #expect(details.including(nil) == details)

        // A fixture can already be in history before kick-off, alongside a genuine zero.
        var rows = history
        rows[10].merge(["kickoff_time": Date().addingTimeInterval(86400).ISO8601Format(),
                        "team_h_score": NSNull(), "team_a_score": NSNull(), "total_points": 0, "minutes": 0]) { _, new in new }
        rows[9]["total_points"] = 0
        let pendingJSON = try JSONSerialization.data(withJSONObject: ["history": rows, "fixtures": []])
        let pending = try FantasyPlayerDetailsBuilder.build(elementID: 1, gameweekID: 11, bootstrap: bootstrap,
            summary: JSONDecoder().decode(FantasyElementSummaryResponse.self, from: pendingJSON))
        #expect(pending.historyRows[0].formLabel == "TBC")
        #expect(pending.historyRows[0].appearancePoints == nil)
        #expect(pending.historyRows[1].formLabel == "0 pts")
        let started = PlayerLiveMatch(match: match, stats: nil, fpl_fixture_id: 11, fpl_points: 0, details_available: true)
        #expect(pending.including(started).historyRows[0].formLabel == "0 pts")
    }

    @Test func fantasyExpectedPoints_usesNearestFPLForecastToModelLaterFixtures() {
        let gw1 = makeUpcomingFixture(gameweek: 1, difficulty: 2)
        let gw2 = makeUpcomingFixture(gameweek: 2, difficulty: 4)
        let details = makeFantasyPlayerDetails(
            fplNextGameweekID: 1,
            fplExpectedPointsNextGameweek: 4.0,
            upcomingFixtures: [gw1, gw2]
        )

        let gw1Projection = FantasyExpectedPointsEstimator.estimate(
            details: details,
            fixture: gw1,
            fixtureIndex: 0
        )
        let gw2Projection = FantasyExpectedPointsEstimator.estimate(
            details: details,
            fixture: gw2,
            fixtureIndex: 1
        )

        #expect(gw1Projection == 3.7)
        #expect(gw2Projection == 3.3)
    }

    @Test func fantasyExpectedPoints_usesPositionBaselineWithoutHistoryOrFPLForecast() {
        let fixture = makeUpcomingFixture(gameweek: 3, difficulty: 3)
        let details = makeFantasyPlayerDetails(upcomingFixtures: [fixture])

        let projection = FantasyExpectedPointsEstimator.estimate(
            details: details,
            fixture: fixture,
            fixtureIndex: 0
        )

        #expect(projection == 2.7)
    }

    @Test func fantasySquadBuilder_seedsUpcomingGameweekExpectedPointsFromBootstrap() {
        let gameweek = FantasyGameweek(
            id: 1,
            name: "Gameweek 1",
            isCurrent: false,
            isNext: true,
            finished: false,
            deadlineTime: "2026-08-21T17:30:00Z"
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [
                makeFantasyBootstrapElement(
                    id: 1,
                    team: 1,
                    elementType: 1,
                    webName: "Keeper",
                    expectedPointsNextGameweek: "4.2"
                )
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Chelsea", shortName: "CHE")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 1, singularName: "Goalkeeper", singularNameShort: "GKP")
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [makeFantasyPick(element: 1, position: 1, elementType: 1)],
            entryHistory: FantasyEntryHistory(
                event: 1,
                points: 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 0
            ),
            activeChipCodes: []
        )
        let fixtures = [
            FantasyFixture(
                id: 1,
                event: 1,
                teamH: 1,
                teamA: 2,
                kickoffTime: "2026-08-22T14:00:00Z",
                started: false,
                finished: false,
                finishedProvisional: false
            )
        ]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: FantasyEventLiveResponse(elements: []),
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap,
            now: Date(timeIntervalSince1970: 1_776_794_400)
        )

        #expect(squad.goalkeepers.first?.expectedPointsThisGameweek == 4.2)
        #expect(squad.detailedExpectedPointsThisGameweek == 4.2)
        #expect(squad.applyingExpectedPoints([:]).goalkeepers.first?.expectedPointsThisGameweek == 4.2)
    }

    @Test func fantasyClassicLeague_resolvesPlayerCreatedRankAndMemberCount() {
        let league = FantasyEntryClassicLeague(
            id: 101,
            name: "Shirley Super League",
            shortName: nil,
            leagueType: "x",
            rankCount: 18,
            entryRank: 2,
            entryLastRank: 4,
            activePhases: []
        )
        let systemLeague = FantasyEntryClassicLeague(
            id: 102,
            name: "Overall",
            shortName: nil,
            leagueType: "s",
            rankCount: nil,
            entryRank: nil,
            entryLastRank: nil,
            activePhases: [
                FantasyEntryLeagueActivePhase(
                    phase: 1,
                    rank: 10,
                    lastRank: 8,
                    total: 100,
                    rankCount: 1_000
                )
            ]
        )

        #expect(league.isPlayerCreated)
        #expect(league.resolvedEntryRank == 2)
        #expect(league.resolvedMemberCount == 18)
        #expect(!systemLeague.isPlayerCreated)
        #expect(systemLeague.resolvedEntryRank == 10)
        #expect(systemLeague.resolvedMemberCount == 1_000)
    }

    @Test func fantasyClassicLeagueStanding_decodesNamesPointsTrendAndBadge() throws {
        let standing = try JSONDecoder().decode(
            FantasyClassicLeagueStandingEntry.self,
            from: Data(
                #"{"event_total":12,"player_name":"Mike Wagstaff","rank":3,"last_rank":5,"total":78,"entry":42,"entry_name":"Wagstaff's Team","club_badge_src":"https://example.com/badge.png"}"#.utf8
            )
        )

        #expect(standing.id == 42)
        #expect(standing.entryName == "Wagstaff's Team")
        #expect(standing.playerName == "Mike Wagstaff")
        #expect(standing.eventTotal == 12)
        #expect(standing.total == 78)
        #expect(standing.rank == 3)
        #expect(standing.lastRank == 5)
        #expect(standing.clubBadgeSrc == "https://example.com/badge.png")
    }

    @Test func fantasyLeagueRankTrend_treatsFirstGameweekRankAsUnavailable() {
        #expect(LeagueRankTrend.resolve(currentRank: 36, lastRank: 0) == .unavailable)
        #expect(LeagueRankTrend.resolve(currentRank: 36, lastRank: nil) == .unavailable)
        #expect(LeagueRankTrend.resolve(currentRank: 3, lastRank: 5) == .up)
        #expect(LeagueRankTrend.resolve(currentRank: 5, lastRank: 3) == .down)
        #expect(LeagueRankTrend.resolve(currentRank: 3, lastRank: 3) == .equal)
    }

    @Test func fantasyLeagueBadgeInitials_usesUpToTwoTeamWords() {
        #expect(FantasyLeagueBadgeInitials.make(from: "Wagstaff's Team") == "WT")
        #expect(FantasyLeagueBadgeInitials.make(from: "Arsenal") == "AR")
        #expect(FantasyLeagueBadgeInitials.make(from: "  ") == "T")
    }

    @Test func fantasyPlayerProfileImageURL_usesBootstrapPlayerCode() {
        let url = FantasyPlayerProfileImageURL.make(fromPlayerCode: 141746)

        #expect(
            url?.absoluteString ==
                "https://resources.premierleague.com/premierleague25/photos/players/110x140/141746.png"
        )
        #expect(FantasyPlayerProfileImageURL.make(fromPlayerCode: nil) == nil)
        #expect(FantasyPlayerProfileImageURL.make(fromPlayerCode: 0) == nil)
    }

    @Test func fantasyBootstrapElement_playerCodeFallsBackToPhotoFilename() {
        let player = makeFantasyBootstrapElement(
            id: 1,
            team: 1,
            elementType: 1,
            webName: "Raya",
            photo: "154561.jpg"
        )

        #expect(player.playerCode == 154561)
    }

    @Test @MainActor func preferencesStore_usesRequestedDefaultsForNewInstalls() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = PreferencesStore(userDefaults: defaults)

        #expect(store.englishPremierLeagueTeamsOnly)
        #expect(store.homeNationsFilterEnabled)
        #expect(store.majorTournamentsFilterEnabled)
        #expect(!store.fixtureAllMajorMatchesEnabled)
        #expect(!store.notificationAllMajorMatchesEnabled)
        #expect(store.competitionFilterEnabled)
        #expect(store.selectedFixtureViewOptionIDs == [FixtureViewOptionID.topTeamsPreset])
        #expect(store.selectedNotificationViewOptionIDs == [FixtureViewOptionID.topTeamsPreset])
        #expect(!store.hasSavedFavouriteFixtureView)
        #expect(store.notificationsEnabled)
        #expect(store.notificationDelayMinutes == 2)
        #expect(store.notificationEventTypes == PreferencesStore.defaultNotificationEventTypes)
        #expect(store.fantasyDeadlineRemindersEnabled)
        #expect(store.matchGroupSortOrder == .kickoffThenTeamScore)
        #expect(!store.showTodayUnfinishedFixturesBadge)
        #expect(store.fixturesViewDensity == .compact)
        #expect(store.showCompactFixtureTvLogo)
        #expect(store.showCompactFixtureStarRating)
        #expect(store.showCompactFixtureFantasyLogo)
        #expect(!store.showKickoffTimeDividers)
        #expect(!store.showFantasyFixtureLogos)
        #expect(!store.showFantasyExpectedPoints)
        #expect(!store.showFantasyRealTimePoints)
        #expect(!store.showsFantasyDataInFixtures)
        #expect(!store.channelFilterEnabled)
    }

    @Test @MainActor func preferencesStore_onlyExposesFavouritesAfterSavingAView() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = PreferencesStore(userDefaults: defaults)
        #expect(!store.hasSavedFavouriteFixtureView)

        store.favouriteFixtureViewOptionIDs = [FixtureViewOptionID.competition("fa-cup")]
        store.hasSavedFavouriteFixtureView = true

        let reloaded = PreferencesStore(userDefaults: defaults)
        #expect(reloaded.hasSavedFavouriteFixtureView)
        #expect(reloaded.favouriteFixtureViewOptionIDs == [FixtureViewOptionID.competition("fa-cup")])
    }

    @Test @MainActor func preferencesStore_batchUpdatePersistsFinalFixtureView() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = PreferencesStore(userDefaults: defaults)
        store.performBatchUpdate {
            store.fixtureAllMajorMatchesEnabled = false
            store.competitionFilterEnabled = false
            store.englishPremierLeagueTeamsOnly = false
            store.majorUEFAClubGamesEnabled = false
            store.homeNationsFilterEnabled = false
            store.majorTournamentsFilterEnabled = false
            store.showAllMatches = true
        }

        let reloaded = PreferencesStore(userDefaults: defaults)
        #expect(!reloaded.fixtureAllMajorMatchesEnabled)
        #expect(!reloaded.competitionFilterEnabled)
        #expect(!reloaded.englishPremierLeagueTeamsOnly)
        #expect(!reloaded.majorUEFAClubGamesEnabled)
        #expect(!reloaded.homeNationsFilterEnabled)
        #expect(!reloaded.majorTournamentsFilterEnabled)
        #expect(reloaded.showAllMatches)
    }

    @Test @MainActor func preferencesStore_migratesUnsavedLegacyDefaultToTopTeams() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defaults.set(true, forKey: "preferences.fixtureAllMajorMatchesEnabled")
        defaults.set(
            PreferencesStore.defaultFavouriteFixtureViewOptionIDs,
            forKey: "preferences.favouriteFixtureViewOptionIDs"
        )

        let store = PreferencesStore(userDefaults: defaults)

        #expect(!store.hasSavedFavouriteFixtureView)
        #expect(!store.fixtureAllMajorMatchesEnabled)
        #expect(store.selectedFixtureViewOptionIDs == [FixtureViewOptionID.topTeamsPreset])
    }

    @Test @MainActor func preferencesStore_preservesCustomizedLegacyFavourites() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defaults.set(true, forKey: "preferences.fixtureAllMajorMatchesEnabled")
        defaults.set(
            [FixtureViewOptionID.competition("fa-cup")],
            forKey: "preferences.favouriteFixtureViewOptionIDs"
        )

        let store = PreferencesStore(userDefaults: defaults)

        #expect(store.hasSavedFavouriteFixtureView)
        #expect(store.fixtureAllMajorMatchesEnabled)
        #expect(store.favouriteFixtureViewOptionIDs == [FixtureViewOptionID.competition("fa-cup")])
    }

    @Test @MainActor func preferencesStore_ignoresRetiredPredictionSettings() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defer { defaults.removePersistentDomain(forName: #function) }
        defaults.set(true, forKey: "preferences.showPredictedScores")
        defaults.set(true, forKey: "preferences.favouriteShowPredictedScores")
        defaults.set(PreferencesStore.defaultFavouriteFixtureViewOptionIDs,
                     forKey: "preferences.favouriteFixtureViewOptionIDs")

        let store = PreferencesStore(userDefaults: defaults)
        #expect(!store.hasUnsavedFixtureViewChanges)
        #expect(!store.hasSavedFavouriteFixtureView)
        let data = try JSONEncoder().encode(store.snapshot)
        let payload = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(payload["favouriteShowPredictedScores"] == nil)
    }

    @Test @MainActor func preferencesStore_persistsCompactFixtureDisplaySettings() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = PreferencesStore(userDefaults: defaults)
        store.showCompactFixtureTvLogo = false
        store.showCompactFixtureStarRating = false
        store.showCompactFixtureFantasyLogo = false
        store.showKickoffTimeDividers = true

        let reloaded = PreferencesStore(userDefaults: defaults)
        #expect(reloaded.fixturesViewDensity == .compact)
        #expect(!reloaded.showCompactFixtureTvLogo)
        #expect(!reloaded.showCompactFixtureStarRating)
        #expect(!reloaded.snapshot.showCompactFixtureStarRating)
        #expect(!reloaded.unfilteredSnapshot.showCompactFixtureStarRating)
        #expect(!PreferencesStore.loadSnapshot(userDefaults: defaults).showCompactFixtureStarRating)
        #expect(!MatchRowPreferences(preferences: reloaded, hasFantasyManagerEntry: false).showCompactFixtureStarRating)
        let encoded = try JSONEncoder().encode(reloaded.snapshot)
        let decoded = try JSONDecoder().decode(PreferencesSnapshot.self, from: encoded)
        #expect(!decoded.showCompactFixtureStarRating)
        let payload = PreferencesSyncService.shared.preferencesPayload(reloaded.snapshot)
        #expect(payload["showCompactFixtureStarRating"] as? Bool == false)

        var legacyPayload = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyPayload.removeValue(forKey: "showCompactFixtureStarRating")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyPayload)
        let migrated = try JSONDecoder().decode(PreferencesSnapshot.self, from: legacyData)
        #expect(migrated.showCompactFixtureStarRating)
        #expect(migrated != decoded)
        #expect(!reloaded.showCompactFixtureFantasyLogo)
        #expect(reloaded.showKickoffTimeDividers)
    }

    @Test @MainActor func preferencesStore_mapsLegacyFixturesViewDensityValuesToCompact() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defaults.set("ultraCompact", forKey: "preferences.fixturesViewDensity")

        let store = PreferencesStore(userDefaults: defaults)
        #expect(store.fixturesViewDensity == .compact)
    }

    @Test @MainActor func preferencesStore_migratesLegacyFixturesFantasyToggle() async throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defaults.set(true, forKey: "preferences.showFantasyMatchPills")

        let store = PreferencesStore(userDefaults: defaults)

        #expect(store.showFantasyFixtureLogos)
        #expect(store.showFantasyExpectedPoints)
        #expect(store.showFantasyRealTimePoints)
        #expect(store.showsFantasyDataInFixtures)
    }

    @Test func preferencesSnapshot_keepsCategoryFlagsEffectiveWhenMasterFilterIsOff() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            selectedChannels: PreferencesStore.defaultSelectedChannels,
            fixtureAllMajorMatchesEnabled: true,
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )

        #expect(snapshot.effectiveEnglishPremierLeagueTeamsOnly)
        #expect(snapshot.effectiveMajorUEFAClubGamesEnabled)
        #expect(snapshot.effectiveHomeNationsFilterEnabled)
        #expect(snapshot.effectiveMajorTournamentsFilterEnabled)
    }

    @Test func matchesPageQueryItems_useSelectedViewOptionsWhenMasterFilterIsOff() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            selectedFixtureViewOptionIDs: [FixtureViewOptionID.competition("premier-league")],
            selectedChannels: PreferencesStore.defaultSelectedChannels,
            fixtureAllMajorMatchesEnabled: false,
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .fixtures,
            page: 1,
            pageSize: 120,
            dateRangeQueryItems: [
                URLQueryItem(name: "start", value: "2026-04-01"),
                URLQueryItem(name: "end", value: "2026-06-30")
            ]
        )

        let names = Set(queryItems.map(\.name))
        #expect(queryItems.contains(URLQueryItem(
            name: "view_option",
            value: FixtureViewOptionID.competition("premier-league")
        )))
        #expect(!names.contains("league"))
        #expect(names.contains("time_zone"))
        #expect(!names.contains("epl_only"))
        #expect(!names.contains("major_uefa"))
        #expect(!names.contains("home_nations"))
        #expect(!names.contains("major_tournaments"))
    }

    @MainActor
    @Test func playerDetails_usesShortTimeoutAndRetriesOnceAfterTimeout() async throws {
        let recorder = PlayerDetailsRequestRecorder()
        PlayerDetailsURLProtocol.requestHandler = { request in
            let attempt = recorder.record(timeout: request.timeoutInterval)
            if attempt == 1 {
                throw URLError(.timedOut)
            }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            let data = Data(#"{"id":"34167754","name":"Nicolas Pépé"}"#.utf8)
            return (response, data)
        }
        defer { PlayerDetailsURLProtocol.requestHandler = nil }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PlayerDetailsURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let client = APIClient(
            baseURL: URL(string: "https://example.com/api/v1")!,
            session: session
        )

        let details = try await client.fetchPlayerDetails(playerId: "34167754")

        #expect(details.name == "Nicolas Pépé")
        #expect(recorder.recordedTimeouts == [5, 5])
    }

    @Test func playerPortraitPixelSize_rejectsBSDMissingImagePlaceholder() {
        #expect(!playerPortraitPixelSizeIsRenderable(width: 1, height: 1))
        #expect(!playerPortraitPixelSizeIsRenderable(width: 150, height: 1))
        #expect(playerPortraitPixelSizeIsRenderable(width: 150, height: 150))
    }

    @Test func portraitURLNeedsBackgroundRemoval_onlyTargetsBSDPortraits() throws {
        #expect(portraitURLNeedsBackgroundRemoval(
            try #require(URL(string: "https://sports.bzzoiro.com/img/player/6525/"))
        ))
        #expect(!portraitURLNeedsBackgroundRemoval(
            try #require(URL(string: "https://sports.bzzoiro.com/img/team/208/"))
        ))
        #expect(!portraitURLNeedsBackgroundRemoval(
            try #require(URL(string: "https://example.com/images/player.png"))
        ))
    }

    @Test func lineupPlayerResolver_prefersPortraitOverSparseExactAbbreviation() throws {
        let portraitURL = "https://sports.bzzoiro.com/img/player/7354/"
        let substitutePortraitURL = "https://sports.bzzoiro.com/img/player/7356/"
        let fullPlayer = MatchLineupPlayer(
            number: 9,
            name: "Mihajlo Cvetković",
            idPlayer: "7354",
            positionCategory: "attacker",
            cutoutURL: portraitURL,
            formationRowIndex: 1,
            formationSlotIndex: 1,
            formationRowSize: 3
        )
        let sparsePlayer = MatchLineupPlayer(
            number: nil,
            name: "M. Cvetković",
            positionCategory: nil,
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let incomingPlayer = MatchLineupPlayer(
            number: nil,
            name: "T. Degreef",
            idPlayer: "7356",
            positionCategory: nil,
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let fullIncomingPlayer = MatchLineupPlayer(
            number: 83,
            name: "Tristan Degreef",
            idPlayer: "7356",
            positionCategory: nil,
            cutoutURL: substitutePortraitURL,
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let lineup = MatchTeamLineup(
            team: "RSC Anderlecht",
            manager: nil,
            formation: "4-3-3",
            startingLineup: [fullPlayer],
            substitutes: [fullIncomingPlayer],
            substitutions: [
                MatchLineupSubstitution(
                    minute: "46'",
                    playerOff: sparsePlayer,
                    playerOn: incomingPlayer
                )
            ]
        )

        let resolved = try #require(
            preferredLineupPlayer(
                named: "An event label that does not match",
                idPlayer: "7354",
                in: lineup
            )
        )

        #expect(resolved.idPlayer == "7354")
        #expect(resolved.cutoutURL == portraitURL)

        let resolvedSubstitute = try #require(
            preferredLineupPlayer(named: "T. Degreef", in: lineup)
        )
        #expect(resolvedSubstitute.idPlayer == "7356")
        #expect(resolvedSubstitute.cutoutURL == substitutePortraitURL)
    }

    @Test func lineupBench_includesUnusedPlayersAndMatchesIncomingPlayerByID() throws {
        let payload = """
        {
          "starting_lineup": [],
          "substitutes": [
            { "name": "Ismaïla Sarr", "number": 7, "id_player": "1787" },
            { "name": "Eddie Nketiah", "number": 9, "id_player": "434" }
          ],
          "substitutions": [
            {
              "minute": "64'",
              "player_off": { "name": "Y. Pino" },
              "player_on": { "name": "I. Sarr", "id_player": "1787" }
            }
          ]
        }
        """
        let lineup = try JSONDecoder().decode(MatchTeamLineup.self, from: Data(payload.utf8))
        let bench = matchLineupBenchPlayers(in: lineup)
        #expect(bench.map(\.name) == ["Ismaïla Sarr", "Eddie Nketiah"])
        #expect(matchLineupSubstitutionOn(for: bench[0], in: lineup)?.minute == "64'")
        #expect(matchLineupSubstitutionOn(for: bench[1], in: lineup) == nil)
    }

    @Test func lineupBench_showsPlayersBeforeAnySubstitutionAndPreservesIncidentOnlyPlayers() throws {
        let payload = """
        {
          "starting_lineup": [],
          "substitutes": [{ "name": "Eddie Nketiah", "id_player": "434" }],
          "substitutions": []
        }
        """
        let lineup = try JSONDecoder().decode(MatchTeamLineup.self, from: Data(payload.utf8))
        #expect(matchLineupBenchPlayers(in: lineup) == lineup.substitutes)

        let incidentOnlyPayload = """
        {
          "starting_lineup": [],
          "substitutes": [],
          "substitutions": [{
            "minute": "64'",
            "player_off": { "name": "Y. Pino" },
            "player_on": { "name": "I. Sarr", "id_player": "1787" }
          }]
        }
        """
        let incidentOnly = try JSONDecoder().decode(MatchTeamLineup.self, from: Data(incidentOnlyPayload.utf8))
        let bench = matchLineupBenchPlayers(in: incidentOnly)
        #expect(bench.count == 1)
        #expect(bench[0].idPlayer == "1787")
        #expect(matchLineupSubstitutionOn(for: bench[0], in: incidentOnly)?.minute == "64'")
    }

    @Test func matchEventPlayerResolver_usesPlayerIDAcrossBothLineupsForOwnGoals() throws {
        let portraitURL = "https://sports.bzzoiro.com/img/player/12537/"
        let oksanen = MatchLineupPlayer(
            number: 13,
            name: "Jaakko Oksanen",
            idPlayer: "12537",
            positionCategory: "midfielder",
            cutoutURL: portraitURL,
            formationRowIndex: 2,
            formationSlotIndex: 1,
            formationRowSize: 4
        )
        let homeLineup = MatchTeamLineup(
            team: "Kairat Almaty",
            manager: nil,
            formation: "4-4-1-1",
            startingLineup: [oksanen],
            substitutes: [],
            substitutions: []
        )
        let awayLineup = MatchTeamLineup(
            team: "RSC Anderlecht",
            manager: nil,
            formation: "4-3-3",
            startingLineup: [],
            substitutes: [],
            substitutions: []
        )

        let resolved = try #require(
            preferredMatchEventLineupPlayer(
                named: "J. Oksanen",
                idPlayer: "12537",
                primaryLineup: awayLineup,
                secondaryLineup: homeLineup
            )
        )

        #expect(resolved.idPlayer == "12537")
        #expect(resolved.cutoutURL == portraitURL)
    }

    @Test func matchesPageQueryItems_omitCategoryParamsWhenPremierLeagueTeamsOnlyIsOff() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            selectedChannels: PreferencesStore.defaultSelectedChannels,
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .results,
            page: 1,
            pageSize: 120,
            dateRangeQueryItems: [
                URLQueryItem(name: "start", value: "2026-04-01"),
                URLQueryItem(name: "end", value: "2026-04-29")
            ]
        )

        let names = Set(queryItems.map(\.name))
        #expect(!snapshot.effectiveEnglishPremierLeagueTeamsOnly)
        #expect(!snapshot.effectiveMajorUEFAClubGamesEnabled)
        #expect(!snapshot.effectiveHomeNationsFilterEnabled)
        #expect(!snapshot.effectiveMajorTournamentsFilterEnabled)
        #expect(!names.contains("league"))
        #expect(!names.contains("epl_only"))
        #expect(!names.contains("major_uefa"))
        #expect(!names.contains("home_nations"))
        #expect(!names.contains("major_tournaments"))
    }

    @Test func matchesPageQueryItems_useFavouriteViewOptionsWhenMasterFilterIsOn() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            selectedFixtureViewOptionIDs: [FixtureViewOptionID.competition("fa-cup")],
            favouriteFixtureViewOptionIDs: [FixtureViewOptionID.competition("premier-league")],
            selectedChannels: PreferencesStore.defaultSelectedChannels,
            fixtureAllMajorMatchesEnabled: true,
            competitionFilterEnabled: true,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .fixtures,
            page: 1,
            pageSize: 120,
            dateRangeQueryItems: [
                URLQueryItem(name: "start", value: "2026-04-01"),
                URLQueryItem(name: "end", value: "2026-07-31")
            ]
        )

        let names = Set(queryItems.map(\.name))
        #expect(queryItems.contains(URLQueryItem(
            name: "view_option",
            value: FixtureViewOptionID.competition("premier-league")
        )))
        #expect(!queryItems.contains(URLQueryItem(
            name: "view_option",
            value: FixtureViewOptionID.competition("fa-cup")
        )))
        #expect(!names.contains("epl_only"))
        #expect(!names.contains("major_uefa"))
        #expect(!names.contains("home_nations"))
        #expect(!names.contains("major_tournaments"))
    }

    @Test func matchesPageQueryItems_useIndividualCompetitionSelectionWhenAllMajorMatchesIsOff() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["FA Cup"],
            selectedFixtureViewOptionIDs: [FixtureViewOptionID.competition("fa-cup")],
            selectedChannels: [],
            fixtureAllMajorMatchesEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .fixtures,
            page: 1,
            dateRangeQueryItems: []
        )

        #expect(queryItems.contains(URLQueryItem(
            name: "view_option",
            value: FixtureViewOptionID.competition("fa-cup")
        )))
        #expect(!queryItems.contains { $0.name == "league" })
        #expect(!queryItems.contains(URLQueryItem(name: "epl_only", value: "true")))
    }

    @Test func matchesPageQueryItems_omitAllPreferenceFiltersWhenDisabledForRequest() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["Premier League"],
            selectedChannels: ["Sky (all)"],
            competitionFilterEnabled: true,
            channelFilterEnabled: true,
            englishPremierLeagueTeamsOnly: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .fixtures,
            page: 1,
            pageSize: 120,
            dateRangeQueryItems: [
                URLQueryItem(name: "start", value: "2026-04-01"),
                URLQueryItem(name: "end", value: "2026-04-05")
            ],
            includePreferenceFilters: false
        )

        let names = Set(queryItems.map(\.name))
        #expect(!names.contains("league"))
        #expect(!names.contains("channel"))
        #expect(!names.contains("epl_only"))
        #expect(!names.contains("major_uefa"))
        #expect(!names.contains("home_nations"))
        #expect(!names.contains("major_tournaments"))
    }

    @Test func matchesPageQueryItems_applyTeamSelectionsToResultsWithoutLegacyCategoryIntersection() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["Premier League"],
            favouriteFixtureViewOptionIDs: [
                FixtureViewOptionID.competition("premier-league"),
                FixtureViewOptionID.team("watford"),
                FixtureViewOptionID.team("norwich-city"),
            ],
            selectedChannels: [],
            fixtureAllMajorMatchesEnabled: true,
            englishPremierLeagueTeamsOnly: true,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )

        let queryItems = APIClient.matchesPageQueryItems(
            preferences: snapshot,
            mode: .results,
            page: 1,
            dateRangeQueryItems: []
        )
        let viewOptions = queryItems
            .filter { $0.name == "view_option" }
            .compactMap(\.value)

        #expect(viewOptions.contains(FixtureViewOptionID.team("watford")))
        #expect(viewOptions.contains(FixtureViewOptionID.team("norwich-city")))
        #expect(!queryItems.contains { $0.name == "epl_only" })
        #expect(!queryItems.contains { $0.name == "major_uefa" })
        #expect(!queryItems.contains { $0.name == "home_nations" })
        #expect(!queryItems.contains { $0.name == "major_tournaments" })
    }

    @Test func fixtureBrowserSelection_mapsDefaultSelectionsPresentInCatalog() {
        let competitions = [
            CompetitionCatalogEntry(
                id: "la-liga",
                name: "La Liga",
                aliases: ["Spanish La Liga"],
                weight: 47,
                region: "spain",
                logoURL: nil
            ),
        ]

        let selected = FixtureBrowseSelectionResolver.selectedCompetitionIDs(
            selectedLeagues: ["Spanish La Liga"],
            competitions: competitions
        )

        #expect(selected == ["la-liga"])
    }

    @Test func scoresCompetitionAccent_resolvesSupportedCompetitionsAndFallback() {
        #expect(CompetitionAccentRole.resolve(
            competitionID: "premier-league",
            competitionName: "Premier League"
        ) == .premierLeague)
        #expect(CompetitionAccentRole.resolve(
            competitionID: nil,
            competitionName: "Spanish La Liga"
        ) == .laLiga)
        #expect(CompetitionAccentRole.resolve(
            competitionID: "uefa-champions-league",
            competitionName: "UEFA Champions League"
        ) == .championsLeague)
        #expect(CompetitionAccentRole.resolve(
            competitionID: "uefa-europa-conference-league",
            competitionName: "UEFA Conference League"
        ) == .conferenceLeague)
        #expect(CompetitionAccentRole.resolve(
            competitionID: "club-world-cup",
            competitionName: "Club World Cup"
        ) == .standard)
    }

    @Test func fixtureBrowserAutoRefresh_usesLiveAndPendingTodayCadences() {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = .current
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.timeZone = .current
        timeFormatter.dateFormat = "HH:mm"
        let now = Date()
        let today = dateFormatter.string(from: now)
        let currentTime = timeFormatter.string(from: now)

        let live = makeMatch(
            date: today,
            time: currentTime,
            homeScore: 1,
            awayScore: 0,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "84"
        )
        let upcoming = makeMatch(
            date: today,
            time: currentTime,
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )
        let finished = makeMatch(
            date: today,
            time: currentTime,
            homeScore: 2,
            awayScore: 0,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "FT"
        )

        #expect(FixtureBrowseAutoRefreshPolicy.intervalSeconds(
            selectedDateKey: today,
            todayKey: today,
            matches: [live]
        ) == FixtureBrowseAutoRefreshPolicy.liveIntervalSeconds)
        #expect(FixtureBrowseAutoRefreshPolicy.intervalSeconds(
            selectedDateKey: today,
            todayKey: today,
            matches: [upcoming]
        ) == FixtureBrowseAutoRefreshPolicy.pendingTodayIntervalSeconds)
        #expect(FixtureBrowseAutoRefreshPolicy.intervalSeconds(
            selectedDateKey: today,
            todayKey: today,
            matches: [finished]
        ) == FixtureBrowseAutoRefreshPolicy.pendingTodayIntervalSeconds)
    }

    @Test func fixtureBrowserAutoRefresh_refreshesFixtureMembershipPeriodically() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let refreshInterval = FixtureBrowseAutoRefreshPolicy.fixtureMembershipRefreshInterval

        #expect(FixtureBrowseAutoRefreshPolicy.shouldRefreshFixtureMembership(
            bucketFetchedAt: now.addingTimeInterval(-refreshInterval),
            now: now
        ))
        #expect(!FixtureBrowseAutoRefreshPolicy.shouldRefreshFixtureMembership(
            bucketFetchedAt: now.addingTimeInterval(-(refreshInterval - 1)),
            now: now
        ))
    }

    @Test func matchOrderPinning_keepsPreviouslyDisplayedOrderWhileMatchesAreInProgress() {
        let kickoff = liveMatchKickoff()
        let brightonUpcoming = Match(
            date: kickoff.date,
            time: kickoff.time,
            homeTeam: "Brighton & Hove Albion",
            awayTeam: "Aston Villa",
            league: "Premier League",
            tvChannels: []
        )
        let cityUpcoming = Match(
            date: kickoff.date,
            time: kickoff.time,
            homeTeam: "Manchester City",
            awayTeam: "Bournemouth",
            league: "Premier League",
            tvChannels: []
        )
        let initialDay = matchDay(matches: [brightonUpcoming, cityUpcoming])
        var pinning = MatchOrderPinning()

        _ = pinning.stabilize([initialDay], context: "fixtures")

        let cityLive = cityUpcoming.withScore(home: 0, away: 1, status: "43")
        let brightonLive = brightonUpcoming.withScore(home: 4, away: 0, status: "46")
        let regroupedDay = matchDay(matches: [cityLive, brightonLive])
        let stabilized = pinning.stabilize([regroupedDay], context: "fixtures")

        #expect(stabilized[0].leagues[0].matches.map(\.id) == [brightonUpcoming.id, cityUpcoming.id])
        #expect(stabilized[0].leagues[0].matches[0].homeScore == 4)
        #expect(stabilized[0].leagues[0].matches[1].awayScore == 1)
    }

    @Test func matchOrderPinning_releasesOrderAfterInProgressMatchesFinish() {
        let kickoff = liveMatchKickoff()
        let brightonLive = Match(
            date: kickoff.date,
            time: kickoff.time,
            homeTeam: "Brighton & Hove Albion",
            awayTeam: "Aston Villa",
            league: "Premier League",
            tvChannels: [],
            homeScore: 4,
            awayScore: 0,
            scoreStatus: "46"
        )
        let cityLive = Match(
            date: kickoff.date,
            time: kickoff.time,
            homeTeam: "Manchester City",
            awayTeam: "Bournemouth",
            league: "Premier League",
            tvChannels: [],
            homeScore: 0,
            awayScore: 1,
            scoreStatus: "43"
        )
        var pinning = MatchOrderPinning()

        _ = pinning.stabilize([matchDay(matches: [brightonLive, cityLive])], context: "fixtures")

        let brightonFinished = brightonLive.withScore(home: 4, away: 0, status: "FT")
        let cityFinished = cityLive.withScore(home: 2, away: 1, status: "FT")
        let regroupedDay = matchDay(matches: [cityFinished, brightonFinished])
        let stabilized = pinning.stabilize([regroupedDay], context: "fixtures")

        #expect(stabilized[0].leagues[0].matches.map(\.id) == [cityLive.id, brightonLive.id])
    }

    @Test func fixtureBrowserSelection_showsOnlyDatesForSelectedCompetitions() {
        let days = [
            FixtureCalendarDay(
                date: "2026-08-15",
                matchCount: 2,
                topMatchCount: 1,
                hasUnfinished: false,
                topMatchesHaveUnfinished: false,
                competitions: [
                    FixtureCalendarCompetition(id: "premier-league", matchCount: 2, hasUnfinished: false),
                ]
            ),
            FixtureCalendarDay(
                date: "2026-08-22",
                matchCount: 3,
                topMatchCount: 2,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: [
                    FixtureCalendarCompetition(id: "bundesliga", matchCount: 3, hasUnfinished: true),
                ]
            ),
        ]

        let available = FixtureBrowseSelectionResolver.availableDays(
            calendarDays: days,
            topMatchesOnly: false,
            selectedCompetitionIDs: ["bundesliga"]
        )

        #expect(available.map(\.date) == ["2026-08-22"])
    }

    @Test func fixtureBrowserSelection_tvListingsShowsDatesOutsideFixtureFilter() {
        let days = [
            FixtureCalendarDay(
                date: "2026-09-01",
                matchCount: 8,
                topMatchCount: 0,
                hasUnfinished: true,
                topMatchesHaveUnfinished: false,
                competitions: [
                    FixtureCalendarCompetition(
                        id: "championship",
                        matchCount: 8,
                        hasUnfinished: true
                    ),
                ]
            ),
            FixtureCalendarDay(
                date: "2026-09-04",
                matchCount: 4,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: [
                    FixtureCalendarCompetition(
                        id: "premier-league",
                        matchCount: 1,
                        hasUnfinished: true
                    ),
                ]
            ),
        ]

        let fixtureDates = FixtureBrowseSelectionResolver.availableDays(
            calendarDays: days,
            topMatchesOnly: true,
            selectedCompetitionIDs: []
        )
        let tvListingDates = FixtureBrowseSelectionResolver.availableDays(
            calendarDays: days,
            topMatchesOnly: true,
            selectedCompetitionIDs: [],
            showAllMatches: true
        )

        #expect(fixtureDates.map(\.date) == ["2026-09-04"])
        #expect(tvListingDates.map(\.date) == ["2026-09-01", "2026-09-04"])
    }

    @Test func fixtureBrowserSelection_defaultsToNextUnfinishedSelectedDate() {
        let days = [
            FixtureCalendarDay(
                date: "2026-08-15",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: false,
                topMatchesHaveUnfinished: false,
                competitions: [
                    FixtureCalendarCompetition(id: "bundesliga", matchCount: 1, hasUnfinished: false),
                ]
            ),
            FixtureCalendarDay(
                date: "2026-08-22",
                matchCount: 2,
                topMatchCount: 2,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: [
                    FixtureCalendarCompetition(id: "bundesliga", matchCount: 2, hasUnfinished: true),
                ]
            ),
        ]

        let selectedDate = FixtureBrowseSelectionResolver.defaultDateKey(
            from: days,
            todayKey: "2026-08-15",
            topMatchesOnly: false,
            selectedCompetitionIDs: ["bundesliga"]
        )

        #expect(selectedDate == "2026-08-22")
    }

    @Test @MainActor func fixtureBrowserTodayContext_refreshesNextMatchJumpAfterCalendarDayChanges() throws {
        let store = FixtureBrowserStore()
        let calendar = Calendar.current
        let september2 = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 12))
        )
        let september4 = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 12))
        )
        let days = [
            FixtureCalendarDay(
                date: "2026-09-02",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
            FixtureCalendarDay(
                date: "2026-09-04",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
        ]

        func nextMatchDateKey() -> String? {
            FixtureBrowseSelectionResolver.upcomingDateKey(
                from: days,
                todayKey: store.todayDateKey,
                topMatchesOnly: false,
                selectedCompetitionIDs: [],
                selectionApplied: true
            )
        }

        store.refreshToday(now: september2)
        #expect(
            FixtureBrowseSelectionResolver.dateJumpDirection(
                from: "2026-09-04",
                to: nextMatchDateKey()
            ) == .earlier
        )

        store.refreshToday(now: september4)

        #expect(store.todayDateKey == "2026-09-04")
        #expect(nextMatchDateKey() == "2026-09-04")
        #expect(
            FixtureBrowseSelectionResolver.dateJumpDirection(
                from: "2026-09-04",
                to: nextMatchDateKey()
            ) == nil
        )
    }

    @Test func fixtureBrowserNextMatch_ignoresKnownDatesWithoutRelevantMatches() {
        let futureMatch = Match(
            date: "2026-09-04",
            time: "20:00",
            homeTeam: "Ipswich Town",
            awayTeam: "Liverpool",
            league: "Premier League",
            tvChannels: []
        )
        let calendarDays = [
            FixtureCalendarDay(
                date: "2026-09-02",
                matchCount: 8,
                topMatchCount: 2,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
            FixtureCalendarDay(
                date: "2026-09-04",
                matchCount: 6,
                topMatchCount: 2,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
        ]

        #expect(
            !FixtureBrowseSelectionResolver.containsNextScheduledMatch(
                [],
                dateKey: "2026-09-02",
                todayKey: "2026-09-02"
            )
        )
        #expect(
            FixtureBrowseSelectionResolver.containsNextScheduledMatch(
                [futureMatch],
                dateKey: "2026-09-04",
                todayKey: "2026-09-02"
            )
        )
        #expect(
            FixtureBrowseSelectionResolver.availableDays(
                calendarDays: calendarDays,
                topMatchesOnly: false,
                selectedCompetitionIDs: [],
                selectionApplied: true,
                knownMatchCountsByDate: [
                    "2026-09-02": 0,
                    "2026-09-04": 1,
                ]
            ).map(\.date) == ["2026-09-04"]
        )
    }

    @Test func fixtureBrowserNextMatch_doesNotSkipUnknownEarlierDates() {
        let days = ["2026-09-13", "2026-09-15", "2026-09-18", "2026-09-24"].map {
            FixtureCalendarDay(
                date: $0,
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }
        let knownLaterAvailability = FixtureBrowseMatchAvailability(
            matchCount: 1,
            containsNextScheduledMatch: true
        )

        let nextDate = FixtureBrowseSelectionResolver.upcomingDateKey(
            from: days,
            todayKey: "2026-09-13",
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            selectionApplied: true,
            knownAvailability: ["2026-09-24": knownLaterAvailability]
        )

        #expect(nextDate == "2026-09-13")
    }

    @Test func fixtureBrowserCurrentDateJump_targetsTodayWhenAvailable() {
        let days = ["2026-09-13", "2026-09-14", "2026-09-15"].map {
            FixtureCalendarDay(
                date: $0,
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }

        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-09-13",
                todayKey: "2026-09-13",
                availableDays: days
            ) == nil
        )
        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-09-14",
                todayKey: "2026-09-13",
                availableDays: days
            ) == "2026-09-13"
        )
        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-09-15",
                todayKey: "2026-09-13",
                availableDays: days
            ) == "2026-09-13"
        )
    }

    @Test func fixtureBrowserCurrentDateJump_targetsClosestAvailableDate() {
        let days = ["2026-09-30", "2026-10-02"].map {
            FixtureCalendarDay(
                date: $0,
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }

        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-09-30",
                todayKey: "2026-10-01",
                availableDays: days
            ) == "2026-10-02"
        )
        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-09-30",
                todayKey: "2026-10-03",
                availableDays: days
            ) == "2026-10-02"
        )
        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-10-02",
                todayKey: "2026-10-01",
                availableDays: days
            ) == nil
        )
    }

    @Test func fixtureBrowserAvailability_excludesTodayWithoutMatchingFixtures() {
        let days = ["2026-10-26", "2026-10-27"].map {
            FixtureCalendarDay(
                date: $0,
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }
        let available = FixtureBrowseSelectionResolver.availableDays(
            calendarDays: days,
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            selectionApplied: true,
            knownMatchCountsByDate: ["2026-10-26": 0, "2026-10-27": 1]
        )

        #expect(available.map(\.date) == ["2026-10-27"])
        #expect(
            FixtureBrowseSelectionResolver.currentDateJumpTargetKey(
                from: "2026-10-27",
                todayKey: "2026-10-26",
                availableDays: available
            ) == nil
        )
    }

    @Test func fixtureBrowserAvailability_keepsTodaysCachedFilterAfterFreshnessExpires() {
        #expect(FixtureBrowseAvailabilityPlanner.canUseCachedAvailability(
            dateKey: "2026-10-26",
            todayKey: "2026-10-26",
            isFresh: false
        ))
        #expect(!FixtureBrowseAvailabilityPlanner.canUseCachedAvailability(
            dateKey: "2026-10-27",
            todayKey: "2026-10-26",
            isFresh: false
        ))
    }

    @Test func fixtureBrowserAvailability_limitsImmediateWorkToNearbyDates() {
        let days = (1...20).map { day in
            FixtureCalendarDay(
                date: String(format: "2026-09-%02d", day),
                matchCount: 10,
                topMatchCount: 2,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }

        let immediateDateKeys = FixtureBrowseAvailabilityPlanner.immediateDateKeys(
            calendarDays: days,
            selectedDateKey: "2026-09-20",
            todayKey: "2026-09-01",
            selectedDateRadius: 3
        )

        #expect(immediateDateKeys.count == 18)
        #expect(immediateDateKeys.contains("2026-09-01"))
        #expect(immediateDateKeys.contains("2026-09-14"))
        #expect(!immediateDateKeys.contains("2026-09-15"))
        #expect(!immediateDateKeys.contains("2026-09-16"))
        #expect(immediateDateKeys.contains("2026-09-17"))
        #expect(immediateDateKeys.contains("2026-09-20"))
    }

    @Test func matchGroupingPolicy_skipsHiddenAndFixtureBrowserOwnedDatasets() {
        #expect(
            !MatchGroupingPolicy.shouldPrepareFullDataset(
                mode: .fixtures,
                isVisible: true,
                fixtureBrowserOwnsVisibleFixtures: true
            )
        )
        #expect(
            !MatchGroupingPolicy.shouldPrepareFullDataset(
                mode: .results,
                isVisible: false,
                fixtureBrowserOwnsVisibleFixtures: false
            )
        )
        #expect(
            MatchGroupingPolicy.shouldPrepareFullDataset(
                mode: .results,
                isVisible: true,
                fixtureBrowserOwnsVisibleFixtures: false
            )
        )
        #expect(
            MatchGroupingPolicy.shouldPrepareFullDataset(
                mode: .fixtures,
                isVisible: true,
                fixtureBrowserOwnsVisibleFixtures: false
            )
        )
    }

    @Test @MainActor func fixtureBrowseGrouping_preparesOnlySuppliedPages() async {
        let store = MatchesStore()
        let first = makeMatch(
            date: "2026-09-03",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )
        let second = makeMatch(
            date: "2026-09-04",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )
        let snapshot = PreferencesSnapshot(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            selectedChannels: PreferencesStore.defaultSelectedChannels,
            englishPremierLeagueTeamsOnly: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes,
            matchGroupSortOrder: .alphabetical
        )

        let result = await store.groupFixtureBrowsePages(
            filteredMatchesByDate: [first.date: [first], second.date: [second]],
            unfilteredMatchesByDate: [first.date: [first]],
            preferences: snapshot
        )

        #expect(Set(result?.filtered.keys.map { $0 } ?? []) == Set([first.date, second.date]))
        #expect(Set(result?.unfiltered.keys.map { $0 } ?? []) == Set([first.date]))
        #expect(result?.filtered[first.date]?.first?.leagues.first?.matches == [first])
    }

    @Test func fixtureBrowserSelection_mapsFavouriteCompetitionsFromPreferenceDefaults() {
        let competitions = [
            CompetitionCatalogEntry(
                id: "premier-league",
                name: "Premier League",
                aliases: [],
                weight: 50,
                region: "england",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "uefa-champions-league",
                name: "UEFA Champions League",
                aliases: ["Champions League"],
                weight: 49,
                region: "europe",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "la-liga",
                name: "La Liga",
                aliases: [],
                weight: 47,
                region: "spain",
                logoURL: nil
            ),
        ]

        let favouriteIDs = FixtureBrowseSelectionResolver.selectedCompetitionIDs(
            selectedLeagues: PreferencesStore.defaultSelectedLeagues,
            competitions: competitions
        )

        #expect(favouriteIDs == ["premier-league"])
    }

    @Test func fixtureBrowserSelection_resetsToImmediateUpcomingDateAfterAddingCompetition() {
        let days = [
            FixtureCalendarDay(
                date: "2026-08-14",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: false,
                topMatchesHaveUnfinished: false,
                competitions: [
                    FixtureCalendarCompetition(id: "premier-league", matchCount: 1, hasUnfinished: false),
                ]
            ),
            FixtureCalendarDay(
                date: "2026-08-15",
                matchCount: 2,
                topMatchCount: 0,
                hasUnfinished: true,
                topMatchesHaveUnfinished: false,
                competitions: [
                    FixtureCalendarCompetition(id: "la-liga", matchCount: 2, hasUnfinished: true),
                ]
            ),
        ]
        let selectedIDs: Set<String> = ["premier-league", "la-liga"]
        let available = FixtureBrowseSelectionResolver.availableDays(
            calendarDays: days,
            topMatchesOnly: false,
            selectedCompetitionIDs: selectedIDs
        )

        let selectedDate = FixtureBrowseSelectionResolver.defaultDateKey(
            from: available,
            todayKey: "2026-08-15",
            topMatchesOnly: false,
            selectedCompetitionIDs: selectedIDs
        )

        #expect(selectedDate == "2026-08-15")
    }

    @Test func fixtureBrowserSelection_excludesPostponedMatchesWhenPreferenceIsOff() {
        let postponed = makeMatch(
            date: "2026-02-07",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "POSTPONED"
        )

        let hidden = FixtureBrowseSelectionResolver.filterMatches(
            [postponed],
            topMatchesOnly: true,
            selectedCompetitionIDs: [],
            competitions: [],
            includePostponed: false
        )
        let included = FixtureBrowseSelectionResolver.filterMatches(
            [postponed],
            topMatchesOnly: true,
            selectedCompetitionIDs: [],
            competitions: [],
            includePostponed: true
        )

        #expect(hidden.isEmpty)
        #expect(included.map(\.id) == [postponed.id])
    }

    @Test func fixtureBrowserSelection_includesAbandonedMatchesWhenPostponedAreHidden() {
        let abandoned = makeMatch(
            date: "2026-10-24",
            homeScore: 1,
            awayScore: 0,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "ABANDONED"
        )
        let visible = FixtureBrowseSelectionResolver.filterMatches(
            [abandoned],
            topMatchesOnly: true,
            selectedCompetitionIDs: [],
            competitions: [],
            includePostponed: false
        )
        #expect(visible.map(\.id) == [abandoned.id])
        #expect(abandoned.isAbandoned)
        #expect(!abandoned.isFinished)
        #expect(abandoned.extendedMatchStatusText == "Match abandoned")
        #expect(MatchStatusFormatter.preferredStatus(current: "POSTPONED", incoming: "ABANDONED") == "ABANDONED")
    }

    @Test func fixtureBrowserSelection_showAllDoesNotReusePreviousCompetitionFilter() {
        let competitions = [
            CompetitionCatalogEntry(
                id: "premier-league",
                name: "Premier League",
                aliases: [],
                weight: 100,
                region: "england",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "la-liga",
                name: "La Liga",
                aliases: ["Spanish La Liga"],
                weight: 50,
                region: "spain",
                logoURL: nil
            ),
        ]
        let premierLeagueMatch = Match(
            date: "2026-08-22",
            time: "15:00",
            homeTeam: "Arsenal",
            awayTeam: "Chelsea",
            league: "Premier League",
            tvChannels: []
        )
        let laLigaMatch = Match(
            date: "2026-08-22",
            time: "20:00",
            homeTeam: "Barcelona",
            awayTeam: "Valencia",
            league: "La Liga",
            tvChannels: []
        )

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [premierLeagueMatch, laLigaMatch],
            topMatchesOnly: false,
            selectedCompetitionIDs: ["la-liga"],
            competitions: competitions,
            showAllMatches: true,
            includePostponed: false
        )

        #expect(filtered.map(\.id) == [premierLeagueMatch.id, laLigaMatch.id])
    }

    @Test func fixtureBrowserSelection_matchesDerKlassikerOutsideBundesliga() {
        let fixture = Match(
            date: "2026-08-22",
            time: "19:30",
            homeTeam: "Borussia Dortmund",
            awayTeam: "Bayern Munich",
            league: "German Super Cup",
            tvChannels: []
        )

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [fixture],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: [],
            fixtureViewOptionIDs: [FixtureViewOptionID.rivalry("der-klassiker")],
            includePostponed: false
        )

        #expect(filtered.map(\.id) == [fixture.id])
    }

    @Test func fixtureBrowserSelection_includesArbitraryTeamsWithoutTheirCompetition() {
        let watford = Match(
            date: "2026-08-22",
            time: "15:00",
            homeTeam: "Watford",
            awayTeam: "Arsenal",
            league: "FA Cup",
            tvChannels: []
        )
        let norwich = Match(
            date: "2026-08-22",
            time: "15:00",
            homeTeam: "Norwich City",
            awayTeam: "Chelsea",
            league: "EFL Cup",
            tvChannels: []
        )
        let unrelated = Match(
            date: "2026-08-22",
            time: "15:00",
            homeTeam: "Coventry City",
            awayTeam: "Stoke City",
            league: "Championship",
            tvChannels: []
        )

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [watford, norwich, unrelated],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: [],
            fixtureViewOptionIDs: [
                FixtureViewOptionID.team("watford"),
                FixtureViewOptionID.team("norwich-city"),
            ],
            includePostponed: false
        )

        #expect(filtered.map(\.id) == [watford.id, norwich.id])
    }

    @Test func fixtureViewOptions_uefaTeamRulesAreMutuallyExclusiveAndOptional() {
        let competitions: Set<String> = [
            FixtureViewOptionID.competition("uefa-champions-league"),
        ]
        let topTeams = FixtureViewOptionID.toggling(
            FixtureViewOptionID.topUEFAClubs,
            in: competitions
        )
        let premierLeagueTeams = FixtureViewOptionID.toggling(
            FixtureViewOptionID.premierLeagueTeams,
            in: topTeams
        )
        let allTeams = FixtureViewOptionID.toggling(
            FixtureViewOptionID.premierLeagueTeams,
            in: premierLeagueTeams
        )

        #expect(topTeams.contains(FixtureViewOptionID.topUEFAClubs))
        #expect(!premierLeagueTeams.contains(FixtureViewOptionID.topUEFAClubs))
        #expect(premierLeagueTeams.contains(FixtureViewOptionID.premierLeagueTeams))
        #expect(allTeams == competitions)
        #expect(FixtureViewOptionID.premierLeagueMatchesPresetOptionIDs == Set([
            FixtureViewOptionID.competition("premier-league"),
            FixtureViewOptionID.competition("uefa-champions-league"),
            FixtureViewOptionID.competition("uefa-europa-league"),
            FixtureViewOptionID.competition("uefa-conference-league"),
            FixtureViewOptionID.competition("uefa-super-cup"),
            FixtureViewOptionID.premierLeagueTeams,
        ]))
    }

    @Test func fixtureViewOptions_replacingTeamsPreservesCompetitionsAndRules() {
        let premierLeague = FixtureViewOptionID.competition("premier-league")
        let championsLeague = FixtureViewOptionID.competition("uefa-champions-league")
        let rivalry = FixtureViewOptionID.rivalry("el-clasico")
        let existing: Set<String> = [
            premierLeague,
            championsLeague,
            rivalry,
            FixtureViewOptionID.topUEFAClubs,
            FixtureViewOptionID.team("barcelona"),
        ]

        let updated = FixtureViewOptionID.replacingTeams(
            in: existing,
            with: ["millwall", "rangers"]
        )

        #expect(updated.contains(premierLeague))
        #expect(updated.contains(championsLeague))
        #expect(updated.contains(rivalry))
        #expect(updated.contains(FixtureViewOptionID.topUEFAClubs))
        #expect(!updated.contains(FixtureViewOptionID.team("barcelona")))
        #expect(updated.contains(FixtureViewOptionID.team("millwall")))
        #expect(updated.contains(FixtureViewOptionID.team("rangers")))
    }

    @Test func fixtureBrowserSelection_premierLeagueTeamsRuleFiltersSelectedUEFACompetitions() {
        let competitions = [
            CompetitionCatalogEntry(
                id: "uefa-champions-league",
                name: "UEFA Champions League",
                aliases: [],
                weight: 90,
                region: "europe",
                logoURL: nil
            ),
        ]
        let arsenal = Match(
            date: "2026-09-15",
            time: "20:00",
            homeTeam: "Arsenal",
            awayTeam: "Paris Saint-Germain",
            league: "UEFA Champions League",
            tvChannels: []
        )
        let realMadrid = Match(
            date: "2026-09-15",
            time: "20:00",
            homeTeam: "Real Madrid",
            awayTeam: "Paris Saint-Germain",
            league: "UEFA Champions League",
            tvChannels: []
        )
        let options: Set<String> = [
            FixtureViewOptionID.competition("uefa-champions-league"),
            FixtureViewOptionID.premierLeagueTeams,
        ]

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [arsenal, realMadrid],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: competitions,
            fixtureViewOptionIDs: options,
            includePostponed: false,
            premierLeagueTeamMatcher: PremierLeagueTeamMatcher(teams: [
                TeamCatalogEntry(id: "arsenal", name: "Arsenal", aliases: [],
                                 competitionIDs: ["premier-league"], competitionNames: ["Premier League"],
                                 sourceTeamIDs: ["18"])
            ])
        )

        #expect(filtered.map(\.id) == [arsenal.id])
    }

    @Test func fixtureBrowserSelection_premierLeaguePresetIncludesTeamsAcrossCompetitions() {
        let competitions = [
            CompetitionCatalogEntry(
                id: "english-league-cup",
                name: "EFL Cup",
                aliases: ["Carabao Cup"],
                weight: 80,
                region: "england",
                logoURL: nil
            ),
        ]
        let newcastle = Match(
            date: "2026-08-26",
            time: "19:45",
            homeTeam: "Newcastle United",
            awayTeam: "West Bromwich Albion",
            league: "EFL Cup",
            tvChannels: []
        )
        let tottenham = Match(
            date: "2026-08-26",
            time: "19:45",
            homeTeam: "Tottenham Hotspur",
            awayTeam: "Charlton Athletic",
            league: "EFL Cup",
            tvChannels: []
        )
        let everton = Match(
            date: "2026-08-26",
            time: "19:45",
            homeTeam: "Preston North End",
            awayTeam: "Everton",
            league: "EFL Cup",
            tvChannels: []
        )
        let nonPremierLeague = Match(
            date: "2026-08-26",
            time: "19:45",
            homeTeam: "Coventry City",
            awayTeam: "West Bromwich Albion",
            league: "EFL Cup",
            tvChannels: []
        )
        let premierLeagueTeamMatcher = PremierLeagueTeamMatcher(teams: [
            TeamCatalogEntry(
                id: "newcastle-united",
                name: "Newcastle United",
                aliases: ["Newcastle"],
                competitionIDs: ["premier-league"],
                competitionNames: ["Premier League"],
                sourceTeamIDs: []
            ),
            TeamCatalogEntry(
                id: "tottenham-hotspur",
                name: "Tottenham Hotspur",
                aliases: ["Tottenham", "Spurs"],
                competitionIDs: ["premier-league"],
                competitionNames: ["Premier League"],
                sourceTeamIDs: []
            ),
            TeamCatalogEntry(
                id: "everton",
                name: "Everton",
                aliases: [],
                competitionIDs: ["premier-league"],
                competitionNames: ["Premier League"],
                sourceTeamIDs: []
            ),
        ])

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [newcastle, tottenham, everton, nonPremierLeague],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: competitions,
            fixtureViewOptionIDs: FixtureViewOptionID.premierLeagueMatchesPresetOptionIDs,
            includePostponed: false,
            premierLeagueTeamMatcher: premierLeagueTeamMatcher
        )

        #expect(filtered.map(\.id) == [newcastle.id, tottenham.id, everton.id])
    }

    @Test func fixtureBrowserSelection_topTeamsUsesCachedServerDefinition() {
        let competitions = [
            CompetitionCatalogEntry(id: "uefa-conference-league", name: "UEFA Conference League",
                                    aliases: [], weight: 85, region: "europe", logoURL: nil),
            CompetitionCatalogEntry(
                id: "premier-league",
                name: "Premier League",
                aliases: [],
                weight: 110,
                region: "england",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "uefa-champions-league",
                name: "UEFA Champions League",
                aliases: [],
                weight: 100,
                region: "europe",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "uefa-europa-league",
                name: "UEFA Europa League",
                aliases: [],
                weight: 90,
                region: "europe",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "serie-a",
                name: "Serie A",
                aliases: [],
                weight: 80,
                region: "italy",
                logoURL: nil
            ),
            CompetitionCatalogEntry(
                id: "international-friendly",
                name: "International Friendly",
                aliases: [],
                weight: 50,
                region: "international",
                logoURL: nil
            ),
        ]
        let team: (String, [String]) -> TopTeamsPresetTeam = { name, aliases in
            TopTeamsPresetTeam(
                id: name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: name,
                aliases: aliases,
                sourceTeamIDs: [],
                elo: nil,
                countryCode: nil
            )
        }
        let definition = TopTeamsPresetDefinition(
            schemaVersion: 1,
            id: FixtureViewOptionID.topTeamsPreset,
            revision: "test",
            title: "Top teams",
            clubEloThreshold: 1750,
            premierLeagueCompetitionID: "premier-league",
            championsLeagueCompetitionID: "uefa-champions-league",
            otherUEFACompetitionIDs: ["uefa-europa-league", "uefa-conference-league"],
            qualifyingRoundPatterns: ["qualifying", "playoff", "play-off"],
            displaySections: [],
            unconditionalTeams: [team("Republic of Ireland", ["Ireland"])],
            conditionalUEFATeams: [
                TopTeamsPresetTeam(id: "inter", name: "Inter Milan", aliases: ["Inter"],
                                   sourceTeamIDs: ["77"], elo: 1979, countryCode: "ITALY"),
                TopTeamsPresetTeam(id: "hearts", name: "Hearts", aliases: [], sourceTeamIDs: ["231"], elo: 1579, countryCode: "SCO"),
                TopTeamsPresetTeam(id: "watford", name: "Watford", aliases: [], sourceTeamIDs: ["202"], elo: nil, countryCode: "ENG"),
                TopTeamsPresetTeam(id: "norwich-city", name: "Norwich City", aliases: ["Norwich"], sourceTeamIDs: ["209"], elo: nil, countryCode: "ENG"),
                team("Celtic", ["Celtic FC"]),
                team("Juventus", ["Juventus FC"]),
            ],
            majorTeams: [team("Juventus", ["Juventus FC"])],
            updatedAt: nil,
            sources: nil
        )
        let matcher = TopTeamsPresetMatcher(definition: definition.sanitized())
        let roster = PremierLeagueTeamMatcher(teams: [
            TeamCatalogEntry(id: "newcastle-united", name: "Newcastle United", aliases: ["Newcastle"],
                             competitionIDs: ["premier-league"], competitionNames: ["Premier League"], sourceTeamIDs: ["4"]),
        ])
        func fixture(_ name: String, _ id: String?) -> Match {
            Match(date: "2026-12-17", time: "20:00", homeTeam: name, awayTeam: "AGF",
                  homeTeamId: id, awayTeamId: "2372", league: "UEFA Conference League", tvChannels: [])
        }
        let conference = "uefa-conference-league"
        #expect(!matcher.matches(fixture("Inter", "398"), competitionID: conference))
        #expect(matcher.matches(fixture("Different display name", "77"), competitionID: conference))
        #expect(matcher.matches(fixture("Inter", nil), competitionID: conference))
        #expect(matcher.matches(fixture("Celtic FC", "123"), competitionID: conference))
        #expect(!roster.matches(fixture("Newcastle", "3097")))
        #expect(roster.matches(fixture("Newcastle", nil)))
        #expect(roster.matches(fixture("Different display name", "4")))
        func domestic(_ name: String, _ id: String) -> Match {
            Match(date: "2026-12-17", time: "20:00", homeTeam: name, awayTeam: "Opponent",
                  homeTeamId: id, league: "Championship", tvChannels: [])
        }
        let hearts = Match(date: "2026-12-17", time: "20:00", homeTeam: "Pafos", awayTeam: "Hearts",
                           awayTeamId: "231", league: "UEFA Conference League", tvChannels: [])
        let favourites = FixtureBrowseSelectionResolver.filterMatches(
            [fixture("Inter Club d'Escaldes", "398"), fixture("Inter", "398"), hearts,
             domestic("Watford", "202"), domestic("Norwich", "209"), domestic("Norwich", "999")],
            topMatchesOnly: false, selectedCompetitionIDs: [], competitions: competitions,
            fixtureViewOptionIDs: [FixtureViewOptionID.topTeamsPreset, "team:watford", "team:norwich-city"],
            includePostponed: false, topTeamsMatcher: matcher
        )
        #expect(favourites.map(\.homeTeam) == ["Pafos", "Watford", "Norwich"])
        let promotedPremierLeagueTeams = Match(
            date: "2026-08-29", time: "15:00",
            homeTeam: "Coventry City", awayTeam: "Hull City",
            league: "Premier League", tvChannels: []
        )
        let leaguePhase = Match(
            date: "2026-09-16", time: "20:00",
            homeTeam: "Basel", awayTeam: "Young Boys",
            league: "UEFA Champions League", leagueSubcategory: "League Phase",
            tvChannels: []
        )
        let minorQualifier = Match(
            date: "2026-08-20", time: "20:00",
            homeTeam: "Basel", awayTeam: "Young Boys",
            league: "UEFA Champions League Qualifying",
            tvChannels: []
        )
        let ukQualifier = Match(
            date: "2026-08-20", time: "20:00",
            homeTeam: "Celtic", awayTeam: "Basel",
            league: "UEFA Champions League", leagueSubcategory: "Playoff round",
            tvChannels: []
        )
        let majorEuropa = Match(
            date: "2026-10-01", time: "20:00",
            homeTeam: "Juventus", awayTeam: "Basel",
            league: "UEFA Europa League", tvChannels: []
        )
        let majorDomestic = Match(
            date: "2026-10-04", time: "19:45",
            homeTeam: "Juventus", awayTeam: "Udinese",
            league: "Serie A", tvChannels: []
        )
        let ireland = Match(
            date: "2026-10-08", time: "19:45",
            homeTeam: "Ireland", awayTeam: "Japan",
            league: "International Friendly", tvChannels: []
        )

        let filtered = FixtureBrowseSelectionResolver.filterMatches(
            [promotedPremierLeagueTeams, leaguePhase, minorQualifier, ukQualifier, majorEuropa, majorDomestic, ireland],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: competitions,
            fixtureViewOptionIDs: Set([FixtureViewOptionID.topTeamsPreset]),
            includePostponed: false,
            topTeamsMatcher: matcher
        )

        #expect(filtered.map(\.id) == [
            promotedPremierLeagueTeams.id,
            leaguePhase.id,
            ukQualifier.id,
            majorEuropa.id,
            ireland.id,
        ])

        let additiveFiltered = FixtureBrowseSelectionResolver.filterMatches(
            [promotedPremierLeagueTeams, leaguePhase, majorDomestic],
            topMatchesOnly: false,
            selectedCompetitionIDs: [],
            competitions: competitions,
            fixtureViewOptionIDs: Set([
                FixtureViewOptionID.topTeamsPreset,
                FixtureViewOptionID.team("juventus"),
            ]),
            includePostponed: false,
            topTeamsMatcher: matcher
        )

        #expect(additiveFiltered.map(\.id) == [
            promotedPremierLeagueTeams.id,
            leaguePhase.id,
            majorDomestic.id,
        ])
        #expect(definition.reflectedFixtureViewOptionIDs.contains(
            FixtureViewOptionID.competition("premier-league")
        ))
        #expect(definition.reflectedFixtureViewOptionIDs.contains(
            FixtureViewOptionID.team("juventus")
        ))
    }

    @Test func topTeamsPresetSanitizesFalseMatchesAndDuplicateAliases() {
        let team: (String, [String], Double) -> TopTeamsPresetTeam = { name, aliases, elo in
            TopTeamsPresetTeam(
                id: name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: name,
                aliases: aliases,
                sourceTeamIDs: [],
                elo: elo,
                countryCode: nil
            )
        }
        let arsenal = team("Arsenal", [], 2056)
        let falseArsenal = team("FK Arsenal Tivat", ["Arsenal"], 2056)
        let como = team("Como", [], 1753)
        let falseComoros = team("Comoros", ["Como"], 1753)
        let paris = team("Paris Saint-Germain", ["PSG", "Paris SG"], 1955)
        let parisAlias = team("Paris SG", [], 1955)
        let oxfordClubs = [
            TopTeamsPresetTeam(id: "oxford-city", name: "Oxford City", aliases: ["Oxford"],
                               sourceTeamIDs: ["4032"], elo: nil, countryCode: "ENG"),
            TopTeamsPresetTeam(id: "oxford-united", name: "Oxford United", aliases: ["Oxford"],
                               sourceTeamIDs: ["211"], elo: nil, countryCode: "ENG"),
        ]
        let definition = TopTeamsPresetDefinition(
            schemaVersion: 1,
            id: FixtureViewOptionID.topTeamsPreset,
            revision: "test",
            title: "Top teams",
            clubEloThreshold: 1750,
            premierLeagueCompetitionID: "premier-league",
            championsLeagueCompetitionID: "uefa-champions-league",
            otherUEFACompetitionIDs: [],
            qualifyingRoundPatterns: [],
            displaySections: [],
            unconditionalTeams: [],
            conditionalUEFATeams: [arsenal, falseArsenal, como, falseComoros, paris, parisAlias] + oxfordClubs,
            majorTeams: [arsenal, falseArsenal, como, falseComoros, paris, parisAlias],
            updatedAt: nil,
            sources: nil
        )

        let sanitized = definition.sanitized()

        #expect(sanitized.majorTeams.map(\.name) == ["Arsenal", "Como", "Paris Saint-Germain"])
        #expect(sanitized.conditionalUEFATeams == sanitized.majorTeams + oxfordClubs)
        #expect(sanitized.majorTeams.last?.aliases.contains("Paris SG") == true)
    }

    @Test func fixtureBrowserSelection_resolvesSwipeAndNextMatchNavigation() {
        let days = [
            FixtureCalendarDay(
                date: "2026-08-14",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: false,
                topMatchesHaveUnfinished: false,
                competitions: []
            ),
            FixtureCalendarDay(
                date: "2026-08-15",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
            FixtureCalendarDay(
                date: "2026-08-16",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
        ]

        #expect(
            FixtureBrowseSelectionResolver.adjacentDateKey(
                in: days,
                from: "2026-08-15",
                offset: -1
            ) == "2026-08-14"
        )
        #expect(
            FixtureBrowseSelectionResolver.adjacentDateKey(
                in: days,
                from: "2026-08-15",
                offset: 1
            ) == "2026-08-16"
        )
        #expect(
            FixtureBrowseSelectionResolver.dateJumpDirection(
                from: "2026-08-14",
                to: "2026-08-15"
            ) == .later
        )
        #expect(
            FixtureBrowseSelectionResolver.dateJumpDirection(
                from: "2026-08-16",
                to: "2026-08-15"
            ) == .earlier
        )
        #expect(
            FixtureBrowseSelectionResolver.dateJumpDirection(
                from: "2026-08-15",
                to: "2026-08-15"
            ) == nil
        )
        #expect(
            FixtureBrowseSelectionResolver.upcomingDateKey(
                from: Array(days.prefix(1)),
                todayKey: "2026-08-15",
                topMatchesOnly: true,
                selectedCompetitionIDs: []
            ) == nil
        )
    }

    @Test func fixtureBrowserSelection_commitsIntentionalHorizontalDateSwipes() {
        #expect(
            FixtureBrowseSelectionResolver.swipeDateOffset(
                translationWidth: -90,
                translationHeight: 12,
                predictedEndTranslationWidth: -120,
                containerWidth: 390
            ) == 1
        )
        #expect(
            FixtureBrowseSelectionResolver.swipeDateOffset(
                translationWidth: 38,
                translationHeight: 8,
                predictedEndTranslationWidth: 180,
                containerWidth: 390
            ) == -1
        )
        #expect(
            FixtureBrowseSelectionResolver.swipeDateOffset(
                translationWidth: 40,
                translationHeight: 8,
                predictedEndTranslationWidth: 50,
                containerWidth: 390
            ) == nil
        )
        #expect(
            FixtureBrowseSelectionResolver.swipeDateOffset(
                translationWidth: 95,
                translationHeight: 90,
                predictedEndTranslationWidth: 170,
                containerWidth: 390
            ) == nil
        )
    }

    @Test func fixtureBrowserSelection_suppressesMatchTapsOnlyAfterHorizontalIntent() {
        #expect(
            FixtureBrowseSelectionResolver.hasHorizontalSwipeIntent(
                translationWidth: 11,
                translationHeight: 3
            )
        )
        #expect(
            !FixtureBrowseSelectionResolver.hasHorizontalSwipeIntent(
                translationWidth: 7,
                translationHeight: 2
            )
        )
        #expect(
            !FixtureBrowseSelectionResolver.hasHorizontalSwipeIntent(
                translationWidth: 11,
                translationHeight: 18
            )
        )
    }

    @Test func fixtureBrowserPrefetchPlanner_batchesSelectedDateAndNeighboursIntoOneRange() {
        let days = (10...20).map { day in
            FixtureCalendarDay(
                date: String(format: "2026-08-%02d", day),
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            )
        }

        let dateKeys = FixtureBrowsePrefetchPlanner.dateKeys(
            in: days,
            centeredOn: "2026-08-15",
            radius: 3
        )

        #expect(dateKeys == [
            "2026-08-12",
            "2026-08-13",
            "2026-08-14",
            "2026-08-15",
            "2026-08-16",
            "2026-08-17",
            "2026-08-18",
        ])
        #expect(
            FixtureBrowsePrefetchPlanner.range(for: dateKeys) ==
                "2026-08-12"..."2026-08-18"
        )
    }

    @Test func fixtureBrowserPrefetchPlanner_clampsAtCalendarEdges() {
        let days = [
            FixtureCalendarDay(
                date: "2026-08-15",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
            FixtureCalendarDay(
                date: "2026-08-16",
                matchCount: 1,
                topMatchCount: 1,
                hasUnfinished: true,
                topMatchesHaveUnfinished: true,
                competitions: []
            ),
        ]

        #expect(
            FixtureBrowsePrefetchPlanner.dateKeys(
                in: days,
                centeredOn: "2026-08-15",
                radius: 3
            ) == ["2026-08-15", "2026-08-16"]
        )
    }

    @Test func appIconBadgeManager_countsOnlyTodayUnfinishedFixtures() async throws {
        let today = formattedDate(offsetDays: 0)
        let yesterday = formattedDate(offsetDays: -1)
        let tomorrow = formattedDate(offsetDays: 1)

        let matches = [
            makeMatch(date: today, time: "12:30", homeScore: nil, awayScore: nil, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: nil),
            makeMatch(date: today, time: "15:00", homeScore: 1, awayScore: 0, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: "33"),
            makeMatch(date: today, time: "17:30", homeScore: 2, awayScore: 1, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: "FT"),
            makeMatch(date: yesterday, time: "19:45", homeScore: 1, awayScore: 1, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: "FT"),
            makeMatch(date: tomorrow, time: "20:00", homeScore: nil, awayScore: nil, aggregateHomeScore: nil, aggregateAwayScore: nil, scoreStatus: nil)
        ]

        #expect(AppIconBadgeManager.unfinishedFixtureCount(for: matches) == 2)
    }

    @Test func fixturesFilter_excludesStalePreviousDayInProgressMatches() async throws {
        let today = formattedDate(offsetDays: 0)
        let yesterday = formattedDate(offsetDays: -1)

        let liveLateKickoff = makeMatch(
            date: yesterday,
            time: "00:00",
            homeScore: 1,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "77"
        )
        let finishedYesterday = makeMatch(
            date: yesterday,
            time: "19:45",
            homeScore: 2,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "FT"
        )
        let upcomingToday = makeMatch(
            date: today,
            time: "15:00",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )

        let fixtures = MatchesStore.filterMatches(
            [liveLateKickoff, finishedYesterday, upcomingToday],
            for: .fixtures
        )

        #expect(!fixtures.contains(liveLateKickoff))
        #expect(!fixtures.contains(finishedYesterday))
        #expect(fixtures.contains(upcomingToday))
    }

    @Test func withScore_adjustsAggregateByScoreDelta() async throws {
        let match = makeMatch(
            homeScore: 0,
            awayScore: 0,
            aggregateHomeScore: 3,
            aggregateAwayScore: 3
        )

        let updated = match.withScore(home: 1, away: 0, status: "33")

        #expect(updated.homeScore == 1)
        #expect(updated.awayScore == 0)
        #expect(updated.aggregateHomeScore == 4)
        #expect(updated.aggregateAwayScore == 3)
    }

    @Test func withScore_keepsAggregateWhenBaseScoresMissing() async throws {
        let match = makeMatch(
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 3,
            aggregateAwayScore: 3
        )

        let updated = match.withScore(home: 1, away: 0, status: "33")

        #expect(updated.aggregateHomeScore == 3)
        #expect(updated.aggregateAwayScore == 3)
    }

    @Test func matchDecodesServerControlledCompetitionWeight() async throws {
        let data = Data("""
        {
          "date": "2026-07-19",
          "time": "20:00",
          "home_team": "TBC",
          "away_team": "TBC",
          "league": "FIFA World Cup 2026",
          "league_subcategory": "Final",
          "competition_weight": 90,
          "tv_channels": []
        }
        """.utf8)

        let match = try JSONDecoder().decode(Match.self, from: data)

        #expect(match.competitionWeight == 90)
        #expect(match.displayLeague == "FIFA World Cup 2026: Final")
    }

    @Test func matchDetailsDecodesSubstitutionPlayersWithoutShirtNumbers() throws {
        let data = Data("""
        {
          "id": "213528",
          "venue_id": "7",
          "venue_details": {
            "id": "7",
            "name": "Stadium of Light",
            "city": "Sunderland",
            "country": "England",
            "capacity": 48707,
            "built_year": 1969,
            "latitude": 54.91404,
            "longitude": -1.388983,
            "image_url": "https://sports.bzzoiro.com/img/venue/7/"
          },
          "home_goal_scorers": [
            { "player": "J. Guridi", "id_player": "7319", "goal_times": ["52'"] }
          ],
          "team_lineups": {
            "home": {
              "starting_lineup": [],
              "substitutes": [],
              "substitutions": [
                {
                  "minute": "46'",
                  "player_off": { "number": null, "name": "I. Romero", "id_player": "17441" },
                  "player_on": { "number": null, "name": "R. Ure", "id_player": "15972" }
                }
              ]
            }
          }
        }
        """.utf8)

        let details = try JSONDecoder().decode(MatchDetailsPayload.self, from: data)
        let substitution = try #require(details.teamLineups?.home?.substitutions.first)

        #expect(details.homeGoalScorers.first?.player == "J. Guridi")
        #expect(details.homeGoalScorers.first?.idPlayer == "7319")
        #expect(details.venueDetails?.name == "Stadium of Light")
        #expect(details.venueDetails?.capacity == 48707)
        #expect(details.venueDetails?.builtYear == 1969)
        #expect(substitution.playerOff.number == nil)
        #expect(substitution.playerOff.idPlayer == "17441")
        #expect(substitution.playerOn.number == nil)
        #expect(substitution.playerOn.idPlayer == "15972")
    }

    @Test func withDetails_preservesFinishedStatusWhenDetailsRegressToLiveMinute() async throws {
        let match = makeMatch(
            homeScore: 2,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "FT"
        )

        let updated = match.withDetails(
            makeDetailsPayload(scoreStatus: "90+7")
        )

        #expect(updated.scoreStatus == "FT")
    }

    @Test func withDetails_upgradesFirstHalfStoppageTimeToHalfTime() async throws {
        let match = makeMatch(
            homeScore: 0,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "45+5"
        )

        let updated = match.withDetails(
            makeDetailsPayload(scoreStatus: "HT")
        )

        #expect(updated.scoreStatus == "HT")
    }

    @Test func withLiveState_updatesScoreWithoutDiscardingExistingIncidents() throws {
        let scorer = MatchGoalScorer(player: "A. Forward", goalTimes: ["12'"])
        let match = Match(
            date: "2026-02-24",
            time: "17:45",
            homeTeam: "Atletico Madrid",
            awayTeam: "Club Brugge",
            league: "UEFA Champions League",
            matchDetailsID: "c8r1zve354lt",
            tvChannels: [],
            homeScore: 1,
            awayScore: 0,
            scoreStatus: "75",
            homeGoalScorers: [scorer]
        )
        let data = Data("""
        {
          "id": "c8r1zve354lt",
          "date": "2026-02-24",
          "time": "17:45",
          "league": "UEFA Champions League",
          "home_team": "Atletico Madrid",
          "away_team": "Club Brugge",
          "home_score": 2,
          "away_score": 0,
          "score_status": "84",
          "in_progress": true
        }
        """.utf8)
        let state = try JSONDecoder().decode(MatchDetailsPayload.self, from: data)

        let updated = match.withLiveState(state)

        #expect(updated.homeScore == 2)
        #expect(updated.awayScore == 0)
        #expect(updated.scoreStatus == "84")
        #expect(updated.homeGoalScorers == [scorer])
    }

    @Test func compactFixtureLayout_allowsBroadcastLogoForUpcomingMatchWithUnknownStatus() async throws {
        let match = makeMatch(
            date: "",
            time: "14:30",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "scheduled"
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixtureLayout_allowsBroadcastLogoForUpcomingMatchWithoutScores() async throws {
        let match = makeMatch(
            date: formattedDate(offsetDays: 1),
            time: "18:30",
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func filterMatches_fixturesAllowCanonicalNonBbcSources() async throws {
        let fixtures = [
            makeMatch(
                date: formattedDate(offsetDays: 0),
                homeScore: nil,
                awayScore: nil,
                aggregateHomeScore: nil,
                aggregateAwayScore: nil,
                scoreStatus: nil,
                matchDetailsID: nil,
                hasBbcSource: false
            ),
            makeMatch(
                date: formattedDate(offsetDays: 0),
                homeScore: nil,
                awayScore: nil,
                aggregateHomeScore: nil,
                aggregateAwayScore: nil,
                scoreStatus: nil,
                matchDetailsID: nil,
                hasBbcSource: true
            )
        ]

        let filtered = MatchesStore.filterMatches(fixtures, for: .fixtures)

        #expect(filtered.count == 2)
        #expect(filtered.contains { !$0.hasBbcMatchEntry })
        #expect(filtered.contains { $0.hasBbcMatchEntry })
    }

    @Test func filterMatches_resultsDoNotRequireBbcMatchEntry() async throws {
        let results = [
            makeMatch(
                date: formattedDate(offsetDays: -1),
                homeScore: 2,
                awayScore: 1,
                aggregateHomeScore: nil,
                aggregateAwayScore: nil,
                scoreStatus: "FT",
                matchDetailsID: nil
            )
        ]

        let filtered = MatchesStore.filterMatches(results, for: .results)

        #expect(filtered.count == 1)
    }

    @Test func applyPreferenceFilters_fixtures_doesNotReapplyServerCompetitionSelectionLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: [],
            selectedChannels: [],
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: 1),
                time: "20:00",
                homeTeam: "Arsenal",
                awayTeam: "Real Madrid",
                league: "UEFA Champions League",
                matchDetailsID: "premteam",
                hasBbcSource: true,
                tvChannels: []
            ),
            Match(
                date: formattedDate(offsetDays: 1),
                time: "20:00",
                homeTeam: "Real Madrid",
                awayTeam: "Barcelona",
                league: "La Liga",
                matchDetailsID: "nonpremteam",
                hasBbcSource: true,
                tvChannels: []
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .fixtures
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["premteam", "nonpremteam"])
    }

    @Test func applyPreferenceFilters_fixtures_doesNotReapplyServerCategorySelectionLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: [],
            selectedChannels: [],
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: 9),
                time: "20:00",
                homeTeam: "Arsenal",
                awayTeam: "Sporting CP",
                league: "UEFA Champions League Quarter-Final 2nd Leg",
                leagueSubcategory: "Quarter-finals",
                matchDetailsID: "arsenalucl",
                hasBbcSource: true,
                tvChannels: []
            ),
            Match(
                date: formattedDate(offsetDays: 9),
                time: "19:45",
                homeTeam: "AFC Wimbledon",
                awayTeam: "Stockport County",
                league: "League One",
                matchDetailsID: "leagueone",
                hasBbcSource: true,
                tvChannels: []
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .fixtures
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["arsenalucl", "leagueone"])
    }

    @Test func applyPreferenceFilters_fixtures_doesNotReapplyServerLeagueSelectionLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["UEFA Champions League"],
            selectedChannels: [],
            competitionFilterEnabled: true,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: false,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: 9),
                time: "20:00",
                homeTeam: "Arsenal",
                awayTeam: "Sporting CP",
                league: "UEFA Champions League Quarter-Final 2nd Leg",
                leagueSubcategory: "Quarter-finals",
                matchDetailsID: "arsenalucl",
                hasBbcSource: true,
                tvChannels: []
            ),
            Match(
                date: formattedDate(offsetDays: 9),
                time: "20:00",
                homeTeam: "Sevilla",
                awayTeam: "Valencia",
                league: "La Liga",
                matchDetailsID: "laliga",
                hasBbcSource: true,
                tvChannels: []
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .fixtures
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["arsenalucl", "laliga"])
    }

    @Test func applyPreferenceFilters_results_showAllCompetitionsWhenFiltersAreOff() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["UEFA Champions League"],
            selectedChannels: [],
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: true,
            homeNationsFilterEnabled: true,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: -2),
                time: "20:00",
                homeTeam: "Manchester United",
                awayTeam: "Brentford",
                league: "Premier League",
                matchDetailsID: "manutdbrentford",
                hasBbcSource: true,
                tvChannels: [],
                homeScore: 2,
                awayScore: 1,
                scoreStatus: "FT"
            ),
            Match(
                date: formattedDate(offsetDays: -2),
                time: "20:00",
                homeTeam: "PSG",
                awayTeam: "Bayern Munich",
                league: "UEFA Champions League",
                leagueSubcategory: "Semi-finals",
                matchDetailsID: "psgbayern",
                hasBbcSource: true,
                tvChannels: [],
                homeScore: 5,
                awayScore: 4,
                scoreStatus: "FT"
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .results
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["manutdbrentford", "psgbayern"])
    }

    @Test func applyPreferenceFilters_results_doesNotReapplyServerCompetitionSelectionLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: ["Premier League"],
            selectedChannels: [],
            competitionFilterEnabled: true,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: false,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: -2),
                time: "20:00",
                homeTeam: "Manchester United",
                awayTeam: "Brentford",
                league: "Premier League",
                matchDetailsID: "manutdbrentford",
                hasBbcSource: true,
                tvChannels: [],
                homeScore: 2,
                awayScore: 1,
                scoreStatus: "FT"
            ),
            Match(
                date: formattedDate(offsetDays: -2),
                time: "20:00",
                homeTeam: "PSG",
                awayTeam: "Bayern Munich",
                league: "UEFA Champions League",
                matchDetailsID: "psgbayern",
                hasBbcSource: true,
                tvChannels: [],
                homeScore: 5,
                awayScore: 4,
                scoreStatus: "FT"
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .results
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["manutdbrentford", "psgbayern"])
    }

    @Test func applyPreferenceFilters_results_usesCurrentPremierLeagueRosterForPreset() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: [],
            selectedFixtureViewOptionIDs:
                FixtureViewOptionID.premierLeagueMatchesPresetOptionIDs.sorted(),
            selectedChannels: [],
            fixtureAllMajorMatchesEnabled: false,
            competitionFilterEnabled: true,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: false,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let currentRoster = PremierLeagueTeamMatcher(teams: [
            TeamCatalogEntry(
                id: "arsenal",
                name: "Arsenal",
                aliases: ["Arsenal FC"],
                competitionIDs: ["premier-league"],
                competitionNames: ["Premier League"],
                sourceTeamIDs: ["18"]
            ),
        ])
        let matches = [
            Match(
                date: formattedDate(offsetDays: -2),
                time: "15:00",
                homeTeam: "Arsenal",
                awayTeam: "Watford",
                league: "FA Cup",
                matchDetailsID: "12345",
                tvChannels: [],
                homeScore: 2,
                awayScore: 0,
                scoreStatus: "FT"
            ),
            Match(
                date: formattedDate(offsetDays: -2),
                time: "15:00",
                homeTeam: "West Ham United",
                awayTeam: "Wolverhampton Wanderers",
                league: "Championship",
                matchDetailsID: "12346",
                tvChannels: [],
                homeScore: 4,
                awayScore: 2,
                scoreStatus: "FT"
            ),
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .results,
            premierLeagueTeamMatcher: currentRoster
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["12345"])
    }

    @Test func applyPreferenceFilters_results_emptySelectionDoesNotHideServerResultsLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: [],
            selectedChannels: [],
            competitionFilterEnabled: true,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: false,
            majorUEFAClubGamesEnabled: false,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: false,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: -2),
                time: "20:00",
                homeTeam: "Manchester United",
                awayTeam: "Brentford",
                league: "Premier League",
                matchDetailsID: "manutdbrentford",
                hasBbcSource: true,
                tvChannels: [],
                homeScore: 2,
                awayScore: 1,
                scoreStatus: "FT"
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .results
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["manutdbrentford"])
    }

    @Test func applyPreferenceFilters_fixtures_doesNotReapplyServerTournamentSelectionLocally() async throws {
        let snapshot = PreferencesSnapshot(
            selectedLeagues: [],
            selectedChannels: [],
            competitionFilterEnabled: false,
            channelFilterEnabled: false,
            englishPremierLeagueTeamsOnly: true,
            homeNationsFilterEnabled: false,
            majorTournamentsFilterEnabled: true,
            apiBaseURL: PreferencesStore.defaultApiBaseURL,
            refreshIntervalMinutes: PreferencesStore.defaultRefreshIntervalMinutes
        )
        let matches = [
            Match(
                date: formattedDate(offsetDays: 2),
                time: "20:00",
                homeTeam: "TBC",
                awayTeam: "TBC",
                league: "FIFA World Cup",
                leagueSubcategory: "Final",
                matchDetailsID: "worldcupfinal",
                hasBbcSource: true,
                tvChannels: []
            ),
            Match(
                date: formattedDate(offsetDays: 2),
                time: "20:00",
                homeTeam: "England",
                awayTeam: "France",
                league: "UEFA European Championship 2028",
                matchDetailsID: "major",
                hasBbcSource: true,
                tvChannels: []
            ),
            Match(
                date: formattedDate(offsetDays: 2),
                time: "20:00",
                homeTeam: "Brazil",
                awayTeam: "Argentina",
                league: "FIFA World Cup Qualifying - South America",
                matchDetailsID: "qualifying",
                hasBbcSource: true,
                tvChannels: []
            )
        ]

        let filtered = MatchesStore.applyPreferenceFilters(
            to: matches,
            snapshot: snapshot,
            mode: .fixtures
        )

        #expect(filtered.compactMap(\.matchDetailsID) == ["worldcupfinal", "major", "qualifying"])
    }

    @Test func hasBbcMatchEntry_acceptsLegacyBbcSportWebsiteChannel() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "15:00",
            homeTeam: "Arsenal",
            awayTeam: "Chelsea",
            league: "Premier League",
            matchDetailsID: nil,
            hasBbcSource: nil,
            tvChannels: [
                TvChannel(name: "Sky Sports Main Event"),
                TvChannel(name: "BBC Sport Website")
            ]
        )

        #expect(match.hasBbcMatchEntry)
    }

    @Test func matchStatusFormatter_prefersHalfTimeOverFirstHalfStoppageTime() async throws {
        #expect(MatchStatusFormatter.preferredStatus(current: "45+5", incoming: "HT") == "HT")
        #expect(MatchStatusFormatter.preferredStatus(current: "HT", incoming: "45+5") == "HT")
        #expect(MatchStatusFormatter.preferredStatus(current: "47", incoming: "HT") == "47")
    }

    @Test func matchStatusFormatter_onlyAnimatesActivePlay() {
        for status in ["HT", " ht ", "FT", "AET", "PENS", "POSTPONED", "15:00", "", "SUSPENDED"] {
            #expect(!MatchStatusFormatter.isActivelyPlaying(status))
        }
        for status in ["1H", "2H", "LIVE", "INPLAY", "ET", "23'", "45+5", "ET 101'", "P 3-2"] {
            #expect(MatchStatusFormatter.isActivelyPlaying(status))
        }
        // Half-time still needs live data refreshes even though its badge is static.
        #expect(MatchStatusFormatter.isInProgress("HT"))
    }

    @Test func matchStatusFormatter_formatsExtraTimeMinutes() async throws {
        #expect(MatchStatusFormatter.displayValue(for: "ET 101") == "ET 101'")
        #expect(MatchStatusFormatter.isInProgress("ET 101"))
        #expect(MatchStatusFormatter.isExtraTimeInProgress("ET 101"))
        #expect(MatchStatusFormatter.parseMatchTimeMinutes("ET 101") == 101)
    }

    @Test func kickoffUpdateSurvivesCachingAndDisappearsWhenPlayStarts() throws {
        let fixture = makeMatch(homeScore: nil, awayScore: nil, aggregateHomeScore: nil,
                                aggregateAwayScore: nil, scoreStatus: "DELAYED")
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(fixture)) as? [String: Any])
        json["kickoff_update"] = ["time_source": ["source": "Club", "url": "https://example.org/update", "published_at": "2026-12-05T15:45:00Z"],
                                  "reason": "Team coach delayed", "source": "Sky Sports",
                                  "url": "https://www.skysports.com/football", "published_at": "2026-12-05T12:54:00Z",
                                  "revised_kickoff_at": "2026-12-05T16:35:00.000Z"] as [String: Any]
        let match = try JSONDecoder().decode(Match.self, from: JSONSerialization.data(withJSONObject: json))
        let cached = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(match))
        let update = try #require(cached.visibleKickoffUpdate)
        #expect(update.timeSource?.sourceURL?.host == "example.org")
        #expect(update.attribution.sourceURL?.host == "www.skysports.com")
        #expect(update.revised?.ISO8601Format() == "2026-12-05T16:35:00Z")
        #expect(update.attribution.published != nil)
        #expect(cached != fixture)
        json["id"] = fixture.matchDetailsID
        json["in_progress"] = false
        let refresh = try JSONDecoder().decode(MatchDetailsPayload.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(fixture.withLiveState(refresh).visibleKickoffUpdate == update)
        var changed = try #require(json["kickoff_update"] as? [String: Any])
        changed["revised_kickoff_at"] = "2026-12-05T17:00:00Z"
        json["kickoff_update"] = changed
        let revision = try JSONDecoder().decode(MatchDetailsPayload.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(cached.withLiveState(revision).visibleKickoffUpdate?.revisedKickoffAt == "2026-12-05T17:00:00Z")
        json.removeValue(forKey: "kickoff_update")
        let partial = try JSONDecoder().decode(MatchDetailsPayload.self, from: JSONSerialization.data(withJSONObject: json))
        let hydrated = cached.withDetails(partial, partialState: true)
        #expect(hydrated.visibleKickoffUpdate == update)
        #expect(hydrated.withLiveState(partial).withLiveState(partial).visibleKickoffUpdate == update)
        #expect(cached.withDetails(partial).visibleKickoffUpdate == nil)

        json["score_status"] = "1"
        json["home_score"] = 0
        json["away_score"] = 0
        let started = try JSONDecoder().decode(MatchDetailsPayload.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(cached.withLiveState(started).visibleKickoffUpdate == nil)
        #expect(cached.withScore(home: 0, away: 0, status: "1").visibleKickoffUpdate == nil)
    }

    @Test func delayedKickoffRequiresNoEvidenceOfPlay() {
        let kickoff = Date(timeIntervalSince1970: 1_800_000_000)
        func status(_ raw: String?, _ seconds: Double = 900, scored: Bool = false) -> String? {
            MatchStatusFormatter.stabilizedStatus(raw, kickoff: kickoff, hasScore: scored,
                                                  now: kickoff.addingTimeInterval(seconds))
        }
        #expect(status("LIVE", 899) == nil)
        #expect(status("LIVE") == "DELAYED")
        #expect(status(nil) == "DELAYED")
        #expect(status("NS", 7200) == "DELAYED")
        #expect(status("POSTPONED", -60) == "POSTPONED")
        #expect(status("LIVE", scored: true) == "LIVE")
        #expect(status("1") == "1")
        #expect(status("HT") == "HT")
        #expect(status("FT") == "FT")
        #expect(status("ABANDONED") == "ABANDONED")
    }

    @Test func stabilizedScoreStatus_clampsOverdueLiveMatchesToFullTime() async throws {
        let match = makeMatch(
            date: "2026-03-07",
            time: "15:00",
            homeScore: 1,
            awayScore: 0,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "90+7"
        )
        let kickoff = try #require(match.dateTime)
        let now = kickoff.addingTimeInterval((3.5 * 60 * 60) + 60)

        #expect(match.stabilizedScoreStatus(now: now) == "FT")
    }

    @Test func winnerSummaryText_formatsPenaltyShootoutWinners() async throws {
        let match = Match(
            date: "2026-03-01",
            time: "19:45",
            homeTeam: "West Ham United",
            awayTeam: "Brentford",
            league: "FA Cup",
            tvChannels: [],
            homeScore: 1,
            awayScore: 1,
            scoreStatus: "AET",
            penaltyResult: "West Ham United win 5-3 on penalties"
        )

        #expect(match.winnerSummaryText == "West Ham United won 5-3 on penalties")
    }

    @Test func displayScoreStatus_formatsHomeAwayPenaltyTallyForHomeWinner() async throws {
        let match = Match(
            date: "2026-03-01",
            time: "19:45",
            homeTeam: "West Ham United",
            awayTeam: "Brentford",
            league: "FA Cup",
            tvChannels: [],
            homeScore: 1,
            awayScore: 1,
            scoreStatus: "AET",
            penaltyResult: "West Ham United win 5-3 on penalties"
        )

        #expect(match.displayScoreStatus == "P 5-3")
    }

    @Test func displayScoreStatus_formatsHomeAwayPenaltyTallyForAwayWinner() async throws {
        let match = Match(
            date: "2026-04-18",
            time: "20:00",
            homeTeam: "Atlético Madrid",
            awayTeam: "Real Sociedad",
            league: "Copa del Rey",
            tvChannels: [],
            homeScore: 2,
            awayScore: 2,
            scoreStatus: "AET",
            penaltyResult: "Real Sociedad win 4 - 3 on penalties"
        )

        #expect(match.displayScoreStatus == "P 3-4")
        #expect(match.winnerSummaryText == "Real Sociedad won 4-3 on penalties")
    }

    @Test func winnerSummaryText_formatsAggregateWinners() async throws {
        let match = Match(
            date: "2026-02-25",
            time: "20:00",
            homeTeam: "Paris Saint-Germain",
            awayTeam: "Monaco",
            league: "UEFA Champions League",
            leagueSubcategory: "Knockout Round Play-offs",
            tvChannels: [],
            homeScore: 2,
            awayScore: 2,
            aggregateHomeScore: 5,
            aggregateAwayScore: 4,
            scoreStatus: "FT"
        )

        #expect(match.winnerSummaryText == "Paris Saint-Germain win 5 - 4 on aggregate")
    }

    @Test func upcomingScorelessFixture_showsAggregateBracketScoresInline() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Aston Villa",
            awayTeam: "Lille",
            league: "UEFA Europa League",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 1,
            aggregateAwayScore: 0,
            scoreStatus: nil
        )

        #expect(match.shouldShowAggregateBracketScoresInline)
    }

    @Test func upcomingScorelessFixture_hidesPlaceholderAggregateBracketScores() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Aston Villa",
            awayTeam: "Lille",
            league: "UEFA Europa League",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 0,
            aggregateAwayScore: 0,
            scoreStatus: nil
        )

        #expect(!match.shouldShowAggregateBracketScoresInline)
    }

    @Test func upcomingScorelessFixture_showsKnownZeroAggregateBracketScoresInline() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "17:45",
            homeTeam: "AEK Larnaca",
            awayTeam: "Crystal Palace",
            league: "UEFA Conference League",
            leagueSubcategory: "Last 16",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 0,
            aggregateAwayScore: 0,
            firstLegHomeScore: 0,
            firstLegAwayScore: 0,
            scoreStatus: nil
        )

        #expect(match.shouldShowAggregateBracketScoresInline)
        #expect(match.aggregateSummaryText == "Agg: 0-0")
    }

    @Test func upcomingScorelessFixture_usesFirstLegScoresWhenAggregateIsMissing() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Semi-finals",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            firstLegHomeScore: 2,
            firstLegAwayScore: 0,
            scoreStatus: nil
        )

        #expect(match.shouldShowAggregateBracketScoresInline)
        #expect(match.resolvedAggregateHomeScore == 2)
        #expect(match.resolvedAggregateAwayScore == 0)
        #expect(match.aggregateSummaryText == "Agg: 2-0")
    }

    @Test func withScore_derivesAggregateFromFirstLegWhenAggregateIsMissing() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Liverpool",
            awayTeam: "Paris Saint-Germain",
            league: "UEFA Champions League",
            leagueSubcategory: "Semi-finals",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            firstLegHomeScore: 0,
            firstLegAwayScore: 2,
            scoreStatus: nil
        )

        let updated = match.withScore(home: 1, away: 0, status: "12'")

        #expect(updated.aggregateHomeScore == 1)
        #expect(updated.aggregateAwayScore == 2)
        #expect(updated.aggregateSummaryText == "Agg: 1-2")
    }

    @Test func compactFixtureBroadcast_allowsLogoWhenAggregateBracketsShow() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 2,
            aggregateAwayScore: 0,
            scoreStatus: nil
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixtureBroadcast_allowsLogoForStandardPreKickoffFixtures() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Arsenal",
            awayTeam: "Sporting CP",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixtureBroadcast_allowsLogoForUnfinishedMatchWithoutChannels() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "15:00",
            homeTeam: "Leeds United",
            awayTeam: "Wolverhampton Wanderers",
            league: "Premier League",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: nil
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixtureBroadcast_allowsLogoForPostponedFixtures() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "14:00",
            homeTeam: "Burnley",
            awayTeam: "Manchester City",
            league: "Premier League",
            tvChannels: [TvChannel(name: "Sky Sports Main Event")],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "POSTPONED"
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixtureRating_followsMatchLifecycleAndPreference() {
        let index = MatchWatchabilityIndex(
            score: 58, tier: "good_watch", stars: 3, confidence: 0.94,
            modelVersion: "v6", components: []
        )
        for status in [nil, "80'", "FT", "AET", "ABANDONED"] as [String?] {
            let match = Match(
                date: formattedDate(offsetDays: 0), time: "17:45",
                homeTeam: "FC Thun", awayTeam: "Hearts", league: "UEFA Conference League",
                watchabilityIndex: index,
                tvChannels: [TvChannel(name: "TNT Sports 3")],
                scoreStatus: status
            )
            let row = MatchRow(match: match, showWatchabilityRating: true)
            let shouldShow = status == nil || status == "80'"
            #expect((row.compactWatchabilityIndex != nil) == shouldShow)
            #expect(MatchRow.shouldShowCompactBroadcastLogo(for: match) == shouldShow)
            #expect(MatchRow(match: match, showWatchabilityRating: false).compactWatchabilityIndex == nil)
            // Hiding the compact row must not remove the detail-screen rating or channels.
            #expect(match.watchabilityIndex == index)
            #expect(match.tvChannels.count == 1)
        }
    }

    @Test func compactFixtureBroadcast_hidesLogoForFullTimeFixtures() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "19:45",
            homeTeam: "Chelsea",
            awayTeam: "Leeds United",
            league: "FA Cup",
            tvChannels: [TvChannel(name: "BBC One")],
            homeScore: 2,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "FT"
        )

        #expect(!MatchRow.shouldShowCompactBroadcastLogo(for: match))
    }

    @Test func compactFixtureBroadcast_hidesLogoForAfterExtraTimeFixtures() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Inter Milan",
            awayTeam: "Napoli",
            league: "Coppa Italia",
            tvChannels: [TvChannel(name: "TNT Sports 2")],
            homeScore: 3,
            awayScore: 2,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "AET"
        )

        #expect(!MatchRow.shouldShowCompactBroadcastLogo(for: match))
    }

    @Test func compactFixtureBroadcast_allowsLogoForLiveFixtures() async throws {
        let kickoff = liveMatchKickoff()
        let match = Match(
            date: kickoff.date,
            time: kickoff.time,
            homeTeam: "Brentford",
            awayTeam: "Fulham",
            league: "Premier League",
            tvChannels: [TvChannel(name: "Sky Sports")],
            homeScore: 1,
            awayScore: 0,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "38'"
        )

        #expect(
            MatchRow.shouldShowCompactBroadcastLogo(for: match)
        )
    }

    @Test func compactFixture_showsInlineAggregateBracketsForLiveMatches() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: 1,
            awayScore: 0,
            aggregateHomeScore: 3,
            aggregateAwayScore: 2,
            scoreStatus: "38'"
        )

        #expect(
            MatchRow.shouldShowInlineAggregateBrackets(
                match: match,
                layoutStyle: .compactFixture,
                showsFinishedInlineAggregateBrackets: false
            )
        )
    }

    @Test func compactFixture_showsInlineAggregateBracketsForFinishedMatches() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: 1,
            awayScore: 2,
            aggregateHomeScore: 3,
            aggregateAwayScore: 2,
            scoreStatus: "FT"
        )

        #expect(
            MatchRow.shouldShowInlineAggregateBrackets(
                match: match,
                layoutStyle: .compactFixture,
                showsFinishedInlineAggregateBrackets: false
            )
        )
    }

    @Test func standardMatchRow_showsInlineAggregateBracketsWhenEnabledForResults() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: 1,
            awayScore: 2,
            aggregateHomeScore: 3,
            aggregateAwayScore: 2,
            scoreStatus: "FT"
        )

        #expect(
            MatchRow.shouldShowInlineAggregateBrackets(
                match: match,
                layoutStyle: .standard,
                showsFinishedInlineAggregateBrackets: true
            )
        )
    }

    @Test func standardMatchRow_keepsFinishedAggregateOutOfInlineBracketsByDefault() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "20:00",
            homeTeam: "Atletico Madrid",
            awayTeam: "Barcelona",
            league: "UEFA Champions League",
            leagueSubcategory: "Quarter-finals",
            tvChannels: [TvChannel(name: "TNT Sports 1")],
            homeScore: 1,
            awayScore: 2,
            aggregateHomeScore: 3,
            aggregateAwayScore: 2,
            scoreStatus: "FT"
        )

        #expect(
            !MatchRow.shouldShowInlineAggregateBrackets(
                match: match,
                layoutStyle: .standard,
                showsFinishedInlineAggregateBrackets: false
            )
        )
    }

    @Test func withDetails_preservesAggregateForUpcomingScorelessFixture() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "17:45",
            homeTeam: "Midtjylland",
            awayTeam: "Nottingham Forest",
            league: "UEFA Europa League",
            leagueSubcategory: "Last 16",
            detailsURL: "https://www.bbc.co.uk/sport/football/live/c8r1zve354lt",
            matchDetailsID: "c8r1zve354lt",
            tvChannels: [],
            homeScore: nil,
            awayScore: nil,
            aggregateHomeScore: 1,
            aggregateAwayScore: 0,
            firstLegHomeScore: 1,
            firstLegAwayScore: 0,
            scoreStatus: nil
        )

        let payload: [String: Any?] = [
            "id": "c8r1zve354lt",
            "details_url": "https://www.bbc.co.uk/sport/football/live/c8r1zve354lt",
            "date": formattedDate(offsetDays: 0),
            "time": "17:45",
            "league": "UEFA Europa League",
            "home_team": "Midtjylland",
            "away_team": "Nottingham Forest",
            "home_score": nil,
            "away_score": nil,
            "aggregate_home_score": 1,
            "aggregate_away_score": 0,
            "first_leg_home_score": 1,
            "first_leg_away_score": 0,
            "score_status": nil,
            "home_goal_scorers": [],
            "away_goal_scorers": [],
            "home_assists": [],
            "away_assists": [],
            "home_red_cards": [],
            "away_red_cards": [],
            "penalty_result": nil,
            "in_progress": false,
            "updated_at": "2026-03-19T01:42:59.740Z",
        ]
        let data = try JSONSerialization.data(withJSONObject: payload.compactMapValues { $0 })
        let details = try JSONDecoder().decode(MatchDetailsPayload.self, from: data)

        let merged = match.withDetails(details)

        #expect(merged.homeScore == nil)
        #expect(merged.awayScore == nil)
        #expect(merged.aggregateHomeScore == 1)
        #expect(merged.aggregateAwayScore == 0)
        #expect(merged.firstLegHomeScore == 1)
        #expect(merged.firstLegAwayScore == 0)
        #expect(merged.shouldShowAggregateBracketScoresInline)
    }

    @Test func winnerSummaryText_formatsExtraTimeWinners() async throws {
        let match = Match(
            date: "2026-03-01",
            time: "20:00",
            homeTeam: "Chelsea",
            awayTeam: "Liverpool",
            league: "FA Cup",
            tvChannels: [],
            homeScore: 2,
            awayScore: 1,
            scoreStatus: "AET"
        )

        #expect(match.winnerSummaryText == "Chelsea won after extra time")
    }

    @Test func winnerSummaryText_usesAggregateWinnerAfterExtraTime() async throws {
        let match = Match(
            date: "2026-03-01",
            time: "20:00",
            homeTeam: "Chelsea",
            awayTeam: "Liverpool",
            league: "UEFA Champions League",
            tvChannels: [],
            homeScore: 1,
            awayScore: 1,
            aggregateHomeScore: 3,
            aggregateAwayScore: 2,
            scoreStatus: "AET"
        )

        #expect(match.winnerSummaryText == "Chelsea won 3-2 on aggregate after extra time")
    }

    @Test func extendedMatchStatusText_describesLiveExtraTime() async throws {
        let match = Match(
            date: "2099-03-01",
            time: "20:00",
            homeTeam: "Chelsea",
            awayTeam: "Liverpool",
            league: "FA Cup",
            tvChannels: [],
            homeScore: 1,
            awayScore: 1,
            scoreStatus: "ET 101"
        )

        #expect(match.displayScoreStatus == "ET 101'")
        #expect(match.isExtraTimeInProgress)
        #expect(match.extendedMatchStatusText == "Extra time being played")
        #expect(match.winnerSummaryText == nil)
    }

    @Test @MainActor func mergeRefreshedMatches_preservesTerminalStateAcrossResetRefresh() async throws {
        let existing = makeMatch(
            date: "2026-03-07",
            time: "15:00",
            homeScore: 2,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "FT"
        )
        let incoming = makeMatch(
            date: "2026-03-07",
            time: "15:00",
            homeScore: 2,
            awayScore: 1,
            aggregateHomeScore: nil,
            aggregateAwayScore: nil,
            scoreStatus: "90+7"
        )

        let merged = MatchesStore.mergeRefreshedMatches(existing: [existing], incoming: [incoming])

        #expect(merged.count == 1)
        #expect(merged[0].scoreStatus == "FT")
    }

    @Test func matchScoreResolver_applyScores_acceptsHalfTimeAfterFirstHalfStoppageTime() async throws {
        let match = Match(
            date: formattedDate(offsetDays: 0),
            time: "17:30",
            homeTeam: "Chelsea",
            awayTeam: "Newcastle United",
            league: "Premier League",
            tvChannels: [],
            homeScore: 0,
            awayScore: 1,
            scoreStatus: "45+5"
        )

        let updated = MatchScoreResolver.applyScores(
            to: [match],
            using: [makeBbcMatch(
                homeTeam: "Chelsea",
                awayTeam: "Newcastle United",
                homeScore: 0,
                awayScore: 1,
                matchTime: "HT"
            )]
        )

        #expect(updated.count == 1)
        #expect(updated[0].scoreStatus == "HT")
    }

    @Test func fantasySquadDisplayData_matchSquadSection_splitsStartersAndBenchByTeam() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 29,
            gameweekTitle: "GW29",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: false,
            hasFixturesPlayedToday: false,
            isEstimatedScore: false,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [
                makeFantasyPlayer(
                    elementID: 1,
                    pickPosition: 1,
                    positionType: .goalkeeper,
                    displayName: "Trafford",
                    fullName: "James Trafford",
                    teamName: "Burnley"
                )
            ],
            defenders: [],
            midfielders: [
                makeFantasyPlayer(
                    elementID: 2,
                    pickPosition: 6,
                    positionType: .midfielder,
                    displayName: "Brownhill",
                    fullName: "Josh Brownhill",
                    teamName: "Burnley"
                ),
                makeFantasyPlayer(
                    elementID: 3,
                    pickPosition: 7,
                    positionType: .midfielder,
                    displayName: "Saka",
                    fullName: "Bukayo Saka",
                    teamName: "Arsenal"
                )
            ],
            forwards: [],
            bench: [
                makeFantasyPlayer(
                    elementID: 4,
                    pickPosition: 12,
                    positionType: .goalkeeper,
                    displayName: "Foster",
                    fullName: "Mark Flekken Foster",
                    teamName: "Burnley"
                ),
                makeFantasyPlayer(
                    elementID: 5,
                    pickPosition: 13,
                    positionType: .defender,
                    displayName: "Mykolenko",
                    fullName: "Vitalii Mykolenko",
                    teamName: "Everton"
                )
            ]
        )

        let section = squad.matchSquadSection(forTeamName: "Burnley")

        #expect(section?.teamName == "Burnley")
        #expect(section?.starters.map(\.displayName) == ["Trafford", "Brownhill"])
        #expect(section?.bench.map(\.displayName) == ["Foster"])
    }

    @Test func fantasyMatchPointsPhase_usesMatchStatusBeforeGameweekStatus() {
        #expect(
            fantasyMatchPointsPhase(
                isMatchInProgress: false,
                isMatchFinished: false,
                squadScorePhase: .provisional
            ) == .expected
        )
        #expect(
            fantasyMatchPointsPhase(
                isMatchInProgress: true,
                isMatchFinished: false,
                squadScorePhase: .expected
            ) == .provisional
        )
        #expect(
            fantasyMatchPointsPhase(
                isMatchInProgress: false,
                isMatchFinished: true,
                squadScorePhase: .provisional
            ) == .provisional
        )
        #expect(
            fantasyMatchPointsPhase(
                isMatchInProgress: false,
                isMatchFinished: true,
                squadScorePhase: .final
            ) == .final
        )
    }

    @Test func fantasyMatchPointsPhase_alwaysUsesPointsColumnHeading() {
        #expect(FantasyMatchPointsPhase.expected.columnTitle == "Points")
        #expect(FantasyMatchPointsPhase.provisional.columnTitle == "Points")
        #expect(FantasyMatchPointsPhase.final.columnTitle == "Points")
        #expect(FantasyMatchPointsPhase.expected.statusTitle == "Expected")
        #expect(FantasyMatchPointsPhase.provisional.statusTitle == "Provisional")
        #expect(FantasyMatchPointsPhase.final.statusTitle == "Final")
    }

    @Test func fantasyMatchShortPlayerName_usesFPLDisplayName() {
        #expect(
            fantasyMatchShortPlayerName(
                displayName: "João Pedro",
                fullName: "João Pedro Junqueira de Jesus"
            ) == "J. Pedro"
        )
        #expect(
            fantasyMatchShortPlayerName(
                displayName: "Salah",
                fullName: "Mohamed Salah"
            ) == "M. Salah"
        )
        #expect(
            fantasyMatchShortPlayerName(
                displayName: "Haaland",
                fullName: "Erling Haaland"
            ) == "E. Haaland"
        )
        #expect(
            fantasyMatchShortPlayerName(
                displayName: "Gabriel",
                fullName: "Gabriel Magalhães"
            ) == "Gabriel"
        )
    }

    @Test func fantasyMatchPlayers_sortByDisplayedPointsDescendingWithStableTies() {
        let players = [
            makeFantasyPlayer(
                elementID: 1,
                pickPosition: 7,
                positionType: .midfielder,
                displayName: "Two",
                fullName: "Player Two",
                teamName: "Arsenal"
            ),
            makeFantasyPlayer(
                elementID: 2,
                pickPosition: 8,
                positionType: .midfielder,
                displayName: "Missing",
                fullName: "Player Missing",
                teamName: "Arsenal"
            ),
            makeFantasyPlayer(
                elementID: 3,
                pickPosition: 5,
                positionType: .midfielder,
                displayName: "High A",
                fullName: "Player High A",
                teamName: "Chelsea"
            ),
            makeFantasyPlayer(
                elementID: 4,
                pickPosition: 6,
                positionType: .midfielder,
                displayName: "High B",
                fullName: "Player High B",
                teamName: "Chelsea"
            )
        ]
        func points(for player: FantasyDisplayPlayer) -> Double? {
            switch player.elementID {
            case 1: return 2.1
            case 2: return nil
            case 3, 4: return 7.5
            default: return nil
            }
        }

        let sorted = players.sorted {
            fantasyMatchPlayerPrecedes(
                $0,
                points: points(for: $0),
                $1,
                points: points(for: $1)
            )
        }

        #expect(sorted.map(\.elementID) == [3, 4, 1, 2])
    }

    @Test func fantasyMatchPointsTotal_sumsManagerContributionsAndRequiresCompleteXP() {
        let captain = makeFantasyPlayer(
            elementID: 1,
            pickPosition: 1,
            positionType: .forward,
            displayName: "Captain",
            fullName: "Test Captain",
            teamName: "Liverpool",
            rawPoints: 4,
            appliedPoints: 8,
            displayPoints: 8,
            multiplier: 2,
            isCaptain: true,
            expectedPointsThisGameweek: 5.25
        )
        let benchPlayer = makeFantasyPlayer(
            elementID: 2,
            pickPosition: 12,
            positionType: .defender,
            displayName: "Bench",
            fullName: "Test Bench Player",
            teamName: "Everton",
            rawPoints: 8,
            appliedPoints: 0,
            displayPoints: 8,
            multiplier: 0,
            expectedPointsThisGameweek: 2.75
        )

        #expect(
            fantasyMatchPointsValue(
                phase: .expected,
                expectedPoints: 10.5,
                points: 8
            ) == 10.5
        )
        #expect(
            fantasyMatchPointsValue(
                phase: .provisional,
                expectedPoints: 10.5,
                points: 8
            ) == 8
        )
        #expect(fantasyMatchPointsTotal([10.5, 0]) == 10.5)
        #expect(fantasyMatchPointsTotal([10.5, nil]) == nil)
    }

    @Test func fantasyEffectivePlayerContributions_transfersTripleCaptainMultiplierToViceCaptain() {
        let squad = FantasySquadDisplayData(
            gameweekID: 30,
            gameweekTitle: "GW30",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: true,
            hasFixturesPlayedToday: false,
            isEstimatedScore: true,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [],
            defenders: [],
            midfielders: [
                makeFantasyPlayer(
                    elementID: 1,
                    pickPosition: 5,
                    positionType: .midfielder,
                    displayName: "Captain",
                    fullName: "Test Captain",
                    teamName: "Liverpool",
                    hasStartedFixtureThisGameweek: true,
                    hasUpcomingFixtureThisGameweek: false,
                    multiplier: 3,
                    isCaptain: true
                ),
                makeFantasyPlayer(
                    elementID: 2,
                    pickPosition: 6,
                    positionType: .midfielder,
                    displayName: "Vice",
                    fullName: "Test Vice Captain",
                    teamName: "Arsenal",
                    hasStartedFixtureThisGameweek: true,
                    hasUpcomingFixtureThisGameweek: false,
                    minutesPlayed: 90,
                    rawPoints: 5,
                    appliedPoints: 5,
                    displayPoints: 5,
                    isViceCaptain: true
                )
            ],
            forwards: [],
            bench: []
        )

        #expect(
            squad.effectivePlayerContributions.first(where: { $0.elementID == 2 })?.points == 15
        )
        #expect(squad.effectivePlayerMultipliersByElementID[2] == 3)
    }

    @Test func fantasyLiveElement_resolvesPointsForOneFixture() {
        let liveElement = FantasyLiveElement(
            id: 1,
            stats: FantasyLiveStats(
                totalPoints: 7,
                minutes: 90,
                goalsScored: 0,
                assists: 0,
                yellowCards: 0,
                redCards: 0
            ),
            explain: [
                FantasyLiveFixtureExplanation(
                    fixture: 101,
                    stats: [
                        FantasyLiveFixtureStat(points: 2, pointsModification: nil),
                        FantasyLiveFixtureStat(points: 4, pointsModification: 1)
                    ]
                )
            ]
        )

        #expect(liveElement.points(forFixtureID: 101) == 7)
        #expect(liveElement.points(forFixtureID: 102) == nil)
    }

    @Test func fantasyLiveElement_decodesPayloadWithoutExplain() throws {
        let payload = #"{"id":1,"stats":{"total_points":2}}"#
        let liveElement = try JSONDecoder().decode(
            FantasyLiveElement.self,
            from: Data(payload.utf8)
        )

        #expect(liveElement.stats.totalPoints == 2)
        #expect(liveElement.explain.isEmpty)
    }

    @Test func fantasyLiveScoring_recalculatesChelseaPlayersFromLiveMatchEvents() {
        let joaoPedro = makeFantasyPlayer(
            elementID: 165,
            pickPosition: 11,
            positionType: .forward,
            displayName: "João Pedro",
            fullName: "João Pedro Junqueira de Jesus",
            teamName: "Chelsea"
        )
        let rogers = makeFantasyPlayer(
            elementID: 40,
            pickPosition: 6,
            positionType: .midfielder,
            displayName: "Rogers",
            fullName: "Morgan Rogers",
            teamName: "Chelsea"
        )
        let joaoLineupPlayer = MatchLineupPlayer(
            number: 20,
            name: "João Pedro",
            positionCategory: "forward",
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let rogersLineupPlayer = MatchLineupPlayer(
            number: 27,
            name: "M. Rogers",
            positionCategory: "midfielder",
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let match = Match(
            date: "2026-08-30",
            time: "14:00",
            homeTeam: "Chelsea",
            awayTeam: "Brighton & Hove Albion",
            league: "Premier League",
            tvChannels: [],
            homeScore: 3,
            awayScore: 1,
            scoreStatus: "HT",
            homeGoalScorers: [
                MatchGoalScorer(player: "Pedro", goalTimes: ["32"])
            ],
            homeAssists: [
                MatchAssistProvider(player: "M. Rogers", assistTimes: ["14"])
            ],
            teamLineups: MatchTeamLineups(
                home: MatchTeamLineup(
                    team: "Chelsea",
                    manager: nil,
                    formation: nil,
                    startingLineup: [joaoLineupPlayer, rogersLineupPlayer],
                    substitutes: [],
                    substitutions: []
                ),
                away: nil
            )
        )
        let joaoLive = FantasyLiveElement(
            id: 165,
            stats: FantasyLiveStats(
                totalPoints: 1,
                minutes: 45,
                goalsScored: 0,
                assists: 0,
                yellowCards: 0,
                redCards: 0,
                goalsConceded: 0,
                bonus: 0,
                bps: 35
            ),
            explain: [
                FantasyLiveFixtureExplanation(
                    fixture: 16,
                    stats: [
                        FantasyLiveFixtureStat(identifier: "minutes", points: 1, value: 45, pointsModification: 0),
                        FantasyLiveFixtureStat(identifier: "bps", points: 0, value: 35, pointsModification: 0)
                    ]
                )
            ]
        )
        let rogersLive = FantasyLiveElement(
            id: 40,
            stats: FantasyLiveStats(
                totalPoints: 5,
                minutes: 45,
                goalsScored: 0,
                assists: 1,
                yellowCards: 0,
                redCards: 0,
                cleanSheets: 1,
                goalsConceded: 0,
                bps: 18
            )
        )
        let provisionalBonus = FantasyProvisionalBonusResolver.bonusByElementID(
            bpsByElementID: [joaoLive.id: 35, rogersLive.id: 18]
        )

        let joaoScore = FantasyLiveScoringEngine.score(
            player: joaoPedro,
            liveElement: joaoLive,
            fixtureID: 16,
            hasSingleGameweekFixture: true,
            match: match,
            isHomeTeam: true,
            provisionalBonus: provisionalBonus[joaoLive.id]
        )
        let rogersScore = FantasyLiveScoringEngine.score(
            player: rogers,
            liveElement: rogersLive,
            fixtureID: 16,
            hasSingleGameweekFixture: true,
            match: match,
            isHomeTeam: true
        )

        #expect(joaoScore.appearance == 1)
        #expect(joaoScore.goals == 4)
        #expect(joaoScore.bonus == 3)
        #expect(joaoScore.total == 8)
        #expect(rogersScore.appearance == 1)
        #expect(rogersScore.assists == 3)
        #expect(rogersScore.cleanSheet == 0)
        #expect(rogersScore.total == 4)
    }

    @Test func fantasyLiveScoring_identifiesPlayerSubstitutedOffByAbbreviatedName() {
        let tzolis = makeFantasyPlayer(
            elementID: 101,
            pickPosition: 7,
            positionType: .midfielder,
            displayName: "Tzolis",
            fullName: "Christos Tzolis",
            teamName: "Arsenal",
            hasStartedFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: true
        )
        let lineup = MatchTeamLineup(
            team: "Arsenal",
            manager: nil,
            formation: "4-3-3",
            startingLineup: [],
            substitutes: [],
            substitutions: [
                MatchLineupSubstitution(
                    minute: "46'",
                    playerOff: MatchLineupPlayer(
                        number: 7,
                        name: "C. Tzolis",
                        positionCategory: "midfielder",
                        formationRowIndex: nil,
                        formationSlotIndex: nil,
                        formationRowSize: nil
                    ),
                    playerOn: MatchLineupPlayer(
                        number: 10,
                        name: "E. Eze",
                        positionCategory: "midfielder",
                        formationRowIndex: nil,
                        formationSlotIndex: nil,
                        formationRowSize: nil
                    )
                )
            ]
        )

        #expect(!FantasyLiveScoringEngine.isOnPitch(player: tzolis, lineup: lineup))
        #expect(FantasyLiveScoringEngine.hasBeenSubstitutedOff(player: tzolis, lineup: lineup))
        #expect(
            !FantasyLiveScoringEngine.hasBeenSubstitutedOff(
                player: makeFantasyPlayer(
                    elementID: 102,
                    pickPosition: 8,
                    positionType: .midfielder,
                    displayName: "Saka",
                    fullName: "Bukayo Saka",
                    teamName: "Arsenal"
                ),
                lineup: lineup
            )
        )
    }

    @Test func fantasyProvisionalBonusResolver_handlesTiesUsingFPLRules() {
        #expect(
            FantasyProvisionalBonusResolver.bonusByElementID(
                bpsByElementID: [1: 30, 2: 30, 3: 24, 4: 10]
            ) == [1: 3, 2: 3, 3: 1]
        )
        #expect(
            FantasyProvisionalBonusResolver.bonusByElementID(
                bpsByElementID: [1: 30, 2: 24, 3: 24, 4: 10]
            ) == [1: 3, 2: 2, 3: 2]
        )
    }

    @Test func fantasyFixtureMatchesMatch_requiresTeamsAndKickoff() {
        let kickoff = Date(timeIntervalSince1970: 1_778_000_000)
        let fixture = FantasyFixture(
            id: 101,
            event: 30,
            teamH: 1,
            teamA: 2,
            kickoffTime: nil,
            started: false,
            finished: false,
            finishedProvisional: false
        )

        #expect(
            fantasyFixtureMatchesMatch(
                fixture,
                homeTeamID: 1,
                awayTeamID: 2,
                fixtureKickoff: kickoff,
                matchKickoff: kickoff.addingTimeInterval(60)
            )
        )
        #expect(
            !fantasyFixtureMatchesMatch(
                fixture,
                homeTeamID: 2,
                awayTeamID: 1,
                fixtureKickoff: kickoff,
                matchKickoff: kickoff
            )
        )
        #expect(
            !fantasyFixtureMatchesMatch(
                fixture,
                homeTeamID: 1,
                awayTeamID: 2,
                fixtureKickoff: kickoff,
                matchKickoff: kickoff.addingTimeInterval(24 * 60 * 60)
            )
        )
    }

    @Test func fantasyMatchHistoryStore_persistsTeamsByManagerSeasonAndGameweek() async throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let firstStore = FantasyMatchHistoryStore(rootDirectory: rootDirectory)
        await firstStore.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 1,
                seasonStartYear: 2026,
                elementID: 101,
                teamID: 1,
                dataChecked: true,
                points: 6
            )
        )
        await firstStore.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 2,
                seasonStartYear: 2026,
                elementID: 202,
                teamID: 2,
                dataChecked: true,
                points: 9
            )
        )
        await firstStore.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 1,
                seasonStartYear: 2027,
                elementID: 303,
                teamID: 2,
                dataChecked: true,
                points: 4
            )
        )

        let reloadedStore = FantasyMatchHistoryStore(rootDirectory: rootDirectory)
        let records = await reloadedStore.loadRecords(managerEntryID: 42)

        #expect(records.count == 3)
        #expect(
            records.first(where: { $0.seasonKey == "2026-2027" && $0.gameweek.id == 1 })?
                .picksResponse.picks.first?.element == 101
        )
        #expect(
            records.first(where: { $0.seasonKey == "2026-2027" && $0.gameweek.id == 2 })?
                .picksResponse.picks.first?.element == 202
        )
        #expect(
            records.first(where: { $0.seasonKey == "2027-2028" && $0.gameweek.id == 1 })?
                .picksResponse.picks.first?.element == 303
        )
        #expect(
            records.first(where: { $0.gameweek.id == 2 })?
                .liveResponse.elements.first?.points(forFixtureID: 1_002) == 9
        )
        #expect(records.allSatisfy { $0.liveResponse.elements.count == 1 })
        let otherManagerRecords = await reloadedStore.loadRecords(managerEntryID: 99)
        #expect(otherManagerRecords.isEmpty)
    }

    @Test func fantasyMatchHistoryStore_neverRegressesFinalFixturePoints() async throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let store = FantasyMatchHistoryStore(rootDirectory: rootDirectory)
        await store.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 3,
                seasonStartYear: 2026,
                elementID: 101,
                teamID: 1,
                dataChecked: true,
                points: 12
            )
        )
        await store.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 3,
                seasonStartYear: 2026,
                elementID: 999,
                teamID: 2,
                dataChecked: false,
                points: nil
            )
        )

        let record = await store.loadRecords(managerEntryID: 42).first
        #expect(record?.isFinal == true)
        #expect(record?.picksResponse.picks.first?.element == 101)
        #expect(record?.liveResponse.elements.first?.points(forFixtureID: 1_003) == 12)
    }

    @Test func fantasyMatchHistoryStore_freezesFinalSquadMetadataAcrossTransfers() async throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let store = FantasyMatchHistoryStore(rootDirectory: rootDirectory)
        await store.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 3,
                seasonStartYear: 2026,
                elementID: 101,
                teamID: 1,
                dataChecked: true,
                points: 12
            )
        )
        await store.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 3,
                seasonStartYear: 2026,
                elementID: 101,
                teamID: 2,
                dataChecked: true,
                points: 13
            )
        )
        await store.save(
            makeFantasyHistoryRecord(
                managerEntryID: 42,
                gameweekID: 3,
                seasonStartYear: 2026,
                elementID: 202,
                teamID: 2,
                dataChecked: true,
                points: 7
            )
        )

        let record = await store.loadRecords(managerEntryID: 42).first
        #expect(record?.picksResponse.picks.first?.element == 101)
        #expect(record?.bootstrap.elements.first?.team == 1)
        #expect(record?.liveResponse.elements.first?.points(forFixtureID: 1_003) == 13)
    }

    @Test func fantasySelectedPlayerSelection_keepsHistoricalGameweek() {
        let player = makeFantasyPlayer(
            elementID: 101,
            pickPosition: 4,
            positionType: .defender,
            displayName: "Gabriel",
            fullName: "Gabriel Magalhães",
            teamName: "Arsenal"
        )
        let selection = FantasySelectedPlayerSelection(
            player: player,
            gameweekID: 8,
            seasonKey: "2025-2026"
        )

        #expect(selection.player.elementID == 101)
        #expect(selection.gameweekID == 8)
        #expect(selection.seasonKey == "2025-2026")
        #expect(
            !fantasyPlayerDetailsAreAvailable(
                selectionSeasonKey: selection.seasonKey,
                activeSeasonKey: "2026-2027"
            )
        )
        #expect(
            fantasyPlayerDetailsAreAvailable(
                selectionSeasonKey: "2026-2027",
                activeSeasonKey: "2026-2027"
            )
        )
    }

    @Test func fantasySquadBuilder_countsBenchBoostBenchPointsInCurrentScore() async throws {
        let gameweek = FantasyGameweek(
            id: 30,
            name: "Gameweek 30",
            isCurrent: true,
            isNext: false,
            finished: false,
            deadlineTime: "2026-03-14T11:00:00Z"
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [
                makeFantasyBootstrapElement(id: 1, team: 1, elementType: 1, webName: "Keeper A"),
                makeFantasyBootstrapElement(id: 2, team: 1, elementType: 2, webName: "Def A"),
                makeFantasyBootstrapElement(id: 3, team: 1, elementType: 2, webName: "Def B"),
                makeFantasyBootstrapElement(id: 4, team: 1, elementType: 2, webName: "Def C"),
                makeFantasyBootstrapElement(id: 5, team: 1, elementType: 3, webName: "Mid A"),
                makeFantasyBootstrapElement(id: 6, team: 1, elementType: 3, webName: "Mid B"),
                makeFantasyBootstrapElement(id: 7, team: 1, elementType: 3, webName: "Mid C"),
                makeFantasyBootstrapElement(id: 8, team: 1, elementType: 4, webName: "Fwd A"),
                makeFantasyBootstrapElement(id: 9, team: 1, elementType: 4, webName: "Fwd B"),
                makeFantasyBootstrapElement(id: 10, team: 1, elementType: 3, webName: "Mid D"),
                makeFantasyBootstrapElement(id: 11, team: 1, elementType: 2, webName: "Def D"),
                makeFantasyBootstrapElement(id: 12, team: 2, elementType: 1, webName: "Keeper B"),
                makeFantasyBootstrapElement(id: 13, team: 2, elementType: 2, webName: "Bench Def"),
                makeFantasyBootstrapElement(id: 14, team: 2, elementType: 3, webName: "Bench Mid"),
                makeFantasyBootstrapElement(id: 15, team: 2, elementType: 4, webName: "Bench Fwd")
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Everton", shortName: "EVE")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 1, singularName: "Goalkeeper", singularNameShort: "GKP"),
                FantasyBootstrapElementType(id: 2, singularName: "Defender", singularNameShort: "DEF"),
                FantasyBootstrapElementType(id: 3, singularName: "Midfielder", singularNameShort: "MID"),
                FantasyBootstrapElementType(id: 4, singularName: "Forward", singularNameShort: "FWD")
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [
                makeFantasyPick(element: 1, position: 1, elementType: 1),
                makeFantasyPick(element: 2, position: 2, elementType: 2),
                makeFantasyPick(element: 3, position: 3, elementType: 2),
                makeFantasyPick(element: 4, position: 4, elementType: 2),
                makeFantasyPick(element: 5, position: 5, elementType: 3),
                makeFantasyPick(element: 6, position: 6, elementType: 3),
                makeFantasyPick(element: 7, position: 7, elementType: 3),
                makeFantasyPick(element: 8, position: 8, elementType: 4),
                makeFantasyPick(element: 9, position: 9, elementType: 4),
                makeFantasyPick(element: 10, position: 10, elementType: 3),
                makeFantasyPick(element: 11, position: 11, elementType: 2),
                makeFantasyPick(element: 12, position: 12, elementType: 1),
                makeFantasyPick(element: 13, position: 13, elementType: 2),
                makeFantasyPick(element: 14, position: 14, elementType: 3),
                makeFantasyPick(element: 15, position: 15, elementType: 4)
            ],
            entryHistory: FantasyEntryHistory(
                event: 30,
                points: 7,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 11
            ),
            activeChipCodes: ["bboost"]
        )
        let liveResponse = FantasyEventLiveResponse(
            elements: [
                makeLiveElement(id: 1, points: 0),
                makeLiveElement(id: 2, points: 0),
                makeLiveElement(id: 3, points: 0),
                makeLiveElement(id: 4, points: 0),
                makeLiveElement(id: 5, points: 2),
                makeLiveElement(id: 6, points: 3),
                makeLiveElement(id: 7, points: 2),
                makeLiveElement(id: 8, points: 0),
                makeLiveElement(id: 9, points: 0),
                makeLiveElement(id: 10, points: 0),
                makeLiveElement(id: 11, points: 0),
                makeLiveElement(id: 12, points: 0),
                makeLiveElement(id: 13, points: 8),
                makeLiveElement(id: 14, points: 3),
                makeLiveElement(id: 15, points: 0)
            ]
        )
        let fixtures = [
            FantasyFixture(
                id: 101,
                event: 30,
                teamH: 1,
                teamA: 2,
                kickoffTime: "2026-03-14T15:00:00Z",
                started: true,
                finished: false,
                finishedProvisional: false
            )
        ]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: liveResponse,
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap,
            now: Date(timeIntervalSince1970: 1_773_571_200)
        )

        #expect(squad.hasBenchBoostActive)
        #expect(squad.resolvedCurrentScore == 18)
        #expect(squad.resolvedCurrentScoreDisplay == "18*")
        #expect(squad.activeChipSummaryText == "Active chip: Bench Boost")
        #expect(
            squad.effectivePlayerContributions.contains {
                $0.elementID == 13 && $0.points == 8
            }
        )
        #expect(
            squad.effectivePlayerContributions.contains {
                $0.elementID == 14 && $0.points == 3
            }
        )
    }

    @Test func fantasySquadBuilder_usesLivePointsOnceAnyGameweekFixtureStarts() {
        let gameweek = FantasyGameweek(
            id: 2,
            name: "Gameweek 2",
            isCurrent: true,
            isNext: false,
            finished: false,
            dataChecked: false,
            deadlineTime: "2026-08-28T17:30:00Z"
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [
                makeFantasyBootstrapElement(
                    id: 101,
                    team: 3,
                    elementType: 3,
                    webName: "Live Player"
                )
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Everton", shortName: "EVE"),
                FantasyBootstrapTeam(id: 3, name: "Liverpool", shortName: "LIV")
            ],
            elementTypes: [
                FantasyBootstrapElementType(
                    id: 3,
                    singularName: "Midfielder",
                    singularNameShort: "MID"
                )
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [makeFantasyPick(element: 101, position: 1, elementType: 3)],
            entryHistory: FantasyEntryHistory(
                event: 2,
                points: 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: nil
            )
        )
        let fixtures = [
            FantasyFixture(
                id: 11,
                event: 2,
                teamH: 1,
                teamA: 2,
                kickoffTime: "2026-08-28T18:30:00Z",
                started: true,
                finished: false,
                finishedProvisional: false
            )
        ]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: FantasyEventLiveResponse(
                elements: [makeLiveElement(id: 101, points: 6)]
            ),
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap
        )

        #expect(squad.isEstimatedScore)
        #expect(squad.scorePhase == .provisional)
        #expect(squad.totalPoints == 0)
        #expect(squad.resolvedCurrentScore == 6)
    }

    @Test func fantasySquadDisplayData_sumsOfficialExpectedPointsForStartersOnly() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 1,
            gameweekTitle: "GW1",
            deadlineGameweekID: 1,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: false,
            hasFixturesPlayedToday: false,
            isEstimatedScore: false,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [
                makeFantasyPlayer(
                    elementID: 1,
                    pickPosition: 1,
                    positionType: .goalkeeper,
                    displayName: "Keeper",
                    fullName: "Test Keeper",
                    teamName: "Arsenal",
                    officialExpectedPointsNextGameweek: 3.2
                )
            ],
            defenders: [
                makeFantasyPlayer(
                    elementID: 2,
                    pickPosition: 2,
                    positionType: .defender,
                    displayName: "Captain",
                    fullName: "Test Captain",
                    teamName: "Arsenal",
                    multiplier: 2,
                    officialExpectedPointsNextGameweek: 4.5
                )
            ],
            midfielders: [],
            forwards: [],
            bench: [
                makeFantasyPlayer(
                    elementID: 3,
                    pickPosition: 12,
                    positionType: .midfielder,
                    displayName: "Bench",
                    fullName: "Test Bench",
                    teamName: "Arsenal",
                    officialExpectedPointsNextGameweek: 9.9
                )
            ]
        )

        #expect(abs((squad.officialExpectedPointsNextGameweek ?? 0) - 12.2) < 0.001)
    }

    @Test func fantasySquadBuilder_waitsToApplyBenchPointsForLiveZeroMinuteStarter() async throws {
        let gameweek = FantasyGameweek(
            id: 30,
            name: "Gameweek 30",
            isCurrent: true,
            isNext: false,
            finished: false,
            deadlineTime: "2026-03-14T11:00:00Z"
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [
                makeFantasyBootstrapElement(id: 1, team: 1, elementType: 1, webName: "Keeper A"),
                makeFantasyBootstrapElement(id: 2, team: 1, elementType: 2, webName: "Def A"),
                makeFantasyBootstrapElement(id: 3, team: 1, elementType: 2, webName: "Def B"),
                makeFantasyBootstrapElement(id: 4, team: 1, elementType: 2, webName: "Def C"),
                makeFantasyBootstrapElement(id: 5, team: 1, elementType: 3, webName: "Mid A"),
                makeFantasyBootstrapElement(id: 6, team: 1, elementType: 3, webName: "Mid B"),
                makeFantasyBootstrapElement(id: 7, team: 1, elementType: 3, webName: "Mid C"),
                makeFantasyBootstrapElement(id: 8, team: 1, elementType: 3, webName: "Mid D"),
                makeFantasyBootstrapElement(id: 9, team: 1, elementType: 3, webName: "Mid E"),
                makeFantasyBootstrapElement(id: 10, team: 2, elementType: 4, webName: "Fwd A"),
                makeFantasyBootstrapElement(id: 11, team: 3, elementType: 4, webName: "Fwd B"),
                makeFantasyBootstrapElement(id: 12, team: 4, elementType: 1, webName: "Keeper B"),
                makeFantasyBootstrapElement(id: 13, team: 5, elementType: 2, webName: "Bench Def"),
                makeFantasyBootstrapElement(id: 14, team: 5, elementType: 3, webName: "Bench Mid"),
                makeFantasyBootstrapElement(id: 15, team: 5, elementType: 4, webName: "Bench Fwd")
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Liverpool", shortName: "LIV"),
                FantasyBootstrapTeam(id: 3, name: "Manchester City", shortName: "MCI"),
                FantasyBootstrapTeam(id: 4, name: "Burnley", shortName: "BUR"),
                FantasyBootstrapTeam(id: 5, name: "Leeds United", shortName: "LEE"),
                FantasyBootstrapTeam(id: 6, name: "Tottenham Hotspur", shortName: "TOT")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 1, singularName: "Goalkeeper", singularNameShort: "GKP"),
                FantasyBootstrapElementType(id: 2, singularName: "Defender", singularNameShort: "DEF"),
                FantasyBootstrapElementType(id: 3, singularName: "Midfielder", singularNameShort: "MID"),
                FantasyBootstrapElementType(id: 4, singularName: "Forward", singularNameShort: "FWD")
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [
                makeFantasyPick(element: 1, position: 1, elementType: 1),
                makeFantasyPick(element: 2, position: 2, elementType: 2),
                makeFantasyPick(element: 3, position: 3, elementType: 2),
                makeFantasyPick(element: 4, position: 4, elementType: 2),
                makeFantasyPick(element: 5, position: 5, elementType: 3),
                makeFantasyPick(element: 6, position: 6, elementType: 3),
                makeFantasyPick(element: 7, position: 7, elementType: 3),
                makeFantasyPick(element: 8, position: 8, elementType: 3),
                makeFantasyPick(element: 9, position: 9, elementType: 3),
                makeFantasyPick(element: 10, position: 10, elementType: 4),
                makeFantasyPick(element: 11, position: 11, elementType: 4),
                makeFantasyPick(element: 12, position: 12, elementType: 1),
                makeFantasyPick(element: 13, position: 13, elementType: 2),
                makeFantasyPick(element: 14, position: 14, elementType: 3),
                makeFantasyPick(element: 15, position: 15, elementType: 4)
            ],
            entryHistory: FantasyEntryHistory(
                event: 30,
                points: 40,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 8
            ),
            activeChipCodes: []
        )
        let liveResponse = FantasyEventLiveResponse(
            elements: [
                makeLiveElement(id: 1, points: 2),
                makeLiveElement(id: 2, points: 9),
                makeLiveElement(id: 3, points: 10),
                makeLiveElement(id: 4, points: 2),
                makeLiveElement(id: 5, points: 2),
                makeLiveElement(id: 6, points: 1),
                makeLiveElement(id: 7, points: 6),
                makeLiveElement(id: 8, points: 3),
                makeLiveElement(id: 9, points: 4),
                makeLiveElement(id: 10, points: 0),
                makeLiveElement(id: 11, points: 1),
                makeLiveElement(id: 12, points: 0),
                makeLiveElement(id: 13, points: 8),
                makeLiveElement(id: 14, points: 0),
                makeLiveElement(id: 15, points: 0)
            ]
        )
        let fixtures = [
            FantasyFixture(
                id: 101,
                event: 30,
                teamH: 1,
                teamA: 3,
                kickoffTime: "2026-03-15T14:00:00Z",
                started: true,
                finished: true,
                finishedProvisional: false
            ),
            FantasyFixture(
                id: 102,
                event: 30,
                teamH: 4,
                teamA: 5,
                kickoffTime: "2026-03-15T14:00:00Z",
                started: true,
                finished: true,
                finishedProvisional: false
            ),
            FantasyFixture(
                id: 103,
                event: 30,
                teamH: 2,
                teamA: 6,
                kickoffTime: "2026-03-15T16:30:00Z",
                started: true,
                finished: false,
                finishedProvisional: false
            )
        ]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: liveResponse,
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap,
            now: Date(timeIntervalSince1970: 1_773_961_200)
        )

        #expect(squad.resolvedCurrentScore == 40)
        #expect(
            !squad.scoreCalculationRulesApplied.contains {
                $0.contains("Bench Def") && $0.contains("Fwd A")
            }
        )
        #expect(
            !squad.effectivePlayerContributions.contains {
                $0.elementID == 13
            }
        )
        #expect(
            !squad.effectivePlayerContributions.contains {
                $0.elementID == 10
            }
        )
    }

    @Test func fantasySquadDisplayData_marksNonScoringChipsWithAsterisk() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 30,
            gameweekTitle: "GW30",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 52,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: true,
            hasFixturesPlayedToday: false,
            isEstimatedScore: false,
            estimatedCurrentScore: 52,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [FantasyChip(code: "freehit")],
            goalkeepers: [],
            defenders: [],
            midfielders: [],
            forwards: [],
            bench: []
        )

        #expect(squad.hasActiveChip)
        #expect(!squad.hasWildcardActive)
        #expect(squad.resolvedCurrentScore == 52)
        #expect(squad.resolvedCurrentScoreDisplay == "52*")
        #expect(squad.detailedExpectedPointsThisGameweek == 52)
        #expect(squad.activeChipSummaryText == "Active chip: Free Hit")
    }

    @MainActor
    @Test func fantasyStandings_usesChipBadgesWithoutScoreAsterisks() throws {
        for (code, asset, expectedScore) in [
            ("3xc", "FPLTripleCaptainBadge", "3"),
            (" 3XC ", "FPLTripleCaptainBadge", "3"),
            ("wildcard", "FPLWildcardBadge", "3"),
            ("wildcard_2", "FPLWildcardBadge", "3"),
            ("freehit", "FPLFreeHitBadge", "3"),
            ("unknown", nil, "3*"),
            ("bboost", "FPLBenchBoostBadge", "3"),
            (nil, nil, "3")
        ] as [(String?, String?, String)] {
            let chip = code.map(FantasyChip.init(code:))
            #expect(chip?.badgeAssetName == asset)
            if let asset {
                #expect(UIImage(named: asset) != nil)
            }
            let row = FantasyLeagueTableEntry(
                entryID: 240495,
                teamName: "Jose's Team",
                managerName: "Jose Olivares-Chandler",
                currentGameweekScore: 3,
                allGameweeksScore: 174,
                projectedGameweekPoints: nil,
                isExpectedPointsLoading: false,
                hasActiveChipInCurrentGameweek: chip != nil,
                activeBadgeChip: asset == nil ? nil : chip,
                hasPlayerInPlay: false,
                squad: nil,
                clubBadgeSrc: nil,
                isUser: false
            )
            #expect(row.scoreDisplay(for: .currentGameweek) == expectedScore)
            #expect(row.badgeChip(for: .currentGameweek)?.badgeAssetName == asset)
            #expect(row.scoreDisplay(for: .allGameweeks) == "174")
            #expect(row.badgeChip(for: .allGameweeks) == nil)
        }
    }

    @Test func fantasyChip_recognizesWildcardCodes() {
        #expect(FantasyChip(code: "wildcard").isWildcard)
        #expect(FantasyChip(code: "wildcard_2").isWildcard)
        #expect(!FantasyChip(code: "freehit").isWildcard)
    }

    @Test func fantasyTeamGameweekResolver_usesNextEventForCurrentTeamBeforeSeasonStarts() async throws {
        let events = [
            FantasyGameweek(
                id: 1,
                name: "Gameweek 1",
                isCurrent: false,
                isNext: true,
                finished: false,
                deadlineTime: "2026-08-14T17:30:00Z"
            ),
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: false,
                isNext: false,
                finished: false,
                deadlineTime: "2026-08-21T17:30:00Z"
            )
        ]

        #expect(FantasyTeamGameweekResolver.currentTeamGameweek(from: events)?.id == 1)
        #expect(FantasyTeamGameweekResolver.previousTeamGameweek(from: events) == nil)
    }

    @Test func fantasyTeamGameweekResolver_keepsUncheckedCurrentEventActive() async throws {
        let events = [
            FantasyGameweek(
                id: 1,
                name: "Gameweek 1",
                isCurrent: false,
                isNext: false,
                finished: true,
                dataChecked: true,
                deadlineTime: nil
            ),
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: true,
                isNext: false,
                finished: false,
                dataChecked: false,
                deadlineTime: nil
            ),
            FantasyGameweek(
                id: 3,
                name: "Gameweek 3",
                isCurrent: false,
                isNext: true,
                finished: false,
                deadlineTime: nil
            )
        ]

        #expect(FantasyTeamGameweekResolver.currentTeamGameweek(from: events)?.id == 2)
        #expect(FantasyTeamGameweekResolver.previousTeamGameweek(from: events)?.id == 1)
    }

    @Test func fantasyTeamGameweekResolver_advancesOnlyAfterDataChecked() async throws {
        let events = [
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: true,
                isNext: false,
                finished: true,
                dataChecked: true,
                deadlineTime: nil
            ),
            FantasyGameweek(
                id: 3,
                name: "Gameweek 3",
                isCurrent: false,
                isNext: true,
                finished: false,
                dataChecked: false,
                deadlineTime: nil
            )
        ]

        #expect(FantasyTeamGameweekResolver.currentTeamGameweek(from: events)?.id == 3)
        #expect(FantasyTeamGameweekResolver.previousTeamGameweek(from: events)?.id == 2)
    }

    @Test func fantasyTeamGameweekResolver_treatsPassedDeadlineAsLiveWhenFlagsLag() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: true,
                isNext: false,
                finished: true,
                dataChecked: true,
                deadlineTime: ISO8601DateFormatter().string(from: now.addingTimeInterval(-7 * 24 * 60 * 60))
            ),
            FantasyGameweek(
                id: 3,
                name: "Gameweek 3",
                isCurrent: false,
                isNext: true,
                finished: false,
                dataChecked: false,
                deadlineTime: ISO8601DateFormatter().string(from: now.addingTimeInterval(-90 * 60))
            )
        ]

        #expect(FantasyTeamGameweekResolver.isLiveScoringGameweek(events[1], at: now))
        #expect(FantasyTeamGameweekResolver.latestPublicTeamGameweek(from: events, at: now)?.id == 3)
    }

    @Test func fantasyTeamGameweekResolver_usesLatestPublicTeamForLeagueMembers() {
        let activeEvents = [
            FantasyGameweek(
                id: 1,
                name: "Gameweek 1",
                isCurrent: false,
                isNext: false,
                finished: true,
                dataChecked: true,
                deadlineTime: nil
            ),
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: true,
                isNext: false,
                finished: false,
                dataChecked: false,
                deadlineTime: nil
            )
        ]
        let betweenGameweeks = [
            FantasyGameweek(
                id: 2,
                name: "Gameweek 2",
                isCurrent: false,
                isNext: false,
                finished: true,
                dataChecked: true,
                deadlineTime: nil
            ),
            FantasyGameweek(
                id: 3,
                name: "Gameweek 3",
                isCurrent: false,
                isNext: true,
                finished: false,
                dataChecked: false,
                deadlineTime: nil
            )
        ]

        #expect(FantasyTeamGameweekResolver.latestPublicTeamGameweek(from: activeEvents)?.id == 2)
        #expect(FantasyTeamGameweekResolver.latestPublicTeamGameweek(from: betweenGameweeks)?.id == 2)
    }

    @Test func fantasyGameweek_decodesDataCheckedFinalitySignal() throws {
        let gameweek = try JSONDecoder().decode(
            FantasyGameweek.self,
            from: Data(
                #"{"id":1,"name":"Gameweek 1","finished":true,"data_checked":true,"average_entry_score":42}"#.utf8
            )
        )

        #expect(gameweek.finished == true)
        #expect(gameweek.dataChecked == true)
        #expect(gameweek.averageEntryScore == 42)
    }

    @Test func fantasyCurrentTeamResponse_convertsPicksWithoutInventingPoints() async throws {
        let json = """
        {
          "picks": [
            {
              "element": 42,
              "position": 1,
              "multiplier": 1,
              "is_captain": false,
              "is_vice_captain": true,
              "selling_price": 55
            }
          ],
          "chips": [],
          "transfers": { "bank": 10 }
        }
        """

        let response = try JSONDecoder().decode(
            FantasyCurrentTeamResponse.self,
            from: Data(json.utf8)
        )
        let picks = response.asPicksResponse(eventID: 1)

        #expect(picks.picks.map(\.element) == [42])
        #expect(picks.entryHistory.event == 1)
        #expect(picks.entryHistory.points == 0)
    }

    @Test @MainActor func fantasyAuthenticatedClient_usesCapturedOIDCSessionWithoutPageFetch() async throws {
        FantasyAuthSessionStore.clear()
        defer { FantasyAuthSessionStore.clear() }
        try FantasyAuthSessionStore.saveOIDCSessionJSON(
            #"{"access_token":"test-access-token","refresh_token":"test-refresh-token","expires_at":9999999999}"#
        )
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FantasyAuthenticatedURLProtocol.self]
        let session = URLSession(configuration: configuration)
        FantasyAuthenticatedURLProtocol.requestHandler = { request in
            let body: String
            if request.url?.path.contains("/api/my-team/") == true {
                body = #"{"picks":[{"element":42,"position":1,"multiplier":1,"is_captain":false,"is_vice_captain":false}]}"#
            } else {
                body = #"{"player":{"entry":658621}}"#
            }
            #expect(request.value(forHTTPHeaderField: "X-API-Authorization") == "Bearer test-access-token")
            let response = HTTPURLResponse(
                url: try #require(request.url),
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(body.utf8))
        }
        defer { FantasyAuthenticatedURLProtocol.requestHandler = nil }
        let client = FantasyAuthenticatedAPIClient(
            session: session,
            cookieProvider: { [] }
        )

        let result = try await client.fetchCurrentTeam(entryID: 123)

        #expect(result.entryID == 658621)
        #expect(result.team.picks.map(\.element) == [42])
    }

    @Test func lineupPlayerInitials_handlesParticlesAndHyphenatedSurnames() async throws {
        #expect(lineupPlayerInitials("Virgil van Dijk") == "VvD")
        #expect(lineupPlayerInitials("Declan Rice") == "DR")
        #expect(lineupPlayerInitials("Micky van de Ven") == "MvdV")
        #expect(lineupPlayerInitials("Trent Alexander-Arnold") == "TAA")
    }

    @Test func lineupPlayerMarkerLabel_prefersFantasyPointsWhenAvailable() async throws {
        #expect(lineupPlayerMarkerLabel(name: "Virgil van Dijk", fantasyPoints: 12) == "12")
        #expect(lineupPlayerMarkerLabel(name: "Virgil van Dijk", fantasyPoints: nil) == "VvD")
    }

    @Test func lineupRowProgress_reservesSpaceForPlayersInNearbyLanes() async throws {
        let awayRowCounts = [1, 2, 4, 3, 1]
        let homeRowCounts = Array(awayRowCounts.reversed())
        let portraitDiameter: CGFloat = 48

        for screenWidth: CGFloat in [375, 393] {
            let pitchWidth = screenWidth - 32
            let halfHeight = (pitchWidth * 11 / 6) / 2
            let topInset = min(40, halfHeight * 0.11)
            let bottomInset = min(72, halfHeight * 0.22)
            let availableHeight = halfHeight - topInset - bottomInset
            let awayProgress = awayRowCounts.indices.map {
                lineupRowProgress(
                    rowCounts: awayRowCounts,
                    index: $0,
                    availableHeight: availableHeight,
                    portraitDiameter: portraitDiameter
                )
            }
            let awayGaps = zip(awayProgress, awayProgress.dropFirst()).map {
                ($1 - $0) * availableHeight
            }

            #expect(awayProgress.first == 0)
            #expect(awayProgress.last == 1)
            #expect(awayGaps.last! >= portraitDiameter + 14)
            #expect(awayGaps.last! > awayGaps.first!)

            let homeProgress = homeRowCounts.indices.map {
                lineupRowProgress(
                    rowCounts: homeRowCounts,
                    index: $0,
                    availableHeight: availableHeight,
                    portraitDiameter: portraitDiameter
                )
            }
            let homeGaps = zip(homeProgress, homeProgress.dropFirst()).map {
                ($1 - $0) * availableHeight
            }

            #expect(homeGaps.first! >= portraitDiameter + 14)
            #expect(homeGaps.first! > homeGaps.last!)
        }
    }

    @Test func shouldShowFantasySubstituteWarning_treatsZeroPointFantasyPlayersAsTracked() async throws {
        #expect(shouldShowFantasySubstituteWarning(fantasyPoints: nil) == false)
        #expect(shouldShowFantasySubstituteWarning(fantasyPoints: 0) == true)
        #expect(shouldShowFantasySubstituteWarning(fantasyPoints: 7) == true)
    }

    @Test func fantasyDisplayPlayerGameweekScoreState_prefersRemainingFixtureOverMinutesPlayed() async throws {
        let player = makeFantasyPlayer(
            elementID: 1,
            pickPosition: 5,
            positionType: .midfielder,
            displayName: "Mid A",
            fullName: "Midfielder A",
            teamName: "Arsenal",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: true,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 90
        )

        #expect(player.gameweekScoreState == .upcoming)
        #expect(player.hasRemainingFixtureThisGameweek)
        #expect(!player.hasFinishedScoringForGameweek)
    }

    @Test func fantasyDisplayPlayerShouldAutoSub_waitsUntilZeroMinuteFixtureIsClosed() async throws {
        let liveZeroMinutePlayer = makeFantasyPlayer(
            elementID: 1,
            pickPosition: 10,
            positionType: .forward,
            displayName: "Live Fwd",
            fullName: "Live Forward",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: true,
            minutesPlayed: 0
        )
        let upcomingZeroMinutePlayer = makeFantasyPlayer(
            elementID: 2,
            pickPosition: 11,
            positionType: .forward,
            displayName: "Upcoming Fwd",
            fullName: "Upcoming Forward",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: true,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 0
        )
        let closedZeroMinutePlayer = makeFantasyPlayer(
            elementID: 3,
            pickPosition: 9,
            positionType: .forward,
            displayName: "Closed Fwd",
            fullName: "Closed Forward",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: true,
            hasStartedFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 0
        )
        let unavailableUpcomingPlayer = makeFantasyPlayer(
            elementID: 4,
            pickPosition: 8,
            positionType: .forward,
            displayName: "Unavailable Fwd",
            fullName: "Unavailable Forward",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: true,
            minutesPlayed: 0,
            isDefinitelyUnavailable: true
        )

        #expect(!liveZeroMinutePlayer.shouldAutoSubAsNonParticipant)
        #expect(!upcomingZeroMinutePlayer.shouldAutoSubAsNonParticipant)
        #expect(closedZeroMinutePlayer.shouldAutoSubAsNonParticipant)
        #expect(!unavailableUpcomingPlayer.shouldAutoSubAsNonParticipant)
    }

    @Test func fantasyDisplayPlayerGameweekScoreState_distinguishesCompletedAndBlankGameweeks() async throws {
        let completed = makeFantasyPlayer(
            elementID: 2,
            pickPosition: 6,
            positionType: .midfielder,
            displayName: "Mid B",
            fullName: "Midfielder B",
            teamName: "Chelsea",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 12
        )
        let blank = makeFantasyPlayer(
            elementID: 3,
            pickPosition: 7,
            positionType: .forward,
            displayName: "Fwd A",
            fullName: "Forward A",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: false,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 0
        )

        #expect(completed.gameweekScoreState == .completed)
        #expect(blank.gameweekScoreState == .noFixture)
        #expect(completed.hasFinishedScoringForGameweek)
        #expect(blank.hasFinishedScoringForGameweek)
    }

    @Test func fantasySquadBuilder_usesRelevantFixturesAndDataCheckedForScorePhase() {
        let provisionalGameweek = FantasyGameweek(
            id: 1,
            name: "Gameweek 1",
            isCurrent: true,
            isNext: false,
            finished: false,
            dataChecked: false,
            averageEntryScore: 12,
            deadlineTime: nil
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [
                makeFantasyBootstrapElement(id: 1, team: 1, elementType: 1, webName: "Keeper"),
                makeFantasyBootstrapElement(id: 2, team: 3, elementType: 2, webName: "Defender")
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Chelsea", shortName: "CHE"),
                FantasyBootstrapTeam(id: 3, name: "Liverpool", shortName: "LIV"),
                FantasyBootstrapTeam(id: 4, name: "Everton", shortName: "EVE"),
                FantasyBootstrapTeam(id: 5, name: "Leeds", shortName: "LEE"),
                FantasyBootstrapTeam(id: 6, name: "Burnley", shortName: "BUR")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 1, singularName: "Goalkeeper", singularNameShort: "GKP"),
                FantasyBootstrapElementType(id: 2, singularName: "Defender", singularNameShort: "DEF")
            ],
            events: [provisionalGameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [
                makeFantasyPick(element: 1, position: 1, elementType: 1),
                makeFantasyPick(element: 2, position: 2, elementType: 2)
            ],
            entryHistory: FantasyEntryHistory(
                event: 1,
                points: 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 0
            )
        )
        let fixtures = [
            FantasyFixture(
                id: 1,
                event: 1,
                teamH: 1,
                teamA: 2,
                kickoffTime: nil,
                started: true,
                finished: false,
                finishedProvisional: true
            ),
            FantasyFixture(
                id: 2,
                event: 1,
                teamH: 3,
                teamA: 4,
                kickoffTime: nil,
                started: false,
                finished: false,
                finishedProvisional: false
            ),
            FantasyFixture(
                id: 3,
                event: 1,
                teamH: 5,
                teamA: 6,
                kickoffTime: nil,
                started: true,
                finished: false,
                finishedProvisional: false
            )
        ]
        let live = FantasyEventLiveResponse(elements: [
            makeLiveElement(id: 1, points: 0),
            makeLiveElement(id: 2, points: 0)
        ])

        let provisional = FantasySquadBuilder.build(
            gameweek: provisionalGameweek,
            picksResponse: picks,
            liveResponse: live,
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap
        )

        #expect(provisional.scorePhase == .provisional)
        #expect(provisional.gameweekAverageScore == 12)
        #expect(!provisional.hasActiveFixtures)
        #expect(provisional.goalkeepers.first?.hasStartedFixtureThisGameweek == true)
        #expect(provisional.defenders.first?.hasStartedFixtureThisGameweek == false)
        #expect(provisional.goalkeepers.first?.displayPoints == 0)

        let finalGameweek = FantasyGameweek(
            id: 1,
            name: "Gameweek 1",
            isCurrent: true,
            isNext: false,
            finished: true,
            dataChecked: true,
            deadlineTime: nil
        )
        let final = FantasySquadBuilder.build(
            gameweek: finalGameweek,
            picksResponse: picks,
            liveResponse: live,
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap
        )

        #expect(final.scorePhase == .final)
    }

    @Test func fantasySquadBuilder_marksOnlyRelevantInProgressFixtureLive() {
        let gameweek = FantasyGameweek(
            id: 1,
            name: "Gameweek 1",
            isCurrent: true,
            isNext: false,
            finished: false,
            dataChecked: false,
            deadlineTime: nil
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [makeFantasyBootstrapElement(id: 1, team: 1, elementType: 1, webName: "Keeper")],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Chelsea", shortName: "CHE")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 1, singularName: "Goalkeeper", singularNameShort: "GKP")
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [makeFantasyPick(element: 1, position: 1, elementType: 1)],
            entryHistory: FantasyEntryHistory(
                event: 1,
                points: 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 0
            )
        )
        let fixtures = [FantasyFixture(
            id: 1,
            event: 1,
            teamH: 1,
            teamA: 2,
            kickoffTime: nil,
            started: true,
            finished: false,
            finishedProvisional: false
        )]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: FantasyEventLiveResponse(elements: [makeLiveElement(id: 1, points: 0)]),
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap
        )

        #expect(squad.scorePhase == .provisional)
        #expect(squad.hasActiveFixtures)
        #expect(squad.goalkeepers.first?.isPlayingNow == true)
    }

    @Test func fantasySquadBuilder_treatsPastKickoffAsLiveWhileStartedFlagLags() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let kickoff = ISO8601DateFormatter().string(from: now.addingTimeInterval(-36 * 60))
        let gameweek = FantasyGameweek(
            id: 2,
            name: "Gameweek 2",
            isCurrent: true,
            isNext: false,
            finished: false,
            dataChecked: false,
            deadlineTime: nil
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: nil,
            elements: [makeFantasyBootstrapElement(id: 40, team: 6, elementType: 3, webName: "Rogers")],
            teams: [
                FantasyBootstrapTeam(id: 5, name: "Brighton", shortName: "BHA"),
                FantasyBootstrapTeam(id: 6, name: "Chelsea", shortName: "CHE")
            ],
            elementTypes: [
                FantasyBootstrapElementType(id: 3, singularName: "Midfielder", singularNameShort: "MID")
            ],
            events: [gameweek]
        )
        let picks = FantasyPicksResponse(
            picks: [makeFantasyPick(element: 40, position: 6, elementType: 3)],
            entryHistory: FantasyEntryHistory(
                event: 2,
                points: 21,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: 0
            )
        )
        let fixtures = [FantasyFixture(
            id: 16,
            event: 2,
            teamH: 6,
            teamA: 5,
            kickoffTime: kickoff,
            started: false,
            finished: false,
            finishedProvisional: false
        )]

        let squad = FantasySquadBuilder.build(
            gameweek: gameweek,
            picksResponse: picks,
            liveResponse: FantasyEventLiveResponse(elements: [makeLiveElement(id: 40, points: 4)]),
            fixtures: fixtures,
            seasonFixtures: fixtures,
            bootstrap: bootstrap,
            now: now
        )

        #expect(squad.scorePhase == .provisional)
        #expect(squad.hasActiveFixtures)
        #expect(squad.midfielders.first?.isPlayingNow == true)
        #expect(squad.midfielders.first?.displayPoints == 4)
    }

    @Test func fantasyDisplayPlayer_exposesOnlyCompletedProvisionalPoints() {
        let completedPlayer = makeFantasyPlayer(
            elementID: 1,
            pickPosition: 1,
            positionType: .defender,
            displayName: "Truffert",
            fullName: "Adrien Truffert",
            teamName: "Bournemouth",
            hasStartedFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            displayPoints: 1
        )
        let livePlayer = makeFantasyPlayer(
            elementID: 2,
            pickPosition: 2,
            positionType: .defender,
            displayName: "Live Player",
            fullName: "Live Player",
            teamName: "Bournemouth",
            hasStartedFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: true,
            displayPoints: 1
        )
        let unplayedPlayer = makeFantasyPlayer(
            elementID: 3,
            pickPosition: 3,
            positionType: .defender,
            displayName: "Unplayed Player",
            fullName: "Unplayed Player",
            teamName: "Bournemouth",
            displayPoints: 1
        )

        #expect(completedPlayer.provisionalPoints(during: .provisional) == 1)
        #expect(completedPlayer.provisionalPoints(during: .final) == nil)
        #expect(livePlayer.provisionalPoints(during: .provisional) == nil)
        #expect(unplayedPlayer.provisionalPoints(during: .provisional) == nil)
    }

    @Test func fantasyExpectedPointsSection_sumsFullSquadForSelectedTeamXP() async throws {
        let section = FantasyAssistantManagerResponse.ExpectedPointsSection(
            starters: [
                makeExpectedPointsPlayer(elementID: 1, pickPosition: 1, expectedPointsNextGameweek: 5.4),
                makeExpectedPointsPlayer(elementID: 2, pickPosition: 2, expectedPointsNextGameweek: 6.1)
            ],
            bench: [
                makeExpectedPointsPlayer(elementID: 12, pickPosition: 12, expectedPointsNextGameweek: 3.8)
            ]
        )

        #expect(abs(section.selectedTeamExpectedPointsNextGameweek - 15.3) < 0.001)
    }

    @Test func fantasySquadProjectedGameweekPoints_addsCurrentScoreToRemainingExpectedPoints() async throws {
        let playedStarter = makeFantasyPlayer(
            elementID: 1,
            pickPosition: 1,
            positionType: .goalkeeper,
            displayName: "Keeper",
            fullName: "Keeper",
            teamName: "Everton",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: false,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 90,
            rawPoints: 6,
            appliedPoints: 6,
            displayPoints: 6
        )
        let upcomingCaptain = makeFantasyPlayer(
            elementID: 2,
            pickPosition: 2,
            positionType: .forward,
            displayName: "Captain",
            fullName: "Captain",
            teamName: "Liverpool",
            hasAnyFixtureThisGameweek: true,
            hasUpcomingFixtureThisGameweek: true,
            hasActiveFixtureThisGameweek: false,
            minutesPlayed: 0,
            multiplier: 2,
            isCaptain: true
        )
        let squad = FantasySquadDisplayData(
            gameweekID: 30,
            gameweekTitle: "GW30",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 26,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: true,
            hasFixturesPlayedToday: true,
            isEstimatedScore: false,
            estimatedCurrentScore: 26,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [playedStarter],
            defenders: [],
            midfielders: [],
            forwards: [upcomingCaptain],
            bench: []
        )
        let section = FantasyAssistantManagerResponse.ExpectedPointsSection(
            starters: [
                makeExpectedPointsPlayer(elementID: 1, pickPosition: 1, expectedPointsNextGameweek: 2.5),
                makeExpectedPointsPlayer(elementID: 2, pickPosition: 2, expectedPointsNextGameweek: 5.0)
            ],
            bench: []
        )

        #expect(abs(squad.remainingExpectedPoints(using: section) - 10.0) < 0.001)
        #expect(abs(squad.projectedGameweekPoints(using: section) - 36.0) < 0.001)
    }

    @Test func fantasySquadMatchesExpectedPointsSection_requiresMatchingPlayersAndGameweek() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 31,
            gameweekTitle: "GW31",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: false,
            hasStartedFixturesInGameweek: false,
            hasFixturesPlayedToday: false,
            isEstimatedScore: false,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [
                makeFantasyPlayer(
                    elementID: 1,
                    pickPosition: 1,
                    positionType: .goalkeeper,
                    displayName: "Keeper",
                    fullName: "Keeper",
                    teamName: "Everton"
                )
            ],
            defenders: [
                makeFantasyPlayer(
                    elementID: 2,
                    pickPosition: 2,
                    positionType: .defender,
                    displayName: "Defender",
                    fullName: "Defender",
                    teamName: "Liverpool"
                )
            ],
            midfielders: [],
            forwards: [],
            bench: [
                makeFantasyPlayer(
                    elementID: 12,
                    pickPosition: 12,
                    positionType: .goalkeeper,
                    displayName: "Bench",
                    fullName: "Bench Keeper",
                    teamName: "Chelsea"
                )
            ]
        )

        let matchingSection = FantasyAssistantManagerResponse.ExpectedPointsSection(
            starters: [
                makeExpectedPointsPlayer(elementID: 1, pickPosition: 1, expectedPointsNextGameweek: 4.0),
                makeExpectedPointsPlayer(elementID: 2, pickPosition: 2, expectedPointsNextGameweek: 5.0)
            ],
            bench: [
                makeExpectedPointsPlayer(elementID: 12, pickPosition: 12, expectedPointsNextGameweek: 3.0)
            ]
        )
        let mismatchedSection = FantasyAssistantManagerResponse.ExpectedPointsSection(
            starters: [
                makeExpectedPointsPlayer(elementID: 1, pickPosition: 1, expectedPointsNextGameweek: 4.0),
                makeExpectedPointsPlayer(elementID: 99, pickPosition: 2, expectedPointsNextGameweek: 5.0)
            ],
            bench: [
                makeExpectedPointsPlayer(elementID: 12, pickPosition: 12, expectedPointsNextGameweek: 3.0)
            ]
        )

        #expect(squad.matchesAssistantExpectedPointsSection(matchingSection, eventID: 31))
        #expect(!squad.matchesAssistantExpectedPointsSection(matchingSection, eventID: 32))
        #expect(!squad.matchesAssistantExpectedPointsSection(mismatchedSection, eventID: 31))
    }

    @Test func fantasyTeamLookupKeys_handleClubPrefixesAndSuffixes() async throws {
        seedTeamIdentityStore()
        #expect(fantasyTeamLookupKeys("AFC Bournemouth").contains("bournemouth"))
        #expect(fantasyTeamLookupKeys("Bournemouth FC").contains("bournemouth"))
        #expect(fantasyTeamLookupKeys("Valencia CF").contains("valencia"))
    }

    @Test func fantasyTeamLookupKeys_handleFantasyShortTeamAliases() async throws {
        seedTeamIdentityStore()
        #expect(fantasyTeamLookupKeys("Man City").contains("manchester city"))
        #expect(fantasyTeamLookupKeys("Manchester City").contains("man city"))
    }

    @Test func fantasySquadMembershipLookup_marksRealMatchSubstitutesInContributionStrip() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 30,
            gameweekTitle: "GW30",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: true,
            hasStartedFixturesInGameweek: true,
            hasFixturesPlayedToday: true,
            isEstimatedScore: true,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [],
            defenders: [],
            midfielders: [
                makeFantasyPlayer(
                    elementID: 9,
                    pickPosition: 5,
                    positionType: .midfielder,
                    displayName: "Ekitike",
                    fullName: "Hugo Ekitike",
                    teamName: "Liverpool"
                )
            ],
            forwards: [],
            bench: []
        )
        let lookup = try #require(FantasySquadMembershipLookup(squad: squad))
        let substitute = MatchLineupPlayer(
            number: 22,
            name: "Hugo Ekitike",
            positionCategory: "attacker",
            formationRowIndex: nil,
            formationSlotIndex: nil,
            formationRowSize: nil
        )
        let match = Match(
            date: "2026-03-15",
            time: "16:30",
            homeTeam: "Liverpool",
            awayTeam: "Tottenham Hotspur",
            league: "Premier League",
            tvChannels: [],
            teamLineups: MatchTeamLineups(
                home: MatchTeamLineup(
                    team: "Liverpool",
                    manager: nil,
                    formation: "4-3-3",
                    startingLineup: [],
                    substitutes: [substitute],
                    substitutions: []
                ),
                away: MatchTeamLineup(
                    team: "Tottenham Hotspur",
                    manager: nil,
                    formation: "4-3-3",
                    startingLineup: [],
                    substitutes: [],
                    substitutions: []
                )
            )
        )

        let contribution = try #require(lookup.involvedPlayers(in: match).first)

        #expect(contribution.displayName == "Ekitike")
        #expect(contribution.isRealMatchSubstitute)
    }

    @Test func fantasySquadMembershipLookup_usesRawFixturePointsForMatchBadgesAndPlayers() async throws {
        let squad = FantasySquadDisplayData(
            gameweekID: 30,
            gameweekTitle: "GW30",
            deadlineGameweekID: nil,
            deadlineTime: nil,
            totalPoints: 0,
            gameweekAverageScore: nil,
            hasActiveFixtures: true,
            hasStartedFixturesInGameweek: true,
            hasFixturesPlayedToday: true,
            isEstimatedScore: true,
            estimatedCurrentScore: 0,
            scoreCalculationRulesApplied: [],
            rank: nil,
            overallRank: nil,
            transfersCost: nil,
            pointsOnBench: nil,
            activeChips: [],
            goalkeepers: [],
            defenders: [],
            midfielders: [
                makeFantasyPlayer(
                    elementID: 1,
                    pickPosition: 5,
                    positionType: .midfielder,
                    displayName: "Salah",
                    fullName: "Mohamed Salah",
                    teamName: "Liverpool",
                    hasUpcomingFixtureThisGameweek: false,
                    minutesPlayed: 90,
                    rawPoints: 4,
                    appliedPoints: 8,
                    displayPoints: 8,
                    multiplier: 2,
                    isCaptain: true
                )
            ],
            forwards: [],
            bench: [
                makeFantasyPlayer(
                    elementID: 2,
                    pickPosition: 13,
                    positionType: .defender,
                    displayName: "Rodon",
                    fullName: "Joe Rodon",
                    teamName: "Leeds United",
                    hasUpcomingFixtureThisGameweek: false,
                    minutesPlayed: 90,
                    rawPoints: 8,
                    appliedPoints: 8,
                    displayPoints: 8
                )
            ]
        )

        let lookup = try #require(FantasySquadMembershipLookup(squad: squad))
        let match = Match(
            date: "2026-03-15",
            time: "14:00",
            homeTeam: "Leeds United",
            awayTeam: "Liverpool",
            league: "Premier League",
            tvChannels: []
        )

        #expect(lookup.effectiveScore(in: match) == 12)
        #expect(
            lookup.points(
                for: MatchLineupPlayer(
                    number: 6,
                    name: "Joe Rodon",
                    positionCategory: "defender",
                    formationRowIndex: nil,
                    formationSlotIndex: nil,
                    formationRowSize: nil
                ),
                teamName: "Leeds United"
            ) == 8
        )
        #expect(
            lookup.points(
                for: MatchLineupPlayer(
                    number: 11,
                    name: "Mohamed Salah",
                    positionCategory: "attacker",
                    formationRowIndex: nil,
                    formationSlotIndex: nil,
                    formationRowSize: nil
                ),
                teamName: "Liverpool"
            ) == 4
        )

        let involvedPlayers = lookup.involvedPlayers(in: match)
        #expect(involvedPlayers.count == 2)
        #expect(involvedPlayers.first(where: { $0.displayName == "Rodon" })?.pointsDisplay == .actual(8))
        #expect(involvedPlayers.first(where: { $0.displayName == "Salah" })?.pointsDisplay == .actual(4))
    }

    private func makeMatch(
        date: String = "2026-02-24",
        time: String = "17:45",
        homeScore: Int?,
        awayScore: Int?,
        aggregateHomeScore: Int?,
        aggregateAwayScore: Int?,
        scoreStatus: String? = "30",
        detailsURL: String? = nil,
        matchDetailsID: String? = "c8r1zve354lt",
        hasBbcSource: Bool? = nil
    ) -> Match {
        Match(
            date: date,
            time: time,
            homeTeam: "Atletico Madrid",
            awayTeam: "Club Brugge",
            league: "UEFA Champions League",
            detailsURL: detailsURL,
            matchDetailsID: matchDetailsID,
            hasBbcSource: hasBbcSource,
            tvChannels: [TvChannel(name: "TNT Sports 3")],
            homeScore: homeScore,
            awayScore: awayScore,
            aggregateHomeScore: aggregateHomeScore,
            aggregateAwayScore: aggregateAwayScore,
            scoreStatus: scoreStatus
        )
    }

    private func matchDay(matches: [Match]) -> MatchDay {
        let date = matches.first?.date ?? "2026-08-23"
        let league = matches.first?.displayLeague ?? "Premier League"
        return MatchDay(
            id: date,
            dateKey: date,
            displayDate: date,
            isToday: false,
            isTomorrow: false,
            leagues: [
                MatchLeague(id: "\(date)|\(league)", league: league, matches: matches),
            ]
        )
    }

    @Test func fantasyFixture_decodesTeamSpecificDifficulty() throws {
        let payload = """
        {
          "id": 101,
          "event": 1,
          "team_h": 1,
          "team_a": 2,
          "team_h_difficulty": 2,
          "team_a_difficulty": 4,
          "kickoff_time": "2026-08-21T18:30:00Z",
          "started": false,
          "finished": false,
          "finished_provisional": false
        }
        """

        let fixture = try JSONDecoder().decode(FantasyFixture.self, from: Data(payload.utf8))

        #expect(fixture.difficulty(forTeamID: 1) == 2)
        #expect(fixture.difficulty(forTeamID: 2) == 4)
        #expect(fixture.difficulty(forTeamID: 999) == nil)
    }

    @Test func teamColorsCachePolicy_rejectsOlderDownloadedCatalog() {
        let team = TeamColorRecordResponse(
            name: "Hibernian",
            aliases: ["Hibs"],
            primary: "#007A33",
            secondary: "#FFFFFF",
            scheme: "green-white"
        )
        let bundled = TeamColorsCatalogResponse(
            updatedAt: "2026-09-03",
            defaultStyle: TeamColorStyleResponse(
                primary: "#111111",
                secondary: "#FFFFFF",
                scheme: "default-dark"
            ),
            teams: Array(repeating: team, count: 201),
            identityGroups: []
        )
        let cached = TeamColorsCatalogResponse(
            updatedAt: "2026-04-06T20:15:00.000Z",
            defaultStyle: bundled.defaultStyle,
            teams: Array(repeating: team, count: 53),
            identityGroups: []
        )

        #expect(!TeamColorsCatalogCachePolicy.shouldPrefer(cached, over: bundled))
        #expect(TeamColorsCatalogCachePolicy.shouldPrefer(bundled, over: cached))
    }

    @Test func teamColorsCachePolicy_prefersMoreCompleteCatalogAtSameVersion() {
        let team = TeamColorRecordResponse(
            name: "Hearts",
            aliases: ["Heart of Midlothian"],
            primary: "#601F2E",
            secondary: "#FFFFFF",
            scheme: "maroon-white"
        )
        let smaller = TeamColorsCatalogResponse(
            updatedAt: "2026-09-03",
            defaultStyle: TeamColorStyleResponse(
                primary: "#111111",
                secondary: "#FFFFFF",
                scheme: "default-dark"
            ),
            teams: [team],
            identityGroups: []
        )
        let larger = TeamColorsCatalogResponse(
            updatedAt: smaller.updatedAt,
            defaultStyle: smaller.defaultStyle,
            teams: [team, team],
            identityGroups: []
        )

        #expect(TeamColorsCatalogCachePolicy.shouldPrefer(larger, over: smaller))
        #expect(!TeamColorsCatalogCachePolicy.shouldPrefer(smaller, over: larger))
    }

    private func liveMatchKickoff() -> (date: String, time: String) {
        let kickoff = Date().addingTimeInterval(-45 * 60)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        let date = formatter.string(from: kickoff)
        formatter.dateFormat = "HH:mm"
        return (date, formatter.string(from: kickoff))
    }

    private func formattedDate(offsetDays: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let date = Calendar.current.date(byAdding: .day, value: offsetDays, to: Date())!
        return formatter.string(from: date)
    }

    private func makeDetailsPayload(scoreStatus: String) -> MatchDetailsPayload {
        let payload: [String: Any?] = [
            "id": "abc123",
            "details_url": nil,
            "date": "2026-02-24",
            "time": "17:45",
            "league": "UEFA Champions League",
            "home_team": "Atletico Madrid",
            "away_team": "Club Brugge",
            "home_score": 2,
            "away_score": 1,
            "aggregate_home_score": nil,
            "aggregate_away_score": nil,
            "score_status": scoreStatus,
            "home_goal_scorers": [],
            "away_goal_scorers": [],
            "home_assists": [],
            "away_assists": [],
            "home_red_cards": [],
            "away_red_cards": [],
            "penalty_result": nil,
            "in_progress": true,
            "updated_at": "2026-02-24T20:10:00Z",
        ]

        let data = try! JSONSerialization.data(withJSONObject: payload.compactMapValues { $0 })
        return try! JSONDecoder().decode(MatchDetailsPayload.self, from: data)
    }

    private func makeBbcMatch(
        homeTeam: String,
        awayTeam: String,
        homeScore: Int,
        awayScore: Int,
        matchTime: String
    ) -> BbcMatch {
        let payload: [String: Any?] = [
            "home_team": homeTeam,
            "away_team": awayTeam,
            "home_score": homeScore,
            "away_score": awayScore,
            "aggregate_home_score": nil,
            "aggregate_away_score": nil,
            "match_time": matchTime,
            "details_url": nil,
            "home_goal_scorers": [],
            "away_goal_scorers": [],
            "home_assists": [],
            "away_assists": [],
            "home_red_cards": [],
            "away_red_cards": [],
        ]

        let data = try! JSONSerialization.data(withJSONObject: payload.compactMapValues { $0 })
        return try! JSONDecoder().decode(BbcMatch.self, from: data)
    }

    private func makeFantasyPlayer(
        elementID: Int,
        pickPosition: Int,
        positionType: FantasyPositionType,
        displayName: String,
        fullName: String,
        teamName: String,
        hasAnyFixtureThisGameweek: Bool = true,
        hasStartedFixtureThisGameweek: Bool = false,
        hasUpcomingFixtureThisGameweek: Bool = true,
        hasActiveFixtureThisGameweek: Bool = false,
        minutesPlayed: Int = 0,
        rawPoints: Int = 0,
        appliedPoints: Int = 0,
        displayPoints: Int = 0,
        multiplier: Int = 1,
        isCaptain: Bool = false,
        isViceCaptain: Bool = false,
        isDefinitelyUnavailable: Bool = false,
        expectedPointsThisGameweek: Double? = nil,
        officialExpectedPointsNextGameweek: Double? = nil
    ) -> FantasyDisplayPlayer {
        FantasyDisplayPlayer(
            elementID: elementID,
            pickPosition: pickPosition,
            positionType: positionType,
            displayName: displayName,
            fullName: fullName,
            teamName: teamName,
            profileImageURL: nil,
            nowCostMillions: 5.0,
            hasStartedCurrentSeason: true,
            ownershipPercent: nil,
            ownershipCount: nil,
            form: nil,
            pointsPerMatch: nil,
            totalPoints: nil,
            averageMinutes: nil,
            rawPoints: rawPoints,
            appliedPoints: appliedPoints,
            displayPoints: displayPoints,
            multiplier: multiplier,
            isCaptain: isCaptain,
            isViceCaptain: isViceCaptain,
            isPlayingNow: false,
            isUnavailable: false,
            isDefinitelyUnavailable: isDefinitelyUnavailable,
            hasAnyFixtureThisGameweek: hasAnyFixtureThisGameweek,
            hasStartedFixtureThisGameweek: hasStartedFixtureThisGameweek,
            hasUpcomingFixtureThisGameweek: hasUpcomingFixtureThisGameweek,
            hasActiveFixtureThisGameweek: hasActiveFixtureThisGameweek,
            hasFutureAvailabilityIssue: false,
            futureAvailabilityIssueGameweek: nil,
            minutesPlayed: minutesPlayed,
            upcomingOpponentDisplay: nil,
            fixtureDifficulty: nil,
            nextFiveFixtureDifficulties: [],
            expectedPointsThisGameweek: expectedPointsThisGameweek,
            officialExpectedPointsNextGameweek: officialExpectedPointsNextGameweek,
            goalsScored: 0,
            assists: 0,
            yellowCards: 0,
            redCards: 0
        )
    }

    private func makeUpcomingFixture(
        gameweek: Int,
        difficulty: Int
    ) -> FantasyPlayerDetailsData.UpcomingFixture {
        FantasyPlayerDetailsData.UpcomingFixture(
            gameweek: gameweek,
            opponentTeamID: 2,
            opponentTeamName: "Opponent",
            isHome: true,
            difficulty: difficulty,
            isBlank: false,
            teamAttackingStrengthMultiplier: 1.0,
            opponentDefensiveWeaknessMultiplier: 1.0
        )
    }

    private func makeFantasyPlayerDetails(
        fplCurrentGameweekID: Int? = nil,
        fplNextGameweekID: Int? = nil,
        fplExpectedPointsThisGameweek: Double? = nil,
        fplExpectedPointsNextGameweek: Double? = nil,
        upcomingFixtures: [FantasyPlayerDetailsData.UpcomingFixture]
    ) -> FantasyPlayerDetailsData {
        FantasyPlayerDetailsData(
            elementID: 1,
            playerName: "Test Defender",
            teamName: "Arsenal",
            profileImageURL: nil,
            teamID: 1,
            position: "Defender",
            positionType: .defender,
            fplCurrentGameweekID: fplCurrentGameweekID,
            fplNextGameweekID: fplNextGameweekID,
            fplExpectedPointsThisGameweek: fplExpectedPointsThisGameweek,
            fplExpectedPointsNextGameweek: fplExpectedPointsNextGameweek,
            chanceOfPlayingThisRound: 100,
            chanceOfPlayingNextRound: 100,
            ownershipPercent: 0,
            totalManagers: nil,
            seasonTotals: .init(
                minutes: 0,
                goals: 0,
                assists: 0,
                cleanSheets: 0,
                goalsConceded: 0,
                saves: 0,
                bonus: 0,
                penaltiesSaved: 0,
                yellowCards: 0,
                redCards: 0
            ),
            statusUpdates: [],
            injuryExpectedReturn: nil,
            metrics: [
                .init(title: "Form", value: "0.0"),
                .init(title: "Pts / Match", value: "0.0")
            ],
            latestPointsBreakdown: [],
            formItems: [],
            upcomingFixtures: upcomingFixtures,
            historyRows: []
        )
    }

    private func makeExpectedPointsPlayer(
        elementID: Int,
        pickPosition: Int,
        expectedPointsNextGameweek: Double
    ) -> FantasyAssistantManagerResponse.ExpectedPointsPlayer {
        FantasyAssistantManagerResponse.ExpectedPointsPlayer(
            elementID: elementID,
            pickPosition: pickPosition,
            isStarter: pickPosition <= 11,
            playerName: "Player \(elementID)",
            teamName: "Arsenal",
            teamShortName: "ARS",
            opponentTeamName: "Chelsea",
            opponentLabel: "CHE (H)",
            difficulty: 3,
            expectedPointsNextGameweek: expectedPointsNextGameweek,
            isBlank: false
        )
    }

    private func makeFantasyHistoryRecord(
        managerEntryID: Int,
        gameweekID: Int,
        seasonStartYear: Int,
        elementID: Int,
        teamID: Int,
        dataChecked: Bool,
        points: Int?
    ) -> FantasyMatchHistoryRecord {
        let day = min(gameweekID + 1, 28)
        let deadline = String(
            format: "%04d-08-%02dT11:00:00Z",
            seasonStartYear,
            day
        )
        let kickoff = String(
            format: "%04d-08-%02dT15:00:00Z",
            seasonStartYear,
            day
        )
        let gameweek = FantasyGameweek(
            id: gameweekID,
            name: "Gameweek \(gameweekID)",
            isCurrent: !dataChecked,
            isNext: false,
            finished: dataChecked,
            dataChecked: dataChecked,
            averageEntryScore: nil,
            deadlineTime: deadline
        )
        let fixtureID = 1_000 + gameweekID
        let fixture = FantasyFixture(
            id: fixtureID,
            event: gameweekID,
            teamH: teamID,
            teamA: teamID == 1 ? 2 : 1,
            kickoffTime: kickoff,
            started: points != nil,
            finished: dataChecked,
            finishedProvisional: false
        )
        let liveElements: [FantasyLiveElement]
        if let points {
            liveElements = [
                FantasyLiveElement(
                    id: elementID,
                    stats: FantasyLiveStats(
                        totalPoints: points,
                        minutes: 90,
                        goalsScored: 0,
                        assists: 0,
                        yellowCards: 0,
                        redCards: 0
                    ),
                    explain: [
                        FantasyLiveFixtureExplanation(
                            fixture: fixtureID,
                            stats: [
                                FantasyLiveFixtureStat(
                                    points: points,
                                    pointsModification: nil
                                )
                            ]
                        )
                    ]
                )
            ]
        } else {
            liveElements = []
        }
        let picksResponse = FantasyPicksResponse(
            picks: [makeFantasyPick(element: elementID, position: 1, elementType: 3)],
            entryHistory: FantasyEntryHistory(
                event: gameweekID,
                points: points ?? 0,
                rank: nil,
                overallRank: nil,
                eventTransfersCost: nil,
                pointsOnBench: nil
            )
        )
        let bootstrap = FantasyBootstrapLookup(
            updatedAt: deadline,
            elements: [
                makeFantasyBootstrapElement(
                    id: elementID,
                    team: teamID,
                    elementType: 3,
                    webName: "Player \(elementID)"
                )
            ],
            teams: [
                FantasyBootstrapTeam(id: 1, name: "Arsenal", shortName: "ARS"),
                FantasyBootstrapTeam(id: 2, name: "Chelsea", shortName: "CHE")
            ],
            elementTypes: [
                FantasyBootstrapElementType(
                    id: 3,
                    singularName: "Midfielder",
                    singularNameShort: "MID"
                )
            ],
            events: [gameweek]
        )

        return FantasyMatchHistoryRecord(
            managerEntryID: managerEntryID,
            gameweek: gameweek,
            picksResponse: picksResponse,
            liveResponse: FantasyEventLiveResponse(elements: liveElements),
            fixtures: [fixture],
            bootstrap: bootstrap
        )
    }

    private func makeFantasyBootstrapElement(
        id: Int,
        team: Int,
        elementType: Int,
        webName: String,
        photo: String? = nil,
        expectedPointsNextGameweek: String? = nil
    ) -> FantasyBootstrapElement {
        FantasyBootstrapElement(
            id: id,
            code: nil,
            webName: webName,
            firstName: webName,
            secondName: "Test",
            team: team,
            elementType: elementType,
            photo: photo,
            status: "a",
            news: nil,
            nowCost: 50,
            form: "0.0",
            expectedPointsThisGameweek: nil,
            expectedPointsNextGameweek: expectedPointsNextGameweek,
            pointsPerGame: "0.0",
            eventPoints: 0,
            totalPoints: 0,
            minutes: 0,
            starts: 0,
            bonus: 0,
            ictIndex: "0.0",
            selectedByPercent: "0.0",
            chanceOfPlayingThisRound: 100,
            chanceOfPlayingNextRound: 100
        )
    }

    private func makeFantasyPick(element: Int, position: Int, elementType: Int) -> FantasyPick {
        FantasyPick(
            element: element,
            position: position,
            multiplier: 1,
            isCaptain: false,
            isViceCaptain: false,
            elementType: elementType
        )
    }

    private func makeLiveElement(id: Int, points: Int) -> FantasyLiveElement {
        FantasyLiveElement(
            id: id,
            stats: FantasyLiveStats(
                totalPoints: points,
                minutes: points > 0 ? 90 : 0,
                goalsScored: 0,
                assists: 0,
                yellowCards: 0,
                redCards: 0
            )
        )
    }

    private func seedTeamIdentityStore() {
        TeamIdentityStore.shared.update(
            from: TeamColorsCatalogResponse(
                updatedAt: "2026-03-14T00:00:00Z",
                defaultStyle: TeamColorStyleResponse(
                    primary: "#111111",
                    secondary: "#FFFFFF",
                    scheme: "default-dark"
                ),
                teams: [
                    TeamColorRecordResponse(
                        name: "Bournemouth",
                        aliases: ["AFC Bournemouth", "BOU"],
                        primary: "#DA291C",
                        secondary: "#000000",
                        scheme: "red-black"
                    ),
                    TeamColorRecordResponse(
                        name: "Manchester City",
                        aliases: ["Man City", "MCI"],
                        primary: "#6CABDD",
                        secondary: "#FFFFFF",
                        scheme: "sky-white"
                    )
                ],
                identityGroups: [
                    TeamIdentityGroupResponse(name: "Bournemouth", aliases: ["AFC Bournemouth", "BOU"]),
                    TeamIdentityGroupResponse(name: "Manchester City", aliases: ["Man City", "MCI"])
                ]
            )
        )
    }

}

private final class FantasyAuthenticatedURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let requestHandler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try requestHandler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class PlayerDetailsRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var timeouts: [TimeInterval] = []

    var recordedTimeouts: [TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return timeouts
    }

    @discardableResult
    func record(timeout: TimeInterval) -> Int {
        lock.lock()
        defer { lock.unlock() }
        timeouts.append(timeout)
        return timeouts.count
    }
}

private final class PlayerDetailsURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let requestHandler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        do {
            let (response, data) = try requestHandler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
