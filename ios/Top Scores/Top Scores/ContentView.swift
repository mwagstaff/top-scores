//
//  ContentView.swift
//  Top Scores
//
//  Created by Mike Wagstaff on 11/02/2026.
//

import Combine
import SwiftUI

struct ContentView: View {
    // Plain reference (not @EnvironmentObject) so ContentView does not re-render
    // on every store publish; MatchesView observes its own per-mode view state.
    let matchesStore: MatchesStore

    @AppStorage("fantasy.managerEntryID") private var fantasyManagerEntryID = ""
    @AppStorage("account.provider") private var accountProvider = ""
    @State private var selectedTab = 0
    private struct BrowserPairingTarget: Identifiable { let id: String }
    @State private var browserPairingTarget: BrowserPairingTarget?
    @State private var invalidBrowserPairingLink = false
    @ObservedObject private var pairingInbox = FantasyPairingInbox.shared
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var notificationManager = NotificationManager.shared
    @State private var fantasyTabBadge: String?
    @State private var fantasyTabShouldPulse = false
    @State private var fantasyTabHasLivePlayer = false
    @State private var fantasyTabNeedsAuthentication = false
    @StateObject private var fixturesCoordinator = FixturesViewCoordinator()
    @ObservedObject private var tablesNavigationCoordinator = TablesNavigationCoordinator.shared

    private static let tablesTabIndex = 1

