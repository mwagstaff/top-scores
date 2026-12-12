import ActivityKit
import Foundation
import Testing
@testable import Top_Scores

struct LiveActivityLifecycleTests {
    @Test func missedRegistrationIsCheckedEarlyThenAtBoundedIntervals() {
        #expect([0, 1, 2, 100].map { LiveActivitySyncService.registrationCheckDelay($0) } == [5, 15, 30, 30])
    }

    @Test func foregroundRefreshRetriesOnceAfterMissingResponse() async {
        var attempts: [Bool] = []
        let result = await LiveActivitySyncService.refreshWithRetry(background: false, delay: .zero) { retry in
            attempts.append(retry)
            return retry ? Data([1]) : nil
        }
        #expect(attempts == [false, true])
        #expect(result == Data([1]))
    }

    @Test func successfulOrBackgroundRefreshDoesNotRepeat() async {
        for background in [true, false] {
            var calls = 0
            _ = await LiveActivitySyncService.refreshWithRetry(background: background, delay: .zero) { _ in
                calls += 1
                return background ? nil : Data()
            }
            #expect(calls == 1)
        }
    }

    @Test func cancelledRefreshDoesNotRetry() async {
        let result = await Task {
            await LiveActivitySyncService.refreshWithRetry(background: false, delay: .zero) { retry in
                withUnsafeCurrentTask { $0?.cancel() }
                return retry ? Data() : nil
            }
        }.value
        #expect(result == nil)
    }


    @Test func recoveryOnlyReplacesTheSameSurvivingActivity() {
        #expect(LiveActivitySyncService.shouldReplaceActivity(requested: true, reportedIDs: ["old"], currentIDs: ["old"]))
        #expect(!LiveActivitySyncService.shouldReplaceActivity(requested: true, reportedIDs: ["old"], currentIDs: ["new"]))
        #expect(!LiveActivitySyncService.shouldReplaceActivity(requested: false, reportedIDs: ["old"], currentIDs: ["old"]))
        #expect(!LiveActivitySyncService.shouldReplaceActivity(requested: true, reportedIDs: [], currentIDs: []))
    }

    @Test func acceptedActivityTokenResponseConfirmsUpdateTarget() {
        let data = Data(#"{"success":true,"data":{"liveActivity":{}}}"#.utf8)
        #expect(LiveActivitySyncService.activityTokenRegistrationWasAccepted(data))
    }

    @Test func ignoredActivityTokenResponseDoesNotConfirmUpdateTarget() {
        let data = Data(#"{"success":true,"ignored":true,"reason":"recently_ended_activity"}"#.utf8)
        #expect(!LiveActivitySyncService.activityTokenRegistrationWasAccepted(data))
    }

    @Test func invalidActivityTokenResponseDoesNotConfirmUpdateTarget() {
        #expect(!LiveActivitySyncService.activityTokenRegistrationWasAccepted(Data("not-json".utf8)))
    }

    @Test func legacyActivityAttributesRemainDecodable() throws {
        let data = Data(#"{"appScope":"top-scores"}"#.utf8)
        let attributes = try JSONDecoder().decode(TopScoresLiveActivityAttributes.self, from: data)
        #expect(attributes.startedAtEpochSeconds == nil)
    }

    @Test func renewalCreationTimeSurvivesDecoding() throws {
        let data = Data(#"{"appScope":"top-scores","startedAtEpochSeconds":1788618600}"#.utf8)
        let attributes = try JSONDecoder().decode(TopScoresLiveActivityAttributes.self, from: data)
        #expect(attributes.startedAtEpochSeconds == 1788618600)
    }

    @Test func expiredLockScreenActivityDoesNotBlockReplacement() {
        // ActivityKit retains an ended activity on the Lock Screen after its
        // eight-hour lifetime. It must not count as an update/retry target.
        let states: [ActivityState] = [.ended, .dismissed]
        #expect(states.filter { LiveActivitySyncService.canUpdateActivity(in: $0) }.isEmpty)
    }

    @Test func staleActivityRemainsEligibleForRecovery() {
        // A missed push makes content stale without ending the activity.
        let states: [ActivityState] = [.ended, .stale, .active, .dismissed]
        let updatable = states.filter { LiveActivitySyncService.canUpdateActivity(in: $0) }
        #expect(updatable == [.stale, .active])
    }
    @Test func offlineCleanupKeepsOneRegisteredFallback() {
        #expect(LiveActivitySyncService.duplicateSurvivorID(
            newestFirst: ["new", "old", "older"], registeredIDs: ["old", "older"],
            newestRegistrationAccepted: false
        ) == "old")
    }

    @Test func offlineCleanupWithoutRegisteredTokensKeepsOnlyNewest() {
        #expect(LiveActivitySyncService.duplicateSurvivorID(
            newestFirst: ["new", "old"], registeredIDs: [],
            newestRegistrationAccepted: false
        ) == "new")
    }

    @Test func acceptedReplacementWinsOverRegisteredFallback() {
        #expect(LiveActivitySyncService.duplicateSurvivorID(
            newestFirst: ["new", "old"], registeredIDs: ["old"],
            newestRegistrationAccepted: true
        ) == "new")
    }

}
