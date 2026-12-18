import Foundation
import Combine
import Security
import AuthenticationServices

struct FantasySyncedPreferences: Codable, Equatable {
    struct League: Codable, Equatable { let id: Int; let name: String }
    var manager: Int?
    var rivals: [Int]
    var leagues: [League]
    var leagueOrder: [Int]? = nil

    private enum CodingKeys: String, CodingKey { case manager, rivals, leagues, leagueOrder }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        if let manager { try values.encode(manager, forKey: .manager) }
        else { try values.encodeNil(forKey: .manager) }
        try values.encode(rivals, forKey: .rivals)
        try values.encode(leagues, forKey: .leagues)
        try values.encodeIfPresent(leagueOrder, forKey: .leagueOrder)
    }

    static func local(defaults: UserDefaults = .standard) -> Self {
        let rivals = (try? JSONDecoder().decode([FantasyRivalManager].self, from: Data((defaults.string(forKey: "fantasy.rivalManagersJSON") ?? "[]").utf8))) ?? []
        let leagues = (try? JSONDecoder().decode([FantasyTrackedLeague].self, from: Data((defaults.string(forKey: "fantasy.trackedLeaguesJSON") ?? "[]").utf8))) ?? []
        let manager = Int(defaults.string(forKey: "fantasy.managerEntryID") ?? "")
        let orders = (try? JSONDecoder().decode([String: [Int]].self, from: Data((defaults.string(forKey: "fantasy.leagueOrderByManagerJSON") ?? "{}").utf8))) ?? [:]
        return Self(manager: Int(defaults.string(forKey: "fantasy.managerEntryID") ?? ""), rivals: rivals.map(\.entryID), leagues: leagues.map { League(id: $0.leagueID, name: "League \($0.leagueID)") }, leagueOrder: manager.flatMap { orders[String($0)] })
    }

    func apply(defaults: UserDefaults = .standard) {
        let old = (try? JSONDecoder().decode([FantasyRivalManager].self, from: Data((defaults.string(forKey: "fantasy.rivalManagersJSON") ?? "[]").utf8))) ?? []
        let managers = rivals.map { id in
            old.first { $0.entryID == id } ?? FantasyRivalManager(entryID: id, teamName: "Team \(id)", managerFirstName: "", managerLastName: "", overallPoints: nil, clubBadgeSrc: nil)
        }
        if let data = try? JSONEncoder().encode(managers) { defaults.set(String(decoding: data, as: UTF8.self), forKey: "fantasy.rivalManagersJSON") }
        if let data = try? JSONEncoder().encode(leagues.map { FantasyTrackedLeague(leagueID: $0.id) }) { defaults.set(String(decoding: data, as: UTF8.self), forKey: "fantasy.trackedLeaguesJSON") }
        if let manager, let leagueOrder {
            var orders = (try? JSONDecoder().decode([String: [Int]].self, from: Data((defaults.string(forKey: "fantasy.leagueOrderByManagerJSON") ?? "{}").utf8))) ?? [:]
            orders[String(manager)] = leagueOrder
            if let data = try? JSONEncoder().encode(orders) { defaults.set(String(decoding: data, as: UTF8.self), forKey: "fantasy.leagueOrderByManagerJSON") }
        }
        let id = manager.map(String.init) ?? ""
        if defaults.string(forKey: "fantasy.managerEntryID") != id { defaults.set(id, forKey: "fantasy.managerEntryID") }
    }

    // Names are display hints; the app resolves authoritative league names itself.
    func hasSameSelection(as other: Self) -> Bool {
        manager == other.manager && rivals == other.rivals && leagues.map(\.id) == other.leagues.map(\.id) && leagueOrder == other.leagueOrder
    }
}

struct FantasySyncSnapshot: Codable {
    var preferences: FantasySyncedPreferences
    let revision: Int
}

struct FantasyBrowserPairing: Decodable {
    let code: String
    let expiresAt: Double
    let mode: String
    let once: Bool
    var expiry: Date { Date(timeIntervalSince1970: expiresAt / 1000) }
}

@MainActor
final class FantasyPairingInbox: ObservableObject {
    static let shared = FantasyPairingInbox()
    @Published var pendingURL: URL?

