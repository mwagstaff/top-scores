import Foundation
import os
import SwiftUI
import UIKit
#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.1, *)
struct TopScoresLiveActivityMatchState: Codable, Hashable {
    let matchId: String
    let date: String
    let time: String
    let league: String
    let leagueSubcategory: String?
    let homeTeam: String
    let awayTeam: String
    let homeShortName: String?
    let awayShortName: String?
    let homeLogoKey: String?
    let awayLogoKey: String?
    let homeScore: Int?
    let awayScore: Int?
    let aggregateHomeScore: Int?
    let aggregateAwayScore: Int?
    let firstLegHomeScore: Int?
    let firstLegAwayScore: Int?
    let matchTime: String?
    let penaltyWinner: String?
    let penaltyResult: String?
    let tvChannels: [String]
    let tvLogoKey: String?

    enum CodingKeys: String, CodingKey {
        case matchId
        case date
        case time
        case league
        case leagueSubcategory
        case homeTeam
        case awayTeam
        case homeShortName
        case awayShortName
        case homeLogoKey
        case awayLogoKey
        case homeScore
        case awayScore
        case aggregateHomeScore
        case aggregateAwayScore
        case firstLegHomeScore
        case firstLegAwayScore
        case matchTime
        case penaltyWinner
        case penaltyResult
        case tvChannels
        case tvLogoKey
    }

    init(
        matchId: String,
        date: String,
        time: String,
        league: String,
        leagueSubcategory: String? = nil,
        homeTeam: String,
        awayTeam: String,
        homeShortName: String? = nil,
        awayShortName: String? = nil,
        homeLogoKey: String? = nil,
        awayLogoKey: String? = nil,
        homeScore: Int? = nil,
        awayScore: Int? = nil,
        aggregateHomeScore: Int? = nil,
        aggregateAwayScore: Int? = nil,
        firstLegHomeScore: Int? = nil,
        firstLegAwayScore: Int? = nil,
        matchTime: String? = nil,
        penaltyWinner: String? = nil,
        penaltyResult: String? = nil,
        tvChannels: [String] = [],
        tvLogoKey: String? = nil
    ) {
        self.matchId = matchId
        self.date = date
        self.time = time
        self.league = league
        self.leagueSubcategory = leagueSubcategory
        self.homeTeam = homeTeam
        self.awayTeam = awayTeam
        self.homeShortName = homeShortName
        self.awayShortName = awayShortName
        self.homeLogoKey = homeLogoKey
        self.awayLogoKey = awayLogoKey
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.aggregateHomeScore = aggregateHomeScore
        self.aggregateAwayScore = aggregateAwayScore
        self.firstLegHomeScore = firstLegHomeScore
        self.firstLegAwayScore = firstLegAwayScore
        self.matchTime = matchTime
        self.penaltyWinner = penaltyWinner
        self.penaltyResult = penaltyResult
        self.tvChannels = tvChannels
        self.tvLogoKey = tvLogoKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        matchId = try container.decode(String.self, forKey: .matchId)
        date = try container.decode(String.self, forKey: .date)
        time = try container.decode(String.self, forKey: .time)
        league = try container.decode(String.self, forKey: .league)
        leagueSubcategory = try container.decodeIfPresent(String.self, forKey: .leagueSubcategory)
        homeTeam = try container.decode(String.self, forKey: .homeTeam)
        awayTeam = try container.decode(String.self, forKey: .awayTeam)
        homeShortName = try container.decodeIfPresent(String.self, forKey: .homeShortName)
        awayShortName = try container.decodeIfPresent(String.self, forKey: .awayShortName)
        homeLogoKey = try container.decodeIfPresent(String.self, forKey: .homeLogoKey)
        awayLogoKey = try container.decodeIfPresent(String.self, forKey: .awayLogoKey)
        homeScore = try container.decodeIfPresent(Int.self, forKey: .homeScore)
        awayScore = try container.decodeIfPresent(Int.self, forKey: .awayScore)
        aggregateHomeScore = try container.decodeIfPresent(Int.self, forKey: .aggregateHomeScore)
        aggregateAwayScore = try container.decodeIfPresent(Int.self, forKey: .aggregateAwayScore)
        firstLegHomeScore = try container.decodeIfPresent(Int.self, forKey: .firstLegHomeScore)
        firstLegAwayScore = try container.decodeIfPresent(Int.self, forKey: .firstLegAwayScore)
        matchTime = try container.decodeIfPresent(String.self, forKey: .matchTime)
        penaltyWinner = try container.decodeIfPresent(String.self, forKey: .penaltyWinner)
        penaltyResult = try container.decodeIfPresent(String.self, forKey: .penaltyResult)
        tvChannels = try container.decodeIfPresent([String].self, forKey: .tvChannels) ?? []
        tvLogoKey = try container.decodeIfPresent(String.self, forKey: .tvLogoKey)
    }

    var displayHomeTeam: String {
        TeamIdentityStore.displayShortName(homeShortName, for: homeTeam) ?? homeTeam
    }

    var displayAwayTeam: String {
        TeamIdentityStore.displayShortName(awayShortName, for: awayTeam) ?? awayTeam
    }
}

@available(iOS 16.1, *)
struct TopScoresLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let mode: String
        let generatedAtEpochSeconds: Int
        let delayMinutes: Int
        let fantasyCurrentScore: Int?
        let matches: [TopScoresLiveActivityMatchState]
    }

    let appScope: String
    var startedAtEpochSeconds: Int? = nil
}

final class LiveActivitySyncService {
    @available(iOS 16.1, *)
    private struct ForegroundReconcileResponse {
        let updateContentState: TopScoresLiveActivityAttributes.ContentState?
        let startContentState: TopScoresLiveActivityAttributes.ContentState?
        let requiresActivityRestart: Bool
        let retryForegroundStart: Bool
    }

    static let shared = LiveActivitySyncService()
    private let maxMatchesPerActivityPayload = 6
    private let foregroundActivityStaleAfter: TimeInterval = 30 * 60
    private let staticForegroundActivityStaleAfter: TimeInterval = 4 * 60 * 60

    private let lock = NSLock()
    private let sharedWidgetDiagnosticsQueue = DispatchQueue(
        label: "dev.skynolimit.topscores.widget-diagnostics",
        qos: .utility
    )
    private var started = false
    private var lastForegroundReconcileAt: Date?
    private var lastObservedScenePhase: ScenePhase = .background
    private let foregroundReconcileMinInterval: TimeInterval = 15
    private var pushToStartTask: Task<Void, Never>?
    private var activityUpdatesTask: Task<Void, Never>?
    private var foregroundReconcileTask: Task<Void, Never>?
    private var observedActivityIDs = Set<String>()
    private var activityPushTokenTasks: [String: Task<Void, Never>] = [:]
    private var activityContentTasks: [String: Task<Void, Never>] = [:]
    private var activityStateTasks: [String: Task<Void, Never>] = [:]
    private var endedActivityIDs = Set<String>()
    private var lastUploadedPushToStartTokenHex: String?
    private var pendingPushToStartTokenData: Data?
    private var lastUploadedActivityPushTokenHexByActivityID: [String: String] = [:]
    private var registeredActivityPushTokenHexByActivityID: [String: String] = [:]
    private var recoveryTask: Task<Void, Never>?
    private var attemptedRecoveryThisVisit = false
    private var registrationCheckTask: Task<Void, Never>?
    private var duplicateCleanupInFlight = false
    private var duplicateCleanupRequested = false
    private var isRequestingForegroundActivity = false