    var body: some View {
        TabView(selection: $selectedTab) {
            MatchesView(
                mode: .fixtures,
                isSelected: selectedTab == 0,
                store: matchesStore,
                fixturesCoordinator: fixturesCoordinator
            )
                .tabItem {
                    Label("Scores", systemImage: "soccerball")
                }
                .tag(0)
            TablesView()
                .tabItem {
                    Label("Tables", systemImage: "tablecells")
                }
                .tag(1)
            FantasyView(isSelected: selectedTab == 2)
                .tabItem {
                    Label {
                        Text("FPL")
                    } icon: {
                        ZStack(alignment: .topTrailing) {
                            Image("FantasyPremierLeagueLionTab")
                                .renderingMode(.template)
                                .scaleEffect(fantasyTabShouldPulse ? 1.08 : 1.0)
                                .animation(
                                    fantasyTabShouldPulse
                                        ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                                        : .default,
                                    value: fantasyTabShouldPulse
                                )

                            if fantasyTabNeedsAuthentication || fantasyTabHasLivePlayer {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 8, height: 8)
                                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.5))
                                    .offset(x: 4, y: -3)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
                .badge(fantasyTabBadge)
                .tag(2)
            ProfileView()
                .tabItem {
                    if accountProvider.isEmpty {
                        Label("Profile", systemImage: "person.crop.circle")
                    } else {
                        Label("Profile", image: "SignedInAccount")
                            .accessibilityLabel("Profile, signed in")
                    }
                }
                .tag(3)
        }
        .sheet(item: $notificationManager.pendingTVReminder) { target in
            TVReminderMatchesView(target: target)
        }
        .sheet(item: $browserPairingTarget) { target in
            FantasyConnectionView(pairingSecret: target.id)
                .onAppear { CrashBreadcrumbs.record("pairing prompt presented") }
        }
        .onChange(of: pairingInbox.pendingURL, initial: true) { _, _ in presentPendingPairing() }
        .onChange(of: scenePhase) { _, _ in presentPendingPairing() }
        .alert("Pairing link incomplete", isPresented: $invalidBrowserPairingLink) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Top Scores opened, but the link did not contain a valid pairing request. Generate a new QR code on the website and scan it again.")
        }
        .onChange(of: selectedTab) { _, tab in CrashBreadcrumbs.record("tab \(tab)") }
        .background(FootballVisualStyle.pageBackground)
        .tint(Color.accentColor)
        .onChange(of: tablesNavigationCoordinator.pendingTarget) { _, newValue in
            guard newValue != nil else { return }
            if selectedTab != Self.tablesTabIndex {
                tablesNavigationCoordinator.setReturnTabIndex(selectedTab)
            }
            selectedTab = Self.tablesTabIndex
        }
        .onChange(of: tablesNavigationCoordinator.returnRequestToken) { _, _ in
            if let originTab = tablesNavigationCoordinator.consumeReturnTabIndex() {
                selectedTab = originTab
            }
        }
        .overlay {
            ContentLifecycleCoordinator(
                selectedTab: $selectedTab,
                fantasyManagerEntryID: fantasyManagerEntryID,
                fantasyTabBadge: $fantasyTabBadge,
                fantasyTabShouldPulse: $fantasyTabShouldPulse,
                fantasyTabHasLivePlayer: $fantasyTabHasLivePlayer,
                fantasyTabNeedsAuthentication: $fantasyTabNeedsAuthentication
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
    }
    private func presentPendingPairing() {
        guard scenePhase == .active, let url = pairingInbox.pendingURL else { return }
        pairingInbox.pendingURL = nil
        selectedTab = 2
        guard let secret = FantasyPairingURL.secret(from: url) else {
            invalidBrowserPairingLink = true
            return
        }
        browserPairingTarget = BrowserPairingTarget(id: secret)
    }
}

private struct ContentLifecycleCoordinator: View {
    @EnvironmentObject private var preferences: PreferencesStore
    @EnvironmentObject private var matchesStore: MatchesStore
    @EnvironmentObject private var fantasyViewModel: FantasyViewModel
    @Environment(\.scenePhase) private var scenePhase

    @Binding var selectedTab: Int
    let fantasyManagerEntryID: String
    @Binding var fantasyTabBadge: String?
    @Binding var fantasyTabShouldPulse: Bool
    @Binding var fantasyTabHasLivePlayer: Bool
    @Binding var fantasyTabNeedsAuthentication: Bool
    @AppStorage("fantasy.hasAuthenticatedBefore") private var hasAuthenticatedBefore = false
    @State private var lastAutomaticFantasyScoreRefreshAt: Date?

    private let fantasyBackgroundRefreshTimer = Timer.publish(
        every: 300,
        on: .main,
        in: .common
    ).autoconnect()
    private let fantasyScoreRefreshTimer = Timer.publish(
        every: 30,
        on: .main,
        in: .common
    ).autoconnect()

    var body: some View {
        Color.clear
            .onAppear {
                if !hasAuthenticatedBefore, FantasySyncStore.hasPersistedSquad {
                    hasAuthenticatedBefore = true
                }
                updateFantasyTabPresentation()
            }
            .onChange(of: fantasyManagerEntryID) { _, newValue in
                updateFantasyTabPresentation()
                Task {
                    await syncFantasyState(managerEntryID: newValue, squad: nil)
                }
            }
            .onChange(of: fantasyViewModel.data) { _, newValue in
                updateFantasyTabPresentation()
                Task {
                    await syncFantasyState(managerEntryID: fantasyManagerEntryID, squad: newValue)
                }
            }
            .onChange(of: fantasyViewModel.isSeasonActive) { _, _ in
                updateFantasyTabPresentation()
            }
            .onChange(of: fantasyViewModel.rivalSquads) { _, _ in
                syncWatchFantasyTables()
            }
            .onChange(of: fantasyViewModel.trackedLeagueStandings) { _, _ in
                syncWatchFantasyTables()
            }
            .onChange(of: fantasyViewModel.myProfile) { _, _ in
                syncWatchFantasyTables()
            }
            .onChange(of: fantasyViewModel.requiresAuthentication) { _, _ in
                updateFantasyTabPresentation()
            }
            .onChange(of: fantasyViewModel.authenticatedEntryID) { _, entryID in
                if let entryID, entryID > 0 {
                    hasAuthenticatedBefore = true
                }
                updateFantasyTabPresentation()
            }
            .onChange(of: matchesStore.matches) { _, _ in
                updateFantasyTabPresentation()
            }
            .task(id: "\(fantasyManagerEntryID)|\(preferences.apiBaseURL)") {
                updateFantasyTabPresentation()
                await refreshFantasyInBackground()
            }
            .task(id: preferences.apiBaseURL) {
                await fantasyViewModel.refreshSeasonActiveStatus(apiBaseURL: preferences.apiBaseURL)
                updateFantasyTabPresentation()
            }
            .onReceive(fantasyBackgroundRefreshTimer) { _ in
                guard scenePhase == .active else { return }
                Task {
                    await refreshFantasyInBackground()
                }
            }
            .onReceive(fantasyScoreRefreshTimer) { date in
                updateFantasyTabPresentation(now: date)
                guard scenePhase == .active,
                      selectedTab != 2,
                      fantasyViewModel.data != nil,
                      date.timeIntervalSince(lastAutomaticFantasyScoreRefreshAt ?? .distantPast)
                        >= fantasyViewModel.automaticScoreRefreshMinimumInterval else {
                    return
                }
                lastAutomaticFantasyScoreRefreshAt = date
                Task {
                    let becameFinal = await fantasyViewModel.refreshCurrentScores()
                    if becameFinal {
                        await refreshFantasyInBackground()
                    }
                }
            }
            .onChange(of: preferences.snapshot) { _, _ in
                guard selectedTab != 0 else { return }
                let snapshot = preferences.showAllMatches ? preferences.unfilteredSnapshot : preferences.snapshot
                matchesStore.prepareForPreferencesChange(snapshot, publishVisibleState: false)
            }
            .onChange(of: preferences.showAllMatches) { _, newValue in
                guard selectedTab != 0 else { return }
                let snapshot = newValue ? preferences.unfilteredSnapshot : preferences.snapshot
                matchesStore.prepareForPreferencesChange(snapshot, publishVisibleState: false)
            }
    }

    private var trimmedFantasyManagerEntryID: String {
        fantasyManagerEntryID.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func refreshFantasyInBackground() async {
        guard fantasyShouldRefreshInBackground(
            selectedTab: selectedTab,
            managerEntryID: fantasyManagerEntryID
        ) else { return }

        let defaults = UserDefaults.standard
        let rivals = Self.decodeRivals(defaults.string(forKey: "fantasy.rivalManagersJSON"))
        let leagues = Self.decodeLeagues(defaults.string(forKey: "fantasy.trackedLeaguesJSON"))
        await fantasyViewModel.refreshInBackground(
            managerEntryID: trimmedFantasyManagerEntryID,
            apiBaseURL: preferences.apiBaseURL,
            rivalManagers: rivals,
            trackedLeagues: leagues
        )
    }

    private static func decodeRivals(_ value: String?) -> [FantasyRivalManager] {
        guard let value,
              let data = value.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([FantasyRivalManager].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func decodeLeagues(_ value: String?) -> [FantasyTrackedLeague] {
        guard let value,
              let data = value.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([FantasyTrackedLeague].self, from: data) else {
            return []
        }
        return decoded
    }

    private func updateFantasyTabPresentation(now: Date = Date()) {
        let nextNeedsAuthentication = fantasyShouldShowReauthenticationIndicator(
            hasAuthenticatedBefore: hasAuthenticatedBefore,
            requiresAuthentication: fantasyViewModel.requiresAuthentication
        )
        let nextHasLivePlayer = fantasyShouldShowLivePlayerIndicator(
            isSeasonActive: fantasyViewModel.isSeasonActive,
            hasManagerEntryID: !trimmedFantasyManagerEntryID.isEmpty,
            hasPlayerInPlay: fantasyViewModel.data?.hasPlayerInPlay == true
        )
        let nextBadge: String?
        let nextShouldPulse: Bool

        if nextNeedsAuthentication {
            nextBadge = nil
            nextShouldPulse = false
        } else if fantasyViewModel.isSeasonActive,
           !trimmedFantasyManagerEntryID.isEmpty,
           let squad = fantasyViewModel.data {
            let relevantMatches = matchesStore.matches.filter { match in
                guard isPremierLeagueMatch(match) else { return false }
                return squad.matchSquadSection(forTeamName: match.homeTeam)?.hasPlayers == true ||
                    squad.matchSquadSection(forTeamName: match.awayTeam)?.hasPlayers == true
            }
            let shouldShowScore = relevantMatches.contains {
                fantasyTabMatchIsLiveOrRecentlyFinished($0, now: now)
            }

            nextBadge = shouldShowScore ? "\(squad.resolvedCurrentScore)" : nil
            nextShouldPulse = relevantMatches.contains { match in
                guard let status = match.stabilizedScoreStatus(now: now) else { return false }
                return MatchStatusFormatter.isInProgress(status)
            }
        } else {
            nextBadge = nil
            nextShouldPulse = false
        }

        if fantasyTabBadge != nextBadge {
            fantasyTabBadge = nextBadge
        }
        if fantasyTabShouldPulse != nextShouldPulse {
            fantasyTabShouldPulse = nextShouldPulse
        }
        if fantasyTabHasLivePlayer != nextHasLivePlayer {
            fantasyTabHasLivePlayer = nextHasLivePlayer
        }

        if fantasyTabNeedsAuthentication != nextNeedsAuthentication {
            fantasyTabNeedsAuthentication = nextNeedsAuthentication
        }
    }

    private func isPremierLeagueMatch(_ match: Match) -> Bool {
        match.league.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("Premier League") == .orderedSame
    }

    private func syncFantasyState(
        managerEntryID: String,
        squad: FantasySquadDisplayData?
    ) async {
        syncWatchFantasyTables()
        FantasySyncStore.persist(managerEntryID: managerEntryID, squad: squad)
        await PreferencesSyncService.shared.syncPreferences()
    }

    private func syncWatchFantasyTables() {
        WatchFantasyTablesStore.persist(managerEntryID: fantasyManagerEntryID, model: fantasyViewModel)
    }
}

func fantasyShouldRefreshInBackground(
    selectedTab _: Int,
    managerEntryID: String
) -> Bool {
    !managerEntryID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

func fantasyShouldShowReauthenticationIndicator(
    hasAuthenticatedBefore: Bool,
    requiresAuthentication: Bool
) -> Bool {
    hasAuthenticatedBefore && requiresAuthentication
}

func fantasyShouldShowLivePlayerIndicator(
    isSeasonActive: Bool,
    hasManagerEntryID: Bool,
    hasPlayerInPlay: Bool
) -> Bool {
    isSeasonActive && hasManagerEntryID && hasPlayerInPlay
}

func fantasyTabMatchIsLiveOrRecentlyFinished(
    _ match: Match,
    now: Date = Date(),
    recentlyFinishedWindow: TimeInterval = 30 * 60
) -> Bool {
    guard let status = match.stabilizedScoreStatus(now: now) else {
        return false
    }

    if MatchStatusFormatter.isInProgress(status) {
        return true
    }

    guard MatchStatusFormatter.isFinished(status),
          let updatedAt = match.updatedAt,
          let finishedAt = fantasyTabISO8601Date(from: updatedAt) else {
        return false
    }

    let elapsed = now.timeIntervalSince(finishedAt)
    return elapsed >= 0 && elapsed < recentlyFinishedWindow
}

private func fantasyTabISO8601Date(from value: String) -> Date? {
    let fractionalFormatter = ISO8601DateFormatter()
    fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return fractionalFormatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
}

#Preview {
    let store = MatchesStore()
    return ContentView(matchesStore: store)
        .environmentObject(PreferencesStore())
        .environmentObject(store)
        .environmentObject(FantasyViewModel())
}