    func receive(_ url: URL, source: String) {
        let destination = FantasyPairingURL.isPairingDestination(url)
        // Never persist the URL or its pairing secret in diagnostics.
        CrashBreadcrumbs.record("incoming link source=\(source) pairing=\(destination) fragmentLength=\(url.fragment?.count ?? 0) accepted=\(FantasyPairingURL.secret(from: url) != nil)")
        guard destination else { return }
        pendingURL = url
    }
}

enum FantasyPairingURL {
    static func isPairingDestination(_ url: URL) -> Bool {
        let universal = url.scheme == "https" && url.host == "top-scores.skynolimit.dev" && url.path == "/fpl/connect"
        let custom = url.scheme == "topscores" && url.host == "fpl-connect" && url.path.isEmpty
        return universal || custom
    }

    static func secret(from url: URL) -> String? {
        guard url.user == nil, url.password == nil, url.port == nil, url.query == nil else { return nil }
        guard isPairingDestination(url), let fragment = url.fragment,
              fragment.hasPrefix("pair="), fragment.count == 48 else { return nil }
        let value = String(fragment.dropFirst(5))
        guard value.range(of: "^[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil else { return nil }
        return value
    }
}

@MainActor
final class FantasyPreferenceSync: ObservableObject {
    static let shared = FantasyPreferenceSync()
    @Published private(set) var connected = false
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var conflict: FantasySyncSnapshot?
    @Published private(set) var devices: [Device] = []
    struct Device: Decodable, Identifiable { let id: String; let label: String; let scout: Bool? }
    private struct Session: Decodable { let token: String; let preferences: FantasySyncedPreferences; let revision: Int }
    private struct State: Decodable { let preferences: FantasySyncedPreferences; let revision: Int; let deviceID: String; let devices: [Device]; let accountSharesSquad: Bool? }
    private struct OK: Decodable { let ok: Bool }
    private struct ServerError: Decodable { let error: String; let snapshot: FantasySyncSnapshot? }
    private struct RequestError: LocalizedError {
        let message: String
        let status: Int
        let snapshot: FantasySyncSnapshot?
        var errorDescription: String? { message }
    }
    private let baseKey = "fantasy.preferenceSync.base.v1"
    private let keychainService = "dev.skynolimit.top-scores.fpl-sync"
    private var credential: String?
    private var base: FantasySyncSnapshot?

    private init() {
        var item: CFTypeRef?
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: "device", kSecReturnData as String: true]
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data { credential = String(data: data, encoding: .utf8) }
        if let data = UserDefaults.standard.data(forKey: baseKey) { base = try? JSONDecoder().decode(FantasySyncSnapshot.self, from: data) }
        connected = credential != nil
    }

