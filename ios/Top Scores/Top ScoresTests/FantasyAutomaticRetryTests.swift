import Foundation
import Testing
import UIKit
@testable import Top_Scores

struct FantasyAutomaticRetryTests {
    @Test func serviceUnavailableIsRetriedWithoutShowingTechnicalDetails() {
        let error = APIClientError.badStatus(
            statusCode: 503,
            url: "https://example.test/fantasy/bootstrap/lookup",
            bodySnippet: #"{"error":"Fantasy bootstrap-static dataset not loaded yet."}"#
        )

        #expect(fantasyLoadFailureShouldAutomaticallyRetry(error))
        #expect(fantasyUserFriendlyLoadErrorMessage(for: error) == FantasyServiceStatus.waiting.detail(cached: false))
        #expect(!fantasyUserFriendlyLoadErrorMessage(for: error).contains("503"))
        #expect(!fantasyUserFriendlyLoadErrorMessage(for: error).contains("https://"))
    }

    @Test func distinguishesMaintenanceFromConnectivityFailures() {
        let direct = FantasyPublicAPIError.gameUpdating(operation: "team", message: "Updating")
        let proxy = APIClientError.badStatus(statusCode: 503, url: "", bodySnippet: #"{"code":"fantasy_game_updating"}"#)
        #expect(FantasyServiceStatus(error: direct).title == "The game is updating")
        #expect(FantasyServiceStatus(error: proxy).title == "The game is updating")
        #expect(FantasyServiceStatus(error: URLError(.timedOut)).title == "Waiting for FPL")
        #expect(FantasyServiceStatus.updating.detail(cached: true).contains("last saved team"))
        for body in ["The game is being updated", #"{"detail":"The game is updating"}"#] {
            #expect(FantasyPublicAPIClient.extractGameUpdatingMessage(from: Data(body.utf8)) != nil)
        }
        #expect(FantasyPublicAPIClient.extractGameUpdatingMessage(from: Data("Forbidden".utf8)) == nil)
        #expect(UIImage(named: "fpl-updating") != nil)
    }

    @Test func authenticationFailureIsNotAutomaticallyRetried() {
        #expect(!fantasyLoadFailureShouldAutomaticallyRetry(
            FantasyPublicAPIError.authenticationRequired
        ))
    }

    @Test func connectionFailureIsAutomaticallyRetried() {
        #expect(fantasyLoadFailureShouldAutomaticallyRetry(
            URLError(.networkConnectionLost)
        ))
    }

    @Test func retryDelayUsesExponentialBackoffAndCapsAtOneMinute() {
        #expect(fantasyAutomaticRetryDelay(forAttempt: 0, jitter: 0.5) == 3)
        #expect(fantasyAutomaticRetryDelay(forAttempt: 1, jitter: 0.5) == 6)
        #expect(fantasyAutomaticRetryDelay(forAttempt: 2, jitter: 0.5) == 12)
        #expect(fantasyAutomaticRetryDelay(forAttempt: 8, jitter: 0.5) == 60)
    }

    @Test func retryJitterRemainsWithinExpectedBounds() {
        let shortest = fantasyAutomaticRetryDelay(forAttempt: 0, jitter: -1)
        let longest = fantasyAutomaticRetryDelay(forAttempt: 0, jitter: 2)

        #expect(abs(shortest - 2.55) < 0.000_001)
        #expect(abs(longest - 3.45) < 0.000_001)
    }
}

@MainActor
struct FantasyMaintenanceResponseTests {
    @Test func maintenance403IsNotASignInFailure() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MaintenanceResponse.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = FantasyAuthenticatedAPIClient(session: session, cookieProvider: { [] }, accessTokenProvider: { "test" })
        do {
            _ = try await client.fetchCurrentTeam(entryID: 1)
            Issue.record("Expected a maintenance response")
        } catch let error as FantasyPublicAPIError {
            #expect(FantasyServiceStatus(error: error).title == "The game is updating")
        }
    }
}

private nonisolated final class MaintenanceResponse: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"detail":"The game is being updated"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