    private init() {}

    func start() {
        let signpost = PerformanceSignposter.liveActivity.beginInterval("LiveActivityStart")
        defer { PerformanceSignposter.liveActivity.endInterval("LiveActivityStart", signpost) }

        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()

        if #available(iOS 17.2, *) {
            pushToStartTask = Task(priority: .background) {
                for await tokenData in Activity<TopScoresLiveActivityAttributes>.pushToStartTokenUpdates {
                    await self.uploadPushToStartToken(tokenData)
                    self.scheduleSharedWidgetDiagnosticsFlush()
                }
            }
            diagnosticLog("[LiveActivitySync] Monitoring push-to-start token updates")
        } else {
            diagnosticLog("[LiveActivitySync] pushToStartTokenUpdates requires iOS 17.2+")
        }

        if #available(iOS 16.1, *) {
            diagnosticLog(
                "[LiveActivitySync] Existing ActivityKit activities on start: %d",
                Activity<TopScoresLiveActivityAttributes>.activities.count
            )
            for activity in Activity<TopScoresLiveActivityAttributes>.activities {
                beginObserving(activity)
            }

            Task(priority: .background) {
                _ = await self.enforceSingleActiveActivity(among: Activity<TopScoresLiveActivityAttributes>.activities)
            }
            activityUpdatesTask = Task(priority: .background) {
                for await activity in Activity<TopScoresLiveActivityAttributes>.activityUpdates {
                    self.scheduleSharedWidgetDiagnosticsFlush()
                    self.beginObserving(activity)
                    // Deduplicate immediately when a new activity appears (e.g. a second
                    // push-to-start while one is already active) so the lock screen never
                    // shows two widgets, even when the app never comes to the foreground.
                    let current = Activity<TopScoresLiveActivityAttributes>.activities
                    if current.count > 1 {
                        _ = await self.enforceSingleActiveActivity(among: current)
                    }
                }
            }
            diagnosticLog("[LiveActivitySync] Monitoring activity push token updates")
        }

        // Foreground reconciliation must wait until the app's scene is actually active.
        // start() now runs from didFinishLaunching so activity observers come up early,
        // but triggering a foreground Activity.request here can race before the scene
        // reaches .active and fail with "Target is not foreground".
    }

    func reconcileOnForeground() {
        guard #available(iOS 16.1, *) else { return }
        let now = Date()
        lock.lock()
        if let last = lastForegroundReconcileAt,
           now.timeIntervalSince(last) < foregroundReconcileMinInterval,
           lastObservedScenePhase == .active {
            diagnosticLog(
                "[LiveActivitySync] reconcileOnForeground skipped due to rate limit elapsed=%.2f",
                now.timeIntervalSince(last)
            )
            lock.unlock()
            return
        }
        lastForegroundReconcileAt = now
        lock.unlock()

        diagnosticLog("[LiveActivitySync] reconcileOnForeground scheduling")
        scheduleSharedWidgetDiagnosticsFlush()

        lock.withLock {
            guard foregroundReconcileTask == nil else { return }
            foregroundReconcileTask = Task(priority: .background) {
                await self.reconcileLiveActivityStateOnForeground()
                self.lock.withLock {
                    // A cancelled task may finish after the next foreground visit starts.
                    if !Task.isCancelled { self.foregroundReconcileTask = nil }
                }
            }
        }
    }

    func handleScenePhaseChange(_ newPhase: ScenePhase) {
        scheduleSharedWidgetDiagnosticsFlush()
        let pendingPushToStartTokenData: Data?
        lock.lock()
        lastObservedScenePhase = newPhase
        pendingPushToStartTokenData = newPhase != .active ? self.pendingPushToStartTokenData : nil
        if newPhase == .active {
            if registrationCheckTask == nil {
                registrationCheckTask = Task(priority: .background) { [weak self] in
                    guard #available(iOS 16.1, *) else { return }
                    var check = 0
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(Self.registrationCheckDelay(check))) }
                        catch { return }
                        guard !Task.isCancelled, let self else { return }
                        await self.checkActivityRegistration()
                        check += 1
                    }
                }
            }
        } else {
            registrationCheckTask?.cancel()
            registrationCheckTask = nil
            foregroundReconcileTask?.cancel()
            foregroundReconcileTask = nil
            recoveryTask?.cancel()
            recoveryTask = nil
            if newPhase == .background { attemptedRecoveryThisVisit = false }
            lastForegroundReconcileAt = nil
        }
        lock.unlock()

        if newPhase != .active, let pendingPushToStartTokenData {
            Task(priority: .background) {
                await self.uploadPushToStartToken(pendingPushToStartTokenData)
            }
        }
    }

    @available(iOS 16.1, *)
    private func beginObserving(_ activity: Activity<TopScoresLiveActivityAttributes>) {
        let activityID = activity.id

        lock.lock()
        if observedActivityIDs.contains(activityID) {
            lock.unlock()
            return
        }
        observedActivityIDs.insert(activityID)
        lock.unlock()

        #if DEBUG
        diagnosticLog(
            "[LiveActivitySync] Begin observing activity %@ state=%@ %@",
            activityID,
            String(describing: activity.activityState),
            Self.contentStateSummary(Self.currentContentState(for: activity))
        )
        #endif
        scheduleSharedWidgetDiagnosticsFlush()

        if activity.activityState == .ended || activity.activityState == .dismissed {
            lock.withLock {
                endedActivityIDs.insert(activityID)
                observedActivityIDs.remove(activityID)
            }
            diagnosticLog(
                "[LiveActivitySync] Activity %@ was already %@ when observation began; suppressing token upload",
                activityID,
                String(describing: activity.activityState)
            )
            Task(priority: .background) {
                await self.uploadActivityEnded(
                    activityID: activityID,
                    reason: activity.activityState == .dismissed ? "dismissed" : "ended"
                )
            }
            return
        }

        if let tokenData = activity.pushToken {
            diagnosticLog(
                "[LiveActivitySync] Existing activity push token %@ token=%@",
                activityID,
                Self.shortHex(tokenData)
            )
            enqueueActivityPushTokenUpload(activityID: activityID, tokenData: tokenData)
        }

        if activity.pushToken == nil { reportRegistration("waiting_for_token", activityID: activityID) }
        observePushToken(activity)

        let contentTask: Task<Void, Never>?
        if #available(iOS 16.2, *) {
            contentTask = Task(priority: .background) {
                for await content in activity.contentUpdates {
                    #if DEBUG
                    diagnosticLog(
                        "[LiveActivitySync] Activity content update %@ staleDate=%@ %@",
                        activityID,
                        content.staleDate?.description ?? "nil",
                        Self.contentStateSummary(content.state)
                    )
                    #endif
                    self.scheduleSharedWidgetDiagnosticsFlush()
                }
            }
        } else {
            contentTask = nil
        }

        let stateTask = Task(priority: .background) {
            var ended = false
            for await state in activity.activityStateUpdates {
                diagnosticLog(
                    "[LiveActivitySync] Activity state update %@ state=%@",
                    activityID,
                    String(describing: state)
                )
                self.scheduleSharedWidgetDiagnosticsFlush()
                if state == .ended || state == .dismissed {
                    ended = true
                    _ = self.lock.withLock {
                        self.endedActivityIDs.insert(activityID)
                    }
                    await self.uploadActivityEnded(
                        activityID: activityID,
                        reason: state == .dismissed ? "dismissed" : "ended"
                    )
                    if state == .ended {
                        await activity.end(nil, dismissalPolicy: .immediate)
                        let isAppActive = await MainActor.run {
                            UIApplication.shared.applicationState == .active
                        }
                        if isAppActive {
                            self.lock.withLock { self.lastForegroundReconcileAt = nil }
                            self.reconcileOnForeground()
                        }
                    }
                    break
                }
            }
            self.stopObserving(activityID: activityID, cancelStateTask: false)
            if !ended {
                diagnosticLog("[LiveActivitySync] Activity stream closed without explicit ended state: %@", activityID)
            }
        }

        lock.lock()
        if let contentTask {
            activityContentTasks[activityID] = contentTask
        }
        activityStateTasks[activityID] = stateTask
        lock.unlock()
    }

    static func refreshWithRetry(
        background: Bool, delay: Duration = .seconds(2), request: (Bool) async -> Data?
    ) async -> Data? {
        guard !Task.isCancelled else { return nil }
        if let data = await request(false) { return data }
        guard !background, !Task.isCancelled else { return nil }
        do { try await Task.sleep(for: delay) } catch { return nil }
        guard !Task.isCancelled else { return nil }
        return await request(true)
    }

    static func registrationCheckDelay(_ check: Int) -> Int {
        check == 0 ? 5 : (check == 1 ? 15 : 30)
    }

    @available(iOS 16.1, *)
    private func observePushToken(_ activity: Activity<TopScoresLiveActivityAttributes>) {
        let id = activity.id
        lock.withLock {
            guard observedActivityIDs.contains(id), !endedActivityIDs.contains(id) else { return }
            activityPushTokenTasks[id]?.cancel()
            activityPushTokenTasks[id] = Task(priority: .background) {
                for await token in activity.pushTokenUpdates {
                    guard !Task.isCancelled, Self.canUpdateActivity(in: activity.activityState) else { return }
                    self.scheduleSharedWidgetDiagnosticsFlush()
                    self.enqueueActivityPushTokenUpload(activityID: id, tokenData: token)
                }
            }
        }
    }

    @available(iOS 16.1, *)
    private func checkActivityRegistration() async {
        // Re-fetch the ActivityKit handle instead of relying on the instance
        // that originally subscribed. A missed callback can leave that instance stale.
        for activity in Self.updatableActivities {
            guard !Task.isCancelled else { return }
            let id = activity.id
            beginObserving(activity)
            let token = activity.pushToken
            let registered = lock.withLock { registeredActivityPushTokenHexByActivityID[id] }
            if let token {
                guard registered != Self.hexString(from: token) else { continue }
                if await uploadActivityPushToken(activityID: id, tokenData: token) { continue }
            } else if registered != nil {
                continue
            }
            guard !Task.isCancelled, Self.canUpdateActivity(in: activity.activityState) else { continue }
            observePushToken(activity)
            reportRegistration("observer_restarted", activityID: id)
        }
    }

    private func reportRegistration(_ stage: String, activityID: String?) {
        Task(priority: .utility) {
            guard let endpoint = await endpointURL(path: "live-activity/registration-diagnostics") else { return }
            var payload: [String: Any] = ["stage": stage, "deviceToken": DeviceIdentity.currentToken]
            if let activityID { payload["activityId"] = activityID }
            await sendJSONRequest(url: endpoint, payload: payload, logContext: "registration-diagnostics")
        }
    }

    private func stopObserving(activityID: String, cancelStateTask: Bool) {
        lock.lock()
        let pushTask = activityPushTokenTasks.removeValue(forKey: activityID)
        let contentTask = activityContentTasks.removeValue(forKey: activityID)
        let stateTask = activityStateTasks.removeValue(forKey: activityID)
        lastUploadedActivityPushTokenHexByActivityID.removeValue(forKey: activityID)
        registeredActivityPushTokenHexByActivityID.removeValue(forKey: activityID)
        observedActivityIDs.remove(activityID)
        lock.unlock()

        pushTask?.cancel()
        contentTask?.cancel()
        if cancelStateTask {
            stateTask?.cancel()
        }
    }

    private func enqueueActivityPushTokenUpload(activityID: String, tokenData: Data) {
        Task(priority: .background) { [weak self] in
            guard let self else { return }
            let registered = await self.uploadActivityPushToken(
                activityID: activityID,
                tokenData: tokenData
            )
            if registered {
                let current = Activity<TopScoresLiveActivityAttributes>.activities
                if current.count > 1 {
                    _ = await self.enforceSingleActiveActivity(among: current)
                }
            }
        }
    }

    @available(iOS 16.1, *)
    private func reconcileLiveActivityStateOnForeground() async {
        let signpost = PerformanceSignposter.liveActivity.beginInterval("LiveActivityForegroundReconcile")
        defer { PerformanceSignposter.liveActivity.endInterval("LiveActivityForegroundReconcile", signpost) }

        guard !Task.isCancelled else { return }
        diagnosticLog(
            "[LiveActivitySync] reconcileLiveActivityStateOnForeground begin activeCount=%d",
            Activity<TopScoresLiveActivityAttributes>.activities.count
        )
        scheduleSharedWidgetDiagnosticsFlush()

        let activeActivities = await enforceSingleActiveActivity(among: Activity<TopScoresLiveActivityAttributes>.activities)
        if activeActivities.isEmpty {
            diagnosticLog("[LiveActivitySync] Foreground reconcile found no active local activities")
        } else {
            for activity in activeActivities {
                #if DEBUG
                diagnosticLog(
                    "[LiveActivitySync] Foreground reconcile active activity %@ state=%@ tokenPresent=%d %@",
                    activity.id,
                    String(describing: activity.activityState),
                    activity.pushToken == nil ? 0 : 1,
                    Self.contentStateSummary(Self.currentContentState(for: activity))
                )
                #endif
                if let tokenData = activity.pushToken {
                    await uploadActivityPushToken(activityID: activity.id, tokenData: tokenData, retryRegistered: activity.activityState == .stale)
                }
            }
        }

        let reportedToken = activeActivities.first?.pushToken
        let reconcileResponse = await requestLiveActivityReconcile(activities: activeActivities)
        guard !Task.isCancelled else { return }
        // Re-check Activity.activities here rather than using the snapshot captured before
        // the HTTP call, in case a push-to-start arrived during the round-trip.
        let currentActivities = await enforceSingleActiveActivity(
            among: Activity<TopScoresLiveActivityAttributes>.activities
        )
        diagnosticLog(
            "[LiveActivitySync] reconcile response currentActiveCount=%d hasForegroundUpdate=%d hasForegroundStart=%d requiresRestart=%d",
            currentActivities.count,
            reconcileResponse.updateContentState == nil ? 0 : 1,
            reconcileResponse.startContentState == nil ? 0 : 1,
            reconcileResponse.requiresActivityRestart ? 1 : 0
        )
        scheduleSharedWidgetDiagnosticsFlush()

        if let content = reconcileResponse.updateContentState ?? reconcileResponse.startContentState {
            await updateForegroundActivities(currentActivities, contentState: content)
            if currentActivities.isEmpty, reconcileResponse.startContentState != nil {
                await startForegroundActivityIfNeeded(contentState: content)
            } else if Self.shouldReplaceActivity(
                requested: reconcileResponse.requiresActivityRestart,
                reportedIDs: activeActivities.map(\.id),
                currentIDs: currentActivities.map(\.id)
            ), let activity = currentActivities.first,
               await MainActor.run(body: { UIApplication.shared.applicationState == .active }),
               !Task.isCancelled, activity.pushToken == reportedToken {
                if reportedToken == nil {
                    // Keep the refreshed card if ActivityKit refuses the replacement.
                    await startForegroundActivityIfNeeded(contentState: content, replacingTokenlessID: activity.id)
                } else {
                    stopObserving(activityID: activity.id, cancelStateTask: true)
                    await activity.end(nil, dismissalPolicy: .immediate)
                    await uploadActivityEnded(activityID: activity.id, reason: "token_invalidated")
                    await startForegroundActivityIfNeeded(contentState: content)
                }
            }
        }
        scheduleRecoveryIfNeeded(waitingForRemoteStart: reconcileResponse.retryForegroundStart)
        #if DEBUG
        await fetchServerDebugState()
        #endif
    }

    static func shouldReplaceActivity(requested: Bool, reportedIDs: [String], currentIDs: [String]) -> Bool {
        requested && reportedIDs.count == 1 && currentIDs == reportedIDs
    }

    // Give ActivityKit time to register. Limit automatic replacement to one
    // follow-up per visit if the phone keeps returning tokenless activities.
    @available(iOS 16.1, *)
    private func scheduleRecoveryIfNeeded(waitingForRemoteStart: Bool) {
        guard waitingForRemoteStart || Self.updatableActivities.contains(where: { $0.pushToken == nil }) else { return }
        lock.withLock {
            guard lastObservedScenePhase == .active, recoveryTask == nil, !attemptedRecoveryThisVisit else { return }
            recoveryTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(130)) } catch { return }
                guard let self, !Task.isCancelled,
                      waitingForRemoteStart || Self.updatableActivities.contains(where: { $0.pushToken == nil }) else { return }
                self.lock.withLock { self.attemptedRecoveryThisVisit = true }
                self.reconcileOnForeground()
            }
        }
    }

    func refreshStaleActivityInBackground() async {
        guard #available(iOS 16.1, *), !Task.isCancelled,
              let activity = Self.updatableActivities.first(where: { $0.activityState == .stale || $0.pushToken == nil }) else { return }
        if let token = activity.pushToken {
            await uploadActivityPushToken(activityID: activity.id, tokenData: token, retryRegistered: true)
        }
        let response = await requestLiveActivityReconcile(activities: [activity], background: true)
        guard !Task.isCancelled, let content = response.updateContentState else { return }
        await updateForegroundActivities([activity], contentState: content)
    }

    // Ended activities can remain on the Lock Screen for four hours. Their
    // presence in Activity.activities must not block a replacement or get
    // reported to the server as an activity that can still receive updates.
    @available(iOS 16.1, *)
    static func canUpdateActivity(in state: ActivityState) -> Bool {
        state == .active || state == .stale
    }

    @available(iOS 16.1, *)
    private static var updatableActivities: [Activity<TopScoresLiveActivityAttributes>] {
        Activity<TopScoresLiveActivityAttributes>.activities.filter {
            canUpdateActivity(in: $0.activityState)
        }
    }

    @available(iOS 16.1, *)
    private func enforceSingleActiveActivity(
        among activities: [Activity<TopScoresLiveActivityAttributes>]
    ) async -> [Activity<TopScoresLiveActivityAttributes>] {
        let signpost = PerformanceSignposter.liveActivity.beginInterval("LiveActivityEnforceSingle")
        defer { PerformanceSignposter.liveActivity.endInterval("LiveActivityEnforceSingle", signpost) }

        let shouldCleanUp = lock.withLock {
            guard !duplicateCleanupInFlight else {
                duplicateCleanupRequested = true
                return false
            }
            duplicateCleanupInFlight = true
            return true
        }
        guard shouldCleanUp else { return Self.updatableActivities }
        defer {
            let shouldRepeat = lock.withLock {
                duplicateCleanupInFlight = false
                let requested = duplicateCleanupRequested
                duplicateCleanupRequested = false
                return requested
            }
            if shouldRepeat {
                Task(priority: .background) {
                    _ = await self.enforceSingleActiveActivity(among: Activity<TopScoresLiveActivityAttributes>.activities)
                }
            }
        }

        for activity in activities where activity.activityState == .ended {
            stopObserving(activityID: activity.id, cancelStateTask: true)
            _ = lock.withLock { endedActivityIDs.insert(activity.id) }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        let activities = activities.filter { Self.canUpdateActivity(in: $0.activityState) }
        guard activities.count > 1 else { return activities }

        let sortedActivities = activities.sorted { lhs, rhs in
            let leftStarted = lhs.attributes.startedAtEpochSeconds ?? 0
            let rightStarted = rhs.attributes.startedAtEpochSeconds ?? 0
            if leftStarted != rightStarted { return leftStarted > rightStarted }
            return lhs.id > rhs.id
        }

        guard var survivor = sortedActivities.first else { return [] }

        diagnosticLog(
            "[LiveActivitySync] Found %d active activities; keeping %@ and ending duplicates",
            activities.count,
            survivor.id
        )

        // Upload the survivor's push token BEFORE ending duplicates so the server
        // registers the correct activity before any activity-ended call arrives.
        // This prevents a race where activity-ended (for a duplicate) clears the
        // server state before the survivor's token upload lands, causing the server
        // to fire another push-to-start and creating an infinite loop.
        var survivorRegistered = false
        if let survivorToken = survivor.pushToken {
            survivorRegistered = await uploadActivityPushToken(
                activityID: survivor.id,
                tokenData: survivorToken
            )
            diagnosticLog("[LiveActivitySync] Pre-uploaded survivor token before ending duplicates %@", survivor.id)
        }

        // If registration is unavailable, keep a known update target when possible.
        // Cleanup must still work offline: retaining every fallback leaves a stack
        // of stale cards indefinitely. Token observation continues for the survivor.
        let registeredIDs = lock.withLock {
            Set(registeredActivityPushTokenHexByActivityID.keys)
        }
        let survivorID = Self.duplicateSurvivorID(
            newestFirst: sortedActivities.map(\.id),
            registeredIDs: registeredIDs,
            newestRegistrationAccepted: survivorRegistered
        )
        if let fallback = sortedActivities.first(where: { $0.id == survivorID }) {
            survivor = fallback
        }
        guard Self.canUpdateActivity(in: survivor.activityState) else { return Self.updatableActivities }
        for duplicate in sortedActivities where duplicate.id != survivor.id {
            diagnosticLog("[LiveActivitySync] Ending duplicate activity %@", duplicate.id)
            _ = lock.withLock { endedActivityIDs.insert(duplicate.id) }
            stopObserving(activityID: duplicate.id, cancelStateTask: true)
            await duplicate.end(nil, dismissalPolicy: .immediate)
            await uploadActivityEnded(activityID: duplicate.id)
        }

        return [survivor]
    }

    static func duplicateSurvivorID(
        newestFirst: [String],
        registeredIDs: Set<String>,
        newestRegistrationAccepted: Bool
    ) -> String? {
        if newestRegistrationAccepted { return newestFirst.first }
        return newestFirst.first(where: { registeredIDs.contains($0) }) ?? newestFirst.first
    }

    private func uploadPushToStartToken(_ tokenData: Data) async {
        let tokenHex = Self.hexString(from: tokenData)
        let isAppActive = await MainActor.run {
            UIApplication.shared.applicationState == .active
        }
        if isAppActive {
            lock.withLock {
                pendingPushToStartTokenData = tokenData
            }
            diagnosticLog("[LiveActivitySync] Deferring push-to-start token upload while app is active")
            return
        }

        let shouldUpload = lock.withLock {
            let shouldUpload = lastUploadedPushToStartTokenHex != tokenHex
            if shouldUpload {
                lastUploadedPushToStartTokenHex = tokenHex
                pendingPushToStartTokenData = nil
            }
            return shouldUpload
        }
        guard shouldUpload else { return }

        guard let endpoint = await endpointURL(path: "live-activity/push-to-start-token") else { return }
        #if DEBUG
        diagnosticLog(
            "[LiveActivitySync] Upload push-to-start token token=%@ appState=%@",
            Self.shortHex(tokenData),
            await MainActor.run { String(describing: UIApplication.shared.applicationState) }
        )
        #endif
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "pushToStartToken": tokenHex,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild }
        ]
        await sendJSONRequest(url: endpoint, payload: payload, logContext: "push-to-start")
    }

    @discardableResult
    private func uploadActivityPushToken(activityID: String, tokenData: Data, retryRegistered: Bool = false) async -> Bool {
        let tokenHex = Self.hexString(from: tokenData)
        let uploadDecision = lock.withLock {
            if endedActivityIDs.contains(activityID) {
                return (shouldUpload: false, suppressedEnded: true, alreadyRegistered: false)
            }
            let alreadyRegistered =
                registeredActivityPushTokenHexByActivityID[activityID] == tokenHex
            let shouldUpload = (retryRegistered && alreadyRegistered) || lastUploadedActivityPushTokenHexByActivityID[activityID] != tokenHex
            if shouldUpload {
                lastUploadedActivityPushTokenHexByActivityID[activityID] = tokenHex
            }
            return (
                shouldUpload: shouldUpload,
                suppressedEnded: false,
                alreadyRegistered: alreadyRegistered
            )
        }
        guard uploadDecision.shouldUpload else {
            if uploadDecision.suppressedEnded {
                diagnosticLog("[LiveActivitySync] Suppressed activity token upload for ended activity %@", activityID)
            }
            return uploadDecision.alreadyRegistered
        }

        reportRegistration("token_available", activityID: activityID)
        guard let endpoint = await endpointURL(path: "live-activity/activity-token") else {
            lock.withLock {
                if lastUploadedActivityPushTokenHexByActivityID[activityID] == tokenHex {
                    lastUploadedActivityPushTokenHexByActivityID.removeValue(forKey: activityID)
                }
            }
            return false
        }
        let activity = Activity<TopScoresLiveActivityAttributes>.activities.first { $0.id == activityID }
        let generatedAtEpochSeconds = Self.currentContentState(for: activityID)?.generatedAtEpochSeconds
        diagnosticLog(
            "[LiveActivitySync] Upload activity token activityId=%@ token=%@ generatedAt=%@",
            activityID,
            Self.shortHex(tokenData),
            String(describing: generatedAtEpochSeconds)
        )
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "activityId": activityID,
            "activityPushToken": tokenHex,
            "activityStartedAtEpochSeconds": activity?.attributes.startedAtEpochSeconds as Any,
            "activityGeneratedAtEpochSeconds": generatedAtEpochSeconds as Any,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild }
        ]
        for attempt in 0..<3 {
            guard !Task.isCancelled else { break }
            if let data = await sendJSONRequestReturningData(
                url: endpoint,
                payload: payload,
                logContext: "activity-token"
            ), Self.activityTokenRegistrationWasAccepted(data) {
                lock.withLock {
                    registeredActivityPushTokenHexByActivityID[activityID] = tokenHex
                }
                reportRegistration("registered", activityID: activityID)
                return true
            }
            do { try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000) }
            catch { break }
        }
        lock.withLock {
            if lastUploadedActivityPushTokenHexByActivityID[activityID] == tokenHex {
                lastUploadedActivityPushTokenHexByActivityID.removeValue(forKey: activityID)
            }
        }
        if !Task.isCancelled { reportRegistration("registration_failed", activityID: activityID) }
        return false
    }

    static func activityTokenRegistrationWasAccepted(_ data: Data) -> Bool {
        guard let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              response["success"] as? Bool == true else {
            return false
        }
        return response["ignored"] as? Bool != true
    }

    private func uploadActivityStarted(
        activityID: String,
        generatedAtEpochSeconds: Int?,
        contentState: TopScoresLiveActivityAttributes.ContentState
    ) async {
        guard let endpoint = await endpointURL(path: "live-activity/activity-started") else { return }
        let encoder = JSONEncoder()
        let encodedContentState = try? encoder.encode(contentState)
        let contentStateJSONObject = encodedContentState.flatMap { data in
            try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
        #if DEBUG
        diagnosticLog(
            "[LiveActivitySync] Upload activity-started activityId=%@ generatedAt=%@ contentBytes=%d %@",
            activityID,
            String(describing: generatedAtEpochSeconds),
            encodedContentState?.count ?? 0,
            Self.contentStateSummary(contentState)
        )
        #endif
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "activityId": activityID,
            "activityGeneratedAtEpochSeconds": generatedAtEpochSeconds as Any,
            "contentState": contentStateJSONObject as Any,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild }
        ]
        await sendJSONRequest(url: endpoint, payload: payload, logContext: "activity-started")
    }

    private func uploadActivityEnded(activityID: String, reason: String = "ended") async {
        guard let endpoint = await endpointURL(path: "live-activity/activity-ended") else { return }
        let activeCount: Int
        if #available(iOS 16.1, *) {
            activeCount = Self.updatableActivities.count
        } else {
            activeCount = -1
        }
        diagnosticLog(
            "[LiveActivitySync] Upload activity-ended activityId=%@ reason=%@ activeCount=%d",
            activityID,
            reason,
            activeCount
        )
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "activityId": activityID,
            "activityGeneratedAtEpochSeconds": Self.currentContentState(for: activityID)?.generatedAtEpochSeconds as Any,
            "activeActivityCount": activeCount,
            "reason": reason,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild }
        ]
        await sendJSONRequest(url: endpoint, payload: payload, logContext: "activity-ended")
    }

    @available(iOS 16.1, *)
    private func requestLiveActivityReconcile(
        activities activeActivities: [Activity<TopScoresLiveActivityAttributes>],
        background: Bool = false
    ) async -> ForegroundReconcileResponse {
        let emptyResponse = ForegroundReconcileResponse(
            updateContentState: nil,
            startContentState: nil,
            requiresActivityRestart: false,
            retryForegroundStart: false
        )
        guard let endpoint = await endpointURL(path: "live-activity/reconcile") else { return emptyResponse }
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild },
            // Reconcile existing activities too. ActivityKit can retain stale content
            // after a missed APNs update, so a foreground refresh must not be limited
            // to the no-activity start path.
            "force": !background,
            "trigger": background ? "activity_background_refresh" : "app_foreground",
            "activeActivityCount": activeActivities.count,
            "activeActivityIds": activeActivities.map { $0.id }
        ]
        #if DEBUG
        diagnosticLog(
            "[LiveActivitySync] Reconcile request activeCount=%d force=%d ids=%@",
            activeActivities.count,
            background ? 0 : 1,
            activeActivities.map { $0.id }.joined(separator: ",")
        )
        #endif
        let response = await Self.refreshWithRetry(background: background) { retry in
            var request = payload
            if retry {
                let latest = Self.updatableActivities
                request["activeActivityCount"] = latest.count
                request["activeActivityIds"] = latest.map(\.id)
                self.reportRegistration("refresh_retry", activityID: latest.first?.id)
            }
            return await self.sendJSONRequestReturningData(url: endpoint, payload: request, logContext: "live-activity-reconcile")
        }
        guard let responseData = response else {
            if !Task.isCancelled { reportRegistration("refresh_failed", activityID: activeActivities.first?.id) }
            return emptyResponse
        }
        diagnosticLog("[LiveActivitySync] Reconcile response bytes=%d", responseData.count)
        guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            diagnosticLog("[LiveActivitySync] Reconcile response JSON decode failed")
            return emptyResponse
        }

        func decodeContentState(key: String) -> TopScoresLiveActivityAttributes.ContentState? {
            guard let envelope = json[key] as? [String: Any],
                  let rawContentState = envelope["contentState"],
                  let contentStateData = try? JSONSerialization.data(withJSONObject: rawContentState),
                  let contentState = try? JSONDecoder().decode(
                    TopScoresLiveActivityAttributes.ContentState.self,
                    from: contentStateData
                  ) else {
                return nil
            }
            let sanitized = sanitizedContentState(contentState)
            if sanitized.matches.count != contentState.matches.count {
                diagnosticLog(
                    "[LiveActivitySync] Trimmed %@ content state matches from %d to %d",
                    key,
                    contentState.matches.count,
                    sanitized.matches.count
                )
            }
            return sanitized
        }

        let updateContentState = decodeContentState(key: "foregroundUpdate")
        let startContentState = decodeContentState(key: "foregroundStart")
        let requiresActivityRestart = json["requiresActivityRestart"] as? Bool ?? false
        #if DEBUG
        if let updateContentState {
            diagnosticLog("[LiveActivitySync] Reconcile foregroundUpdate %@", Self.contentStateSummary(updateContentState))
        }
        if let startContentState {
            diagnosticLog("[LiveActivitySync] Reconcile foregroundStart %@", Self.contentStateSummary(startContentState))
        }
        #endif
        return ForegroundReconcileResponse(
            updateContentState: updateContentState,
            startContentState: startContentState,
            requiresActivityRestart: requiresActivityRestart,
            retryForegroundStart: json["retryForegroundStart"] as? Bool ?? false
        )
    }

    @available(iOS 16.1, *)
    private func updateForegroundActivities(
        _ activities: [Activity<TopScoresLiveActivityAttributes>],
        contentState: TopScoresLiveActivityAttributes.ContentState
    ) async {
        let sanitizedState = sanitizedContentState(contentState)
        let staleDate = Date().addingTimeInterval(staleAfter(for: sanitizedState))
        for activity in activities where Self.canUpdateActivity(in: activity.activityState) {
            let currentState = Self.currentContentState(for: activity)
            guard sanitizedState.generatedAtEpochSeconds >= currentState.generatedAtEpochSeconds else {
                diagnosticLog(
                    "[LiveActivitySync] Skipped older foreground update activityId=%@ currentGeneratedAt=%d responseGeneratedAt=%d",
                    activity.id,
                    currentState.generatedAtEpochSeconds,
                    sanitizedState.generatedAtEpochSeconds
                )
                continue
            }
            if #available(iOS 16.2, *) {
                await activity.update(.init(state: sanitizedState, staleDate: staleDate))
            } else {
                await activity.update(using: sanitizedState)
            }
            diagnosticLog(
                "[LiveActivitySync] Applied foreground update activityId=%@ staleDate=%@ %@",
                activity.id,
                staleDate.description,
                Self.contentStateSummary(sanitizedState)
            )
        }
    }

    @available(iOS 16.1, *)
    private func startForegroundActivityIfNeeded(
        contentState: TopScoresLiveActivityAttributes.ContentState,
        replacingTokenlessID: String? = nil
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            diagnosticLog("[LiveActivitySync] Foreground start skipped: activities not enabled")
            await reportForegroundStartFailed(reason: "activities_not_enabled")
            return
        }
        let isAppActive = await MainActor.run {
            UIApplication.shared.applicationState == .active
        }
        guard isAppActive else {
            diagnosticLog("[LiveActivitySync] Foreground start skipped: app is not active")
            return
        }

        let shouldProceed = lock.withLock { () -> Bool in
            if isRequestingForegroundActivity {
                return false
            }
            isRequestingForegroundActivity = true
            return true
        }
        guard shouldProceed else {
            diagnosticLog("[LiveActivitySync] Foreground start skipped: request already in flight")
            return
        }
        defer {
            lock.withLock {
                isRequestingForegroundActivity = false
            }
        }

        let current = Self.updatableActivities
        guard !Task.isCancelled else { return }
        if let replacingTokenlessID {
            guard current.count == 1, current[0].id == replacingTokenlessID, current[0].pushToken == nil else { return }
        } else if !current.isEmpty {
            return
        }
        do {
            let attributes = TopScoresLiveActivityAttributes(appScope: "top-scores", startedAtEpochSeconds: Int(Date().timeIntervalSince1970))
            let sanitizedState = sanitizedContentState(contentState)
            let staleAfterSeconds = staleAfter(for: sanitizedState)
            let staleDate = Date().addingTimeInterval(staleAfterSeconds)
            #if DEBUG
            diagnosticLog(
                "[LiveActivitySync] Foreground Activity.request begin staleAfter=%.0f %@",
                staleAfterSeconds,
                Self.contentStateSummary(sanitizedState)
            )
            #endif
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: sanitizedState, staleDate: staleDate),
                pushType: .token
            )
            diagnosticLog(
                "[LiveActivitySync] Foreground start succeeded activityId=%@ staleDate=%@",
                activity.id,
                staleDate.description
            )
            AppMetricsService.shared.fireActivity("live_activity_started", apiBaseURL: PreferencesStore.loadSnapshot().apiBaseURL)
            scheduleSharedWidgetDiagnosticsFlush()
            beginObserving(activity)
            await uploadActivityStarted(
                activityID: activity.id,
                generatedAtEpochSeconds: sanitizedState.generatedAtEpochSeconds,
                contentState: sanitizedState
            )
            if replacingTokenlessID != nil {
                _ = await enforceSingleActiveActivity(among: Self.updatableActivities)
            }
        } catch {
            diagnosticLog("[LiveActivitySync] Foreground start failed: %@", error.localizedDescription)
            await reportForegroundStartFailed(reason: error.localizedDescription)
        }
    }

    private func staleAfter(for contentState: TopScoresLiveActivityAttributes.ContentState) -> TimeInterval {
        if contentState.mode.contains("upcoming") || contentState.mode.contains("finished") {
            return staticForegroundActivityStaleAfter
        }
        return foregroundActivityStaleAfter
    }

    private func reportForegroundStartFailed(reason: String) async {
        guard let endpoint = await endpointURL(path: "live-activity/foreground-start-failed") else { return }
        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild },
            "error": reason
        ]
        await sendJSONRequest(url: endpoint, payload: payload, logContext: "foreground-start-failed")
    }

    private func fetchServerDebugState() async {
        guard var endpoint = await endpointURL(path: "live-activity/test/state") else { return }
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "userDeviceToken", value: DeviceIdentity.currentToken)]
        if let url = components?.url {
            endpoint = url
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        DeviceIdentity.applyHeader(to: &request)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                diagnosticLog("[LiveActivitySync] live-activity-test-state failed: invalid response type")
                return
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? "No response body"
                diagnosticLog("[LiveActivitySync] live-activity-test-state failed: HTTP %d - %@", httpResponse.statusCode, body)
                return
            }
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            else {
                diagnosticLog("[LiveActivitySync] live-activity-test-state failed: invalid JSON")
                return
            }
            diagnosticLog(
                "[LiveActivitySync] Server debug state %@",
                Self.serverDebugSummary(json)
            )
        } catch {
            diagnosticLog("[LiveActivitySync] live-activity-test-state failed: %@", error.localizedDescription)
        }
    }

    private func endpointURL(path: String) async -> URL? {
        let snapshot = PreferencesStore.loadSnapshot()
        guard let baseURL = URL(string: snapshot.apiBaseURL) else {
            diagnosticLog("[LiveActivitySync] Invalid API base URL: %@", snapshot.apiBaseURL)
            return nil
        }
        return baseURL.appendingPathComponent(path)
    }

    private func sendJSONRequestReturningData(url: URL, payload: [String: Any], logContext: String) async -> Data? {
        var request = URLRequest(url: url)
        if logContext == "live-activity-reconcile" { request.timeoutInterval = 20 }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        DeviceIdentity.applyHeader(to: &request)

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            #if DEBUG
            diagnosticLog(
                "[LiveActivitySync] %@ request url=%@ payload=%@ bytes=%d",
                logContext,
                url.absoluteString,
                Self.requestPayloadSummary(payload),
                request.httpBody?.count ?? 0
            )
            #endif
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                diagnosticLog("[LiveActivitySync] %@ failed: invalid response type", logContext)
                return nil
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                #if DEBUG
                let body = String(data: data, encoding: .utf8) ?? "No response body"
                diagnosticLog("[LiveActivitySync] %@ failed: HTTP %d - %@", logContext, httpResponse.statusCode, body)
                #endif
                return nil
            }
            diagnosticLog("[LiveActivitySync] %@ succeeded: HTTP %d bytes=%d", logContext, httpResponse.statusCode, data.count)
            return data
        } catch {
            if logContext == "live-activity-reconcile", (error as? URLError)?.code == .timedOut {
                reportRegistration("refresh_timeout", activityID: (payload["activeActivityIds"] as? [String])?.first)
            }
            diagnosticLog("[LiveActivitySync] %@ failed: %@", logContext, error.localizedDescription)
            return nil
        }
    }

    private func sendJSONRequest(url: URL, payload: [String: Any], logContext: String) async {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        DeviceIdentity.applyHeader(to: &request)

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            #if DEBUG
            diagnosticLog(
                "[LiveActivitySync] %@ request url=%@ payload=%@ bytes=%d",
                logContext,
                url.absoluteString,
                Self.requestPayloadSummary(payload),
                request.httpBody?.count ?? 0
            )
            #endif
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                diagnosticLog("[LiveActivitySync] %@ failed: invalid response type", logContext)
                return
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                #if DEBUG
                let body = String(data: data, encoding: .utf8) ?? "No response body"
                diagnosticLog("[LiveActivitySync] %@ failed: HTTP %d - %@", logContext, httpResponse.statusCode, body)
                #endif
                return
            }
            diagnosticLog("[LiveActivitySync] %@ succeeded: HTTP %d bytes=%d", logContext, httpResponse.statusCode, data.count)
        } catch {
            diagnosticLog("[LiveActivitySync] %@ failed: %@", logContext, error.localizedDescription)
        }
    }

    private static func requestPayloadSummary(_ payload: [String: Any]) -> String {
        let summarized = payload.reduce(into: [String: Any]()) { result, entry in
            let key = entry.key
            if key.lowercased().contains("token") {
                result[key] = shortString(String(describing: entry.value))
            } else if key == "contentState", let state = entry.value as? [String: Any] {
                let matches = state["matches"] as? [[String: Any]] ?? []
                result[key] = [
                    "mode": state["mode"] ?? "nil",
                    "generatedAtEpochSeconds": state["generatedAtEpochSeconds"] ?? "nil",
                    "delayMinutes": state["delayMinutes"] ?? "nil",
                    "matchCount": matches.count,
                    "matches": matches.prefix(6).map { match in
                        [
                            "homeTeam": match["homeTeam"] ?? "",
                            "awayTeam": match["awayTeam"] ?? "",
                            "homeShortName": match["homeShortName"] ?? "nil",
                            "awayShortName": match["awayShortName"] ?? "nil",
                            "matchTime": match["matchTime"] ?? "nil",
                        ]
                    },
                ]
            } else if key == "activeActivityIds", let ids = entry.value as? [String] {
                result[key] = ids
            } else {
                result[key] = entry.value
            }
        }
        guard
            let data = try? JSONSerialization.data(withJSONObject: summarized, options: [.sortedKeys]),
            let string = String(data: data, encoding: .utf8)
        else {
            return String(describing: summarized)
        }
        return string
    }

    private static func shortString(_ value: String) -> String {
        guard value.count > 16 else { return value }
        return "\(value.prefix(16))..."
    }

    private func scheduleSharedWidgetDiagnosticsFlush() {
        #if DEBUG
        sharedWidgetDiagnosticsQueue.async { [weak self] in
            self?.flushSharedWidgetDiagnostics()
        }
        #endif
    }

    private func flushSharedWidgetDiagnostics() {
        #if DEBUG
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppGroupConfig.identifier)?
            .appendingPathComponent(AppGroupConfig.liveActivityDiagnosticsFileName)
        else { return }
        guard let contents = try? String(contentsOf: url, encoding: .utf8) else { return }
        let entries = contents
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
        guard !entries.isEmpty else { return }

        try? FileManager.default.removeItem(at: url)
        for entry in entries {
            diagnosticLog("%@", entry)
        }
        Task(priority: .background) {
            await self.uploadWidgetDiagnostics(entries)
        }
        #endif
    }

    #if DEBUG
    private func uploadWidgetDiagnostics(_ entries: [String]) async {
        guard !entries.isEmpty else { return }
        guard let endpoint = await endpointURL(path: "live-activity/widget-diagnostics") else { return }

        var activeActivitySummaries: [[String: Any]] = []
        var activeActivityCount = 0
        if #available(iOS 16.1, *) {
            let activities = Activity<TopScoresLiveActivityAttributes>.activities
            activeActivityCount = activities.count
            activeActivitySummaries = activities.prefix(8).map { activity in
                let state = Self.currentContentState(for: activity)
                return [
                    "activityId": activity.id,
                    "activityState": String(describing: activity.activityState),
                    "pushTokenPresent": activity.pushToken == nil ? false : true,
                    "content": Self.contentStateSummary(state),
                ]
            }
        }

        let payload: [String: Any] = [
            "deviceToken": DeviceIdentity.currentToken,
            "isDevelopmentBuild": await MainActor.run { NotificationManager.shared.isDevelopmentBuild },
            "entries": Array(entries.suffix(80)),
            "activeActivityCount": activeActivityCount,
            "activeActivities": activeActivitySummaries,
        ]
        await sendJSONRequest(url: endpoint, payload: payload, logContext: "widget-diagnostics")
    }
    #endif

    private func sanitizedContentState(
        _ state: TopScoresLiveActivityAttributes.ContentState
    ) -> TopScoresLiveActivityAttributes.ContentState {
        let trimmedMatches = Array(state.matches.prefix(maxMatchesPerActivityPayload))
        guard trimmedMatches.count != state.matches.count else { return state }
        return TopScoresLiveActivityAttributes.ContentState(
            mode: state.mode,
            generatedAtEpochSeconds: state.generatedAtEpochSeconds,
            delayMinutes: state.delayMinutes,
            fantasyCurrentScore: state.fantasyCurrentScore,
            matches: trimmedMatches
        )
    }

    private static func hexString(from data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private static func shortHex(_ data: Data) -> String {
        String(hexString(from: data).prefix(16))
    }

    @available(iOS 16.1, *)
    private static func currentContentState(
        for activityID: String
    ) -> TopScoresLiveActivityAttributes.ContentState? {
        Activity<TopScoresLiveActivityAttributes>.activities.first(where: { $0.id == activityID })?.content.state
    }

    @available(iOS 16.1, *)
    private static func currentContentState(
        for activity: Activity<TopScoresLiveActivityAttributes>
    ) -> TopScoresLiveActivityAttributes.ContentState {
        activity.content.state
    }

    private static func contentStateSummary(_ state: TopScoresLiveActivityAttributes.ContentState) -> String {
        let matches = state.matches.prefix(6).map { match in
            let score: String
            if let home = match.homeScore, let away = match.awayScore {
                score = "\(home)-\(away)"
            } else {
                score = "nil"
            }
            let channels = match.tvChannels.isEmpty ? "noCh" : match.tvChannels.joined(separator: ",")
            return "\(match.displayHomeTeam) v \(match.displayAwayTeam) \(score) \(match.matchTime ?? "nil") ch=[\(channels)] tvLogo=\(match.tvLogoKey ?? "nil")"
        }.joined(separator: " | ")
        let fantasyScoreSummary = state.fantasyCurrentScore.map { " ff=\($0)" } ?? ""
        return "mode=\(state.mode) generatedAt=\(state.generatedAtEpochSeconds) delay=\(state.delayMinutes)\(fantasyScoreSummary) matches=\(state.matches.count) [\(matches)]"
    }

    private static func serverDebugSummary(_ json: [String: Any]) -> String {
        let liveActivity = json["liveActivity"] as? [String: Any]
        let serverPresentation = json["serverPresentation"] as? [String: Any]
        let currentActivityId = String(describing: liveActivity?["currentActivityId"] ?? "nil")
        let lastDispatchAt = String(describing: liveActivity?["lastDispatchAt"] ?? "nil")
        let currentActivityTokenUpdatedAt = String(describing: liveActivity?["currentActivityTokenUpdatedAt"] ?? "nil")
        let mode = String(describing: serverPresentation?["mode"] ?? "nil")
        let delayMinutes = String(describing: serverPresentation?["delayMinutes"] ?? "nil")
        let payloadMetrics = (serverPresentation?["debug"] as? [String: Any])?["payloadMetrics"] as? [String: Any]
        let contentStateBytes = String(describing: payloadMetrics?["contentStateBytes"] ?? "nil")
        let archiveEstimateBytes = String(describing: payloadMetrics?["archiveEstimateBytes"] ?? "nil")
        let matches = (serverPresentation?["matches"] as? [[String: Any]] ?? []).prefix(6).map { match in
            let homeTeam = String(describing: match["homeTeam"] ?? "")
            let awayTeam = String(describing: match["awayTeam"] ?? "")
            let homeScore = String(describing: match["homeScore"] ?? "nil")
            let awayScore = String(describing: match["awayScore"] ?? "nil")
            let matchTime = String(describing: match["matchTime"] ?? "nil")
            let channels = (match["tvChannels"] as? [String] ?? [])
            let channelStr = channels.isEmpty ? "noCh" : channels.joined(separator: ",")
            return "\(homeTeam) v \(awayTeam) \(homeScore)-\(awayScore) \(matchTime) ch=[\(channelStr)]"
        }.joined(separator: " | ")
        let fantasyScore = String(describing: serverPresentation?["fantasyCurrentScore"] ?? "nil")
        return "activityId=\(currentActivityId) tokenUpdatedAt=\(currentActivityTokenUpdatedAt) lastDispatchAt=\(lastDispatchAt) serverMode=\(mode) delay=\(delayMinutes) ff=\(fantasyScore) contentStateBytes=\(contentStateBytes) archiveEstimateBytes=\(archiveEstimateBytes) matches=[\(matches)]"
    }
}
#else
final class LiveActivitySyncService {
    static let shared = LiveActivitySyncService()
    private init() {}
    func start() {}
    func reconcileOnForeground() {}
    func refreshStaleActivityInBackground() async {}
}
#endif