    private func storeCredential(_ token: String?) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: "device"]
        if let token {
            let attributes: [String: Any] = [kSecValueData as String: Data(token.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            var result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if result == errSecItemNotFound { result = SecItemAdd(query.merging(attributes) { _, value in value } as CFDictionary, nil) }
            guard result == errSecSuccess else { throw RequestError(message: "Unable to save the connection securely. Please try again.", status: 0, snapshot: nil) }
        } else { SecItemDelete(query as CFDictionary) }
        if token == nil {
            accountProvider = nil
            accountSharesSquad = false
            competitionChoiceNeeded = false
            UserDefaults.standard.removeObject(forKey: "account.provider")
            UserDefaults.standard.removeObject(forKey: competitionBaseKey)
        }
        credential = token; connected = token != nil
    }

    private func remember(_ snapshot: FantasySyncSnapshot?) {
        base = snapshot
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) { UserDefaults.standard.set(data, forKey: baseKey) }
        else { UserDefaults.standard.removeObject(forKey: baseKey) }
    }

    private func object<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) }

    private func request<T: Decodable>(_ path: String, body: [String: Any]? = nil, method: String = "POST") async throws -> T {
        var request = URLRequest(url: URL(string: "https://top-scores.skynolimit.dev/api/fpl-sync/\(path)")!)
        request.httpMethod = body == nil ? "GET" : method
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("ios", forHTTPHeaderField: "X-FPL-Client")
        if let credential { request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let error = try? JSONDecoder().decode(ServerError.self, from: data)
            throw RequestError(message: error?.error ?? "Sync is temporarily unavailable. Your settings are safe on this device.", status: (response as? HTTPURLResponse)?.statusCode ?? 0, snapshot: error?.snapshot)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    struct AccountStatus: Decodable { let provider: String?; let providers: [String] }
    struct Login: Decodable { let url: URL?; let verifier: String; let state: String?; let nonce: String? }
    @Published private(set) var accountSharesSquad = false
    @Published private(set) var accountProvider = UserDefaults.standard.string(forKey: "account.provider")
    private let competitionBaseKey = "account.competitions.base"
    @Published private(set) var competitionChoiceNeeded = false
    private var syncingCompetitions = false

    func accountStatus() async throws -> AccountStatus {
        let state: AccountStatus = try await request("account")
        accountProvider = state.provider
        UserDefaults.standard.set(state.provider, forKey: "account.provider")
        return state
    }

    func startLogin(_ provider: String, deleting: Bool = false) async throws -> Login {
        try await request("account/start", body: ["provider": provider, "deleting": deleting])
    }

    func finishLogin(_ provider: String, login: Login, callback: URL) async throws {
        guard callback.scheme == "topscores", callback.host == "account",
              let fragment = callback.fragment, fragment.hasPrefix("state=") else { throw URLError(.userCancelledAuthentication) }
        try await completeLogin(provider, fields: ["state": String(fragment.dropFirst(6)), "verifier": login.verifier])
    }

    func deleteAccount(login: Login, callback: URL) async throws {
        guard callback.scheme == "topscores", callback.host == "account", let fragment = callback.fragment,
              fragment.hasPrefix("state=") else { throw URLError(.userCancelledAuthentication) }
        let _: OK = try await request("account/delete", body: ["state":String(fragment.dropFirst(6)), "verifier":login.verifier])
        try storeCredential(nil); remember(nil); devices = []; conflict = nil
    }

    func finishAppleLogin(_ login: Login, token: Data) async throws {
        guard let state = login.state else { throw URLError(.userAuthenticationRequired) }
        try await completeLogin("apple", fields: ["state": state, "verifier": login.verifier, "identityToken": String(decoding: token, as: UTF8.self)])
    }

    private func completeLogin(_ provider: String, fields: [String: Any]) async throws {
        guard !busy else { throw RequestError(message: "Sync is in progress. Please try again.", status: 0, snapshot: nil) }
        busy = true; defer { busy = false }
        let captured = FantasySyncedPreferences.local()
        var body = fields
        body["preferences"] = try object(captured)
        let session: Session = try await request("account/finish", body: body)
        try storeCredential(session.token)
        let remote = FantasySyncSnapshot(preferences: session.preferences, revision: session.revision)
        if (captured.manager != nil || !captured.rivals.isEmpty || !captured.leagues.isEmpty) && !captured.hasSameSelection(as: remote.preferences) {
            remember(nil)
            conflict = remote
        } else { remember(remote); conflict = nil; remote.preferences.apply() }
        accountProvider = provider
        UserDefaults.standard.set(provider, forKey: "account.provider")
        UserDefaults.standard.removeObject(forKey: competitionBaseKey)
        status = "Signed in with " + provider.capitalized
    }

    private static let competitionLists: [String: ReferenceWritableKeyPath<PreferencesStore, [String]>] = [
        "selectedLeagues": \.selectedLeagues,
        "selectedFixtureViewOptionIDs": \.selectedFixtureViewOptionIDs,
        "favouriteFixtureViewOptionIDs": \.favouriteFixtureViewOptionIDs,
        "selectedNotificationLeagues": \.selectedNotificationLeagues,
        "selectedNotificationViewOptionIDs": \.selectedNotificationViewOptionIDs
    ]
    private static let competitionFlags: [String: ReferenceWritableKeyPath<PreferencesStore, Bool>] = [
        "hasSavedFavouriteFixtureView": \.hasSavedFavouriteFixtureView,
        "showAllMatches": \.showAllMatches,
        "fixtureAllMajorMatchesEnabled": \.fixtureAllMajorMatchesEnabled,
        "competitionFilterEnabled": \.competitionFilterEnabled,
        "notificationMatchesFixturesEnabled": \.notificationMatchesFixturesEnabled,
        "notificationAllMajorMatchesEnabled": \.notificationAllMajorMatchesEnabled,
        "highlightEnglishEuropeanClubs": \.highlightEnglishEuropeanClubs,
        "englishPremierLeagueTeamsOnly": \.englishPremierLeagueTeamsOnly,
        "majorUEFAClubGamesEnabled": \.majorUEFAClubGamesEnabled,
        "homeNationsFilterEnabled": \.homeNationsFilterEnabled,
        "majorTournamentsFilterEnabled": \.majorTournamentsFilterEnabled,
        "notificationPremierLeagueTeamsOnly": \.notificationPremierLeagueTeamsOnly,
        "notificationMajorUEFAClubGamesEnabled": \.notificationMajorUEFAClubGamesEnabled,
        "notificationHomeNationsFilterEnabled": \.notificationHomeNationsFilterEnabled,
        "notificationMajorTournamentsFilterEnabled": \.notificationMajorTournamentsFilterEnabled,
        "premierLeagueMatchesFirst": \.premierLeagueMatchesFirst,
        "showFACupEarlyRounds": \.showFACupEarlyRounds
    ]
    func syncCompetitions(_ store: PreferencesStore, useLocal: Bool? = nil) async {
        guard accountProvider != nil, let credential, !syncingCompetitions, !competitionChoiceNeeded || useLocal != nil else { return }
        syncingCompetitions = true; defer { syncingCompetitions = false }
        func local() -> [String: Any] {
            var fields: [String: Any] = Self.competitionFlags.mapValues { store[keyPath: $0] }
            for (name, path) in Self.competitionLists { fields[name] = store[keyPath: path] }
            fields["matchGroupSortOrder"] = store.matchGroupSortOrder.rawValue
            return fields
        }
        let captured = local()
        do {
            let base = UserDefaults.standard.dictionary(forKey: competitionBaseKey)
            let changes = captured.filter { key,value in
                (base?[key] as? NSObject)?.isEqual(value) != true
            }

            guard credential == self.credential else { return }
            let remote: [String: CompetitionField] = try await request("account/competitions", body: ["changes": useLocal == true ? captured : (base == nil ? [:] : changes), "defaults": base == nil ? captured : [:], "checkConflict": base == nil && useLocal == nil])
            guard credential == self.credential else { return }
            if base == nil && useLocal == nil && remote.contains(where: { name, field in
                captured[name] != nil && (captured[name] as? NSObject)?.isEqual(field.value) != true
            }) {
                competitionChoiceNeeded = true
                return
            }
            competitionChoiceNeeded = false
            let current = local()
            store.performBatchUpdate {
                for (name, value) in remote where (captured[name] as? NSObject)?.isEqual(current[name]) == true {
                    switch value {
                    case .text(let text): if name == "matchGroupSortOrder", let sort = MatchGroupSortOrder(rawValue: text), store.matchGroupSortOrder != sort { store.matchGroupSortOrder = sort }
                    case .flag(let flag): if let path = Self.competitionFlags[name], store[keyPath:path] != flag { store[keyPath:path] = flag }
                    case .list(let list): if let path = Self.competitionLists[name], store[keyPath:path] != list { store[keyPath:path] = list }
                    }
                }
            }
            UserDefaults.standard.set(remote.mapValues { $0.value }, forKey: competitionBaseKey)
        } catch is CancellationError { } catch { status = error.localizedDescription }
    }
    private enum CompetitionField: Decodable {
        case list([String]), flag(Bool), text(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let value = try? c.decode(Bool.self) { self = .flag(value) }
            else if let text = try? c.decode(String.self) { self = .text(text) }
            else { self = .list(try c.decode([String].self)) }
        }
        var value: Any { switch self { case .text(let v): return v; case .list(let v): return v; case .flag(let v): return v } }
    }

    func synchronize() async {
        guard connected, !busy, conflict == nil else { return }
        busy = true; defer { busy = false }
        do { try await synchronizeCurrent() }
        catch is CancellationError { }
        catch { handle(error) }
    }

    private func synchronizeCurrent() async throws {
        let captured = FantasySyncedPreferences.local()
        guard let base else {
            let state: State = try await request("state")
            conflict = FantasySyncSnapshot(preferences: state.preferences, revision: state.revision)
            status = "Choose whether to keep this device’s settings or the synced settings."
            return
        }
        // Keep server display names when only the app's local name hints differ.
        var sending = captured
        sending.leagues = captured.leagues.map { league in base.preferences.leagues.first { $0.id == league.id } ?? league }
        let result: FantasySyncSnapshot = try await request("state", body: ["base": try object(base), "preferences": try object(sending)], method: "PUT")
        if FantasySyncedPreferences.local().hasSameSelection(as: captured) {
            if !result.preferences.hasSameSelection(as: captured) { result.preferences.apply() }
            remember(result)
        } else { remember(FantasySyncSnapshot(preferences: sending, revision: result.revision)) }
        status = "Settings synced"
    }

    func inspectBrowser(_ secret: String) async throws -> FantasyBrowserPairing {
        try await request("browser-pair/inspect", body: ["secret": secret])
    }

    func connectBrowser(_ secret: String) async throws {
        guard !busy else { throw RequestError(message: "Please wait for the current sync to finish.", status: 0, snapshot: nil) }
        busy = true; defer { busy = false }
        do {
            guard FantasySyncedPreferences.local().manager != nil else {
                throw RequestError(message: "Set up your FPL team in the app, then scan the website’s QR code again.", status: 400, snapshot: nil)
            }
            if !connected {
                let captured = FantasySyncedPreferences.local()
                let session: Session = try await request("session", body: ["preferences": try object(captured)])
                try storeCredential(session.token)
                remember(FantasySyncSnapshot(preferences: session.preferences, revision: session.revision))
            }
            try await synchronizeCurrent()
            guard conflict == nil else { throw RequestError(message: "Resolve the settings conflict before connecting another device.", status: 409, snapshot: conflict) }
            let _: OK = try await request("browser-pair/approve", body: ["secret": secret])
            status = "Browser approved. Your FPL setup will appear on the website automatically."
        } catch { handle(error); throw error }
    }

    func resolve(useLocal: Bool) async {
        guard let conflict, !busy else { return }
        if !useLocal { conflict.preferences.apply() }
        remember(conflict); self.conflict = nil
        await synchronize()
    }

    func shareAccountSquad(_ allow: Bool) async {
        do {
            let _: OK = try await request("account/squad-sharing", body: ["allow": allow])
            accountSharesSquad = allow
            status = allow ? "Sharing enabled. Refresh FPL to publish your latest squad." : "Account squad sharing stopped."
        } catch { handle(error) }
    }

    func setScoutSharing(browser: String, allow: Bool) async {
        do {
            let _: OK = try await request("scout/permission", body: ["browser": browser, "allow": allow])
            await loadDevices()
            status = allow ? "Pitch and Scout sharing enabled for 30 days. Pull down to refresh your team in FPL." : "Pitch and Scout sharing stopped."
        } catch { handle(error) }
    }

    func publishScout(manager: Int, gameweek: Int, team: ScoutTeam) async {
        guard connected, manager == FantasySyncedPreferences.local().manager else { return }
        do {
            let state: State = try await request("state")
            guard state.preferences.manager == manager, state.accountSharesSquad == true || state.devices.contains(where: { $0.scout == true }) else { return }
            let _: OK = try await request("scout", body: ["manager": manager, "gw": gameweek, "team": try object(team)])
        } catch is CancellationError { }
        catch { status = "Private squad sharing could not refresh. Open FPL to retry." }
    }

    func loadDevices() async {
        guard connected else { return }
        do { let state: State = try await request("state"); accountSharesSquad = state.accountSharesSquad == true; devices = state.devices.filter { $0.id != state.deviceID } }
        catch { handle(error) }
    }

    func disconnect(deviceID: String? = nil) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do {
            let _: OK = try await request("disconnect", body: deviceID.map { ["deviceID": $0] } ?? [:])
            if deviceID == nil { try storeCredential(nil); remember(nil); conflict = nil; devices = []; status = "Disconnected. Your settings remain on this device." }
            else { await loadDevices() }
        } catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if let error = error as? RequestError {
            if error.status == 401 { try? storeCredential(nil); remember(nil); conflict = nil }
            if let snapshot = error.snapshot { conflict = snapshot }
        }
        status = error.localizedDescription
    }
}
