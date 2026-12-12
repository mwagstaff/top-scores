import Foundation

struct APIClient {
    let baseURL: URL
    let session: URLSession
    private static let openEndedFixtureEndDate = "9999-12-31"
    private static let resultsHistoryYears = 1
    private static let matchStatesBatchLimit = 500
    private static let maxLoggedBodyLength = 240
    private static let retryDelayNanos: UInt64 = 350_000_000
    private static let retryableStatusCodes: Set<Int> = [408, 429, 500, 502, 503, 504]
    private static let playerDetailsRequestTimeout: TimeInterval = 5
    private static let playerDetailsMaxAttempts = 2
    private nonisolated static func makeNoCacheSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return URLSession(configuration: config)
    }

    // Shared across all APIClient instances (constructed frequently for polling/lazy-load
    // requests) so we don't spin up a new URLSession - and its delegate queue/connection
    // cache - on every call.
    private nonisolated static let sharedNoCacheSession = makeNoCacheSession()

    nonisolated init(baseURL: URL, session: URLSession? = nil) {
        self.baseURL = baseURL
        self.session = session ?? Self.sharedNoCacheSession
    }

    func fetchMatches(preferences: PreferencesSnapshot) async throws -> MatchResponse {
        async let fixturesTask = fetchAllMatches(
            preferences: preferences,
            mode: .fixtures,
            includePreferenceFilters: true,
            hydrateStates: false
        )
        async let resultsTask = fetchAllMatches(
            preferences: preferences,
            mode: .results,
            includePreferenceFilters: true,
            hydrateStates: true
        )
        let fixtures = try await fixturesTask
        let results = try await resultsTask

        var merged = fixtures.matches
        var seen = Set(merged.map(\.id))
        for match in results.matches where !seen.contains(match.id) {
            seen.insert(match.id)
            merged.append(match)
        }

        let sorted = merged.sorted {
            let leftDate = $0.dateTime ?? MatchDateParser.parse(date: $0.date, time: "00:00") ?? .distantFuture
            let rightDate = $1.dateTime ?? MatchDateParser.parse(date: $1.date, time: "00:00") ?? .distantFuture
            if leftDate != rightDate {
                return leftDate < rightDate
            }
            let leagueCompare = $0.league.localizedCaseInsensitiveCompare($1.league)
            if leagueCompare != .orderedSame {
                return leagueCompare == .orderedAscending
            }
            let homeCompare = $0.homeTeam.localizedCaseInsensitiveCompare($1.homeTeam)
            if homeCompare != .orderedSame {
                return homeCompare == .orderedAscending
            }
            return $0.awayTeam.localizedCaseInsensitiveCompare($1.awayTeam) == .orderedAscending
        }

        let lastUpdated: Date?
        if let fixturesUpdated = fixtures.lastUpdated, let resultsUpdated = results.lastUpdated {
            lastUpdated = max(fixturesUpdated, resultsUpdated)
        } else {
            lastUpdated = fixtures.lastUpdated ?? results.lastUpdated
        }

        return MatchResponse(
            matches: sorted,
            lastUpdated: lastUpdated,
            isNotModified: false
        )
    }

    func fetchMatchesPage(
        preferences: PreferencesSnapshot,
        mode: MatchesViewMode,
        page: Int,
        pageSize: Int = 120,
        dateRangeQueryItems: [URLQueryItem]? = nil,
        includePreferenceFilters: Bool = true,
        hydrateStates: Bool = true,
        ifModifiedSince: Date? = nil
    ) async throws -> MatchPageResponse {
        let queryItems = Self.matchesPageQueryItems(
            preferences: preferences,
            mode: mode,
            page: page,
            pageSize: pageSize,
            dateRangeQueryItems: dateRangeQueryItems ?? Self.dateRangeQueryItems(mode: mode),
            includePreferenceFilters: includePreferenceFilters
        )

        var request = try buildRequest(path: "matches", queryItems: queryItems)
        if let ifModifiedSince {
            request.setValue(
                Self.httpDateFormatter.string(from: ifModifiedSince),
                forHTTPHeaderField: "If-Modified-Since"
            )
        }
        let (data, http) = try await performRequest(request, operation: "matches_page")
        try validateSuccess(http, data: data, operation: "matches_page")
        let lastUpdated = Self.lastUpdated(from: http) ?? ifModifiedSince
        if http.statusCode == 304 {
            return MatchPageResponse(
                matches: [],
                lastUpdated: lastUpdated,
                page: max(1, page),
                pageSize: max(1, pageSize),
                totalCount: 0,
                hasMore: false,
                isNotModified: true
            )
        }
        let decodedMatches = try await decodeMatches(from: data, operation: "matches_page")
        let matches = hydrateStates
            ? try await hydrateMatchStates(decodedMatches)
            : decodedMatches

        let totalCount = http
            .value(forHTTPHeaderField: "X-Total-Count")
            .flatMap(Int.init) ?? matches.count
        let resolvedPage = http
            .value(forHTTPHeaderField: "X-Page")
            .flatMap(Int.init) ?? max(1, page)
        let resolvedPageSize = http
            .value(forHTTPHeaderField: "X-Page-Size")
            .flatMap(Int.init) ?? max(1, pageSize)
        let hasMore = http
            .value(forHTTPHeaderField: "X-Has-More")
            .map { $0.lowercased() == "true" }
            ?? (matches.count >= resolvedPageSize)

        return MatchPageResponse(
            matches: matches,
            lastUpdated: lastUpdated,
            page: resolvedPage,
            pageSize: resolvedPageSize,
            totalCount: totalCount,
            hasMore: hasMore,
            isNotModified: false
        )
    }

    static func matchesPageQueryItems(
        preferences: PreferencesSnapshot,
        mode: MatchesViewMode,
        page: Int,
        pageSize: Int = 120,
        dateRangeQueryItems: [URLQueryItem],
        includePreferenceFilters: Bool = true
    ) -> [URLQueryItem] {
        var queryItems = dateRangeQueryItems
        queryItems.append(URLQueryItem(name: "mode", value: mode.rawValue))
        queryItems.append(URLQueryItem(name: "sort", value: mode.sortOrder))
        queryItems.append(URLQueryItem(name: "filter_mode", value: "intersection"))
        queryItems.append(URLQueryItem(name: "page", value: String(max(1, page))))
        queryItems.append(URLQueryItem(name: "page_size", value: String(max(1, pageSize))))
        queryItems.append(URLQueryItem(name: "time_zone", value: TimeZone.current.identifier))
        let usesFixtureViewOptions = includePreferenceFilters &&
            !preferences.effectiveFixtureViewOptionIDs.isEmpty
        if usesFixtureViewOptions {
            preferences.effectiveFixtureViewOptionIDs.forEach {
                queryItems.append(URLQueryItem(name: "view_option", value: $0))
            }
        } else if includePreferenceFilters && preferences.usesFixtureCompetitionSelection {
            preferences.selectedLeagues.forEach { queryItems.append(URLQueryItem(name: "league", value: $0)) }
        }
        if includePreferenceFilters && mode == .fixtures && preferences.channelFilterEnabled {
            ChannelSelection.apiQueryValues(from: preferences.selectedChannels).forEach {
                queryItems.append(URLQueryItem(name: "channel", value: $0))
            }
        }
        if includePreferenceFilters && !usesFixtureViewOptions &&
            mode != .fixtures && preferences.effectiveEnglishPremierLeagueTeamsOnly {
            queryItems.append(URLQueryItem(name: "epl_only", value: "true"))
        }
        if includePreferenceFilters && !usesFixtureViewOptions &&
            mode != .fixtures && preferences.effectiveMajorUEFAClubGamesEnabled {
            queryItems.append(URLQueryItem(name: "major_uefa", value: "true"))
        }
        if includePreferenceFilters && !usesFixtureViewOptions &&
            mode != .fixtures && preferences.effectiveHomeNationsFilterEnabled {
            queryItems.append(URLQueryItem(name: "home_nations", value: "true"))
        }
        if includePreferenceFilters && !usesFixtureViewOptions &&
            mode != .fixtures && preferences.effectiveMajorTournamentsFilterEnabled {
            queryItems.append(URLQueryItem(name: "major_tournaments", value: "true"))
        }
        return queryItems
    }

    func fetchMatchesInRange(
        preferences: PreferencesSnapshot,
        mode: MatchesViewMode,
        startDate: Date,
        endDate: Date,
        pageSize: Int = 500,
        includePreferenceFilters: Bool = true,
        hydrateStates: Bool = true,
        ifModifiedSince: Date? = nil
    ) async throws -> MatchResponse {
        try await fetchAllMatches(
            preferences: preferences,
            mode: mode,
            pageSize: pageSize,
            dateRangeQueryItems: Self.dateRangeQueryItems(startDate: startDate, endDate: endDate),
            includePreferenceFilters: includePreferenceFilters,
            hydrateStates: hydrateStates,
            ifModifiedSince: ifModifiedSince
        )
    }

    func fetchMatchesPageInRange(
        preferences: PreferencesSnapshot,
        mode: MatchesViewMode,
        startDate: Date,
        endDate: Date,
        page: Int,
        pageSize: Int = 500,
        includePreferenceFilters: Bool = true,
        hydrateStates: Bool = true,
        ifModifiedSince: Date? = nil
    ) async throws -> MatchPageResponse {
        try await fetchMatchesPage(
            preferences: preferences,
            mode: mode,
            page: page,
            pageSize: pageSize,
            dateRangeQueryItems: Self.dateRangeQueryItems(startDate: startDate, endDate: endDate),
            includePreferenceFilters: includePreferenceFilters,
            hydrateStates: hydrateStates,
            ifModifiedSince: ifModifiedSince
        )
    }

    func fetchMatches(on date: String, pageSize: Int = 500) async throws -> [Match] {
        let trimmedDate = date.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDate.isEmpty else { return [] }

        let queryItems: [URLQueryItem] = [
            URLQueryItem(name: "start", value: trimmedDate),
            URLQueryItem(name: "end", value: trimmedDate),
            URLQueryItem(name: "sort", value: "asc"),
            URLQueryItem(name: "filter_mode", value: "intersection"),
            URLQueryItem(name: "page_size", value: String(max(1, pageSize))),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
        ]

        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "matches_for_date")
        try validateSuccess(http, data: data, operation: "matches_for_date")
        return try await hydrateMatchStates(
            try await decodeMatches(from: data, operation: "matches_for_date")
        )
    }

    func fetchCompetitionSeasonMatches(
        leagueName: String,
        now: Date = Date()
    ) async throws -> [Match] {
        let trimmedLeagueName = leagueName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLeagueName.isEmpty else { return [] }

        let startDate = Calendar.current.date(byAdding: .month, value: -18, to: now) ?? now
        let queryItems: [URLQueryItem] = [
            URLQueryItem(name: "start", value: Self.dateFormatter.string(from: startDate)),
            URLQueryItem(name: "end", value: Self.openEndedFixtureEndDate),
            URLQueryItem(name: "league", value: trimmedLeagueName),
            URLQueryItem(name: "filter_mode", value: "intersection"),
            URLQueryItem(name: "sort", value: "asc"),
            URLQueryItem(name: "page_size", value: "2000"),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
        ]

        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let (data, http) = try await performRequest(
            request,
            operation: "competition_season_matches"
        )
        try validateSuccess(http, data: data, operation: "competition_season_matches")
        let matches = try await decodeMatches(from: data, operation: "competition_season_matches")
        return await hydrateInProgressMatchStatesBestEffort(matches)
    }

    func fetchTeamResults(
        teamName: String,
        limit: Int = 200,
        now: Date = Date()
    ) async throws -> MatchResponse {
        try await fetchTeamMatches(teamName: teamName, mode: .results, limit: limit, now: now)
    }

    func fetchTeamResults(
        teamNames: [String],
        since startDate: Date,
        limit: Int = 200,
        now: Date = Date()
    ) async throws -> MatchResponse {
        let queryItems = Self.teamResultsQueryItems(
            teamNames: teamNames,
            startDate: startDate,
            limit: limit,
            now: now
        )
        guard queryItems.contains(where: { $0.name == "team" }) else {
            return MatchResponse(matches: [], lastUpdated: nil, isNotModified: false)
        }

        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "team_results_bulk")
        try validateSuccess(http, data: data, operation: "team_results_bulk")

        return MatchResponse(
            matches: Array(try await decodeMatches(from: data, operation: "team_results_bulk").prefix(max(1, limit))),
            lastUpdated: Self.lastUpdated(from: http),
            isNotModified: false
        )
    }

    func fetchTeamFixtures(
        teamName: String,
        limit: Int = 200,
        now: Date = Date()
    ) async throws -> MatchResponse {
        try await fetchTeamMatches(teamName: teamName, mode: .fixtures, limit: limit, now: now)
    }

    private func fetchTeamMatches(
        teamName: String,
        mode: MatchesViewMode,
        limit: Int,
        now: Date
    ) async throws -> MatchResponse {
        guard let normalizedTeamName = Self.normalizedTeamNames([teamName]).first else {
            return MatchResponse(matches: [], lastUpdated: nil, isNotModified: false)
        }

        let queryItems = Self.teamMatchesQueryItems(
            teamName: normalizedTeamName,
            mode: mode,
            limit: limit,
            now: now
        )
        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let operation = mode == .fixtures ? "team_fixtures" : "team_results"
        let (data, http) = try await performRequest(request, operation: operation)
        try validateSuccess(http, data: data, operation: operation)

        return MatchResponse(
            matches: Array(try await decodeMatches(from: data, operation: operation).prefix(max(1, limit))),
            lastUpdated: Self.lastUpdated(from: http),
            isNotModified: false
        )
    }

    static func teamResultsQueryItems(
        teamName: String,
        limit: Int = 20,
        now: Date = Date()
    ) -> [URLQueryItem] {
        teamMatchesQueryItems(teamName: teamName, mode: .results, limit: limit, now: now)
    }

    static func teamResultsQueryItems(
        teamNames: [String],
        startDate: Date,
        limit: Int = 200,
        now: Date = Date()
    ) -> [URLQueryItem] {
        let normalizedNames = normalizedTeamNames(teamNames)
        guard !normalizedNames.isEmpty else { return [] }
        let pageSize = min(max(1, limit), 200)

        return [
            URLQueryItem(name: "start", value: dateFormatter.string(from: startDate)),
            URLQueryItem(name: "end", value: dateFormatter.string(from: now)),
            URLQueryItem(name: "team", value: normalizedNames.joined(separator: ",")),
            URLQueryItem(name: "mode", value: MatchesViewMode.results.rawValue),
            URLQueryItem(name: "sort", value: MatchesViewMode.results.sortOrder),
            URLQueryItem(name: "filter_mode", value: "intersection"),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
        ]
    }

    static func teamFixturesQueryItems(
        teamName: String,
        limit: Int = 200,
        now: Date = Date()
    ) -> [URLQueryItem] {
        teamMatchesQueryItems(teamName: teamName, mode: .fixtures, limit: limit, now: now)
    }

    private static func teamMatchesQueryItems(
        teamName: String,
        mode: MatchesViewMode,
        limit: Int,
        now: Date
    ) -> [URLQueryItem] {
        let trimmedTeamName = teamName.trimmingCharacters(in: .whitespacesAndNewlines)
        let pageSize = min(max(1, limit), 200)
        let startDate = mode == .fixtures ? Calendar.current.startOfDay(for: now) : resultHistoryStartDate(from: now)
        let endDate = mode == .fixtures ? openEndedFixtureEndDate : dateFormatter.string(from: now)

        return [
            URLQueryItem(name: "start", value: dateFormatter.string(from: startDate)),
            URLQueryItem(name: "end", value: endDate),
            URLQueryItem(name: "team", value: trimmedTeamName),
            URLQueryItem(name: "mode", value: mode.rawValue),
            URLQueryItem(name: "sort", value: mode.sortOrder),
            URLQueryItem(name: "filter_mode", value: "intersection"),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
        ]
    }

    func fetchFixtureBrowseMatches(
        on date: String,
        preferences: PreferencesSnapshot,
        pageSize: Int = 2000,
        hydrateStates: Bool = true
    ) async throws -> MatchResponse {
        let trimmedDate = date.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDate.isEmpty else {
            return MatchResponse(matches: [], lastUpdated: nil, isNotModified: false)
        }

        return try await fetchFixtureBrowseMatches(
            from: trimmedDate,
            through: trimmedDate,
            preferences: preferences,
            pageSize: pageSize,
            hydrateStates: hydrateStates
        )
    }

    func fetchFixtureBrowseMatches(
        from startDate: String,
        through endDate: String,
        preferences: PreferencesSnapshot,
        pageSize: Int = 2000,
        hydrateStates: Bool = false
    ) async throws -> MatchResponse {
        let trimmedStartDate = startDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEndDate = endDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedStartDate.isEmpty, !trimmedEndDate.isEmpty else {
            return MatchResponse(matches: [], lastUpdated: nil, isNotModified: false)
        }

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "start", value: min(trimmedStartDate, trimmedEndDate)),
            URLQueryItem(name: "end", value: max(trimmedStartDate, trimmedEndDate)),
            URLQueryItem(name: "sort", value: "asc"),
            URLQueryItem(name: "filter_mode", value: "intersection"),
            URLQueryItem(name: "page_size", value: String(max(1, pageSize))),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
        ]
        // Fixture-browser responses intentionally contain every competition.
        // The device cache applies the current view options locally so changing
        // the competition carousel never depends on another network request.
        if preferences.channelFilterEnabled {
            ChannelSelection.apiQueryValues(from: preferences.selectedChannels).forEach {
                queryItems.append(URLQueryItem(name: "channel", value: $0))
            }
        }

        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "fixture_browse_matches")
        try validateSuccess(http, data: data, operation: "fixture_browse_matches")
        let decoded = try await decodeMatches(from: data, operation: "fixture_browse_matches")
        return MatchResponse(
            matches: hydrateStates ? try await hydrateMatchStates(decoded) : decoded,
            lastUpdated: Self.lastUpdated(from: http),
            isNotModified: false
        )
    }

    func fetchFixtureCalendar(preferences: PreferencesSnapshot) async throws -> FixtureCalendarResponse {
        let today = Calendar.current.startOfDay(for: Date())
        let start = Calendar.current.date(byAdding: .year, value: -1, to: today) ?? today
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "start", value: Self.dateFormatter.string(from: start)),
            URLQueryItem(name: "end", value: Self.openEndedFixtureEndDate),
            URLQueryItem(name: "time_zone", value: TimeZone.current.identifier),
            URLQueryItem(name: "include_postponed", value: "true"),
        ]
        if preferences.channelFilterEnabled {
            ChannelSelection.apiQueryValues(from: preferences.selectedChannels).forEach {
                queryItems.append(URLQueryItem(name: "channel", value: $0))
            }
        }
        // Keep the calendar selection-independent for the same reason as the
        // match payload. Postponed visibility is also filtered on device.

        let request = try buildRequest(path: "matches/calendar", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "fixture_calendar")
        try validateSuccess(http, data: data, operation: "fixture_calendar")
        return try JSONDecoder().decode(FixtureCalendarResponse.self, from: data)
    }

    func fetchCompetitions() async throws -> [String] {
        do {
            let catalog = try await fetchCompetitionCatalog()
            return catalog.competitions.map(\.name)
        } catch {
            let request = try buildRequest(path: "competitions", queryItems: [])
            let (data, http) = try await performRequest(request, operation: "competitions")
            try validateSuccess(http, data: data, operation: "competitions")
            return try JSONDecoder().decode([String].self, from: data)
        }
    }

    func fetchCompetitionCatalog() async throws -> CompetitionCatalogResponse {
        var request = try buildRequest(path: "competitions/catalog", queryItems: [])
        request.timeoutInterval = 5
        let (data, http) = try await performRequest(request, operation: "competition_catalog")
        try validateSuccess(http, data: data, operation: "competition_catalog")
        return try JSONDecoder().decode(CompetitionCatalogResponse.self, from: data)
    }

    func fetchTopTeamsPreset() async throws -> TopTeamsPresetDefinition {
        var request = try buildRequest(path: "match-view-presets/top-teams", queryItems: [])
        request.timeoutInterval = 5
        let (data, http) = try await performRequest(request, operation: "top_teams_preset")
        try validateSuccess(http, data: data, operation: "top_teams_preset")
        return try JSONDecoder().decode(TopTeamsPresetDefinition.self, from: data)
    }

    func fetchTeamCatalog(
        query: String? = nil,
        competitionID: String? = nil,
        ids: [String] = [],
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> TeamCatalogResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(min(max(1, limit), 200))),
            URLQueryItem(name: "offset", value: String(max(0, offset))),
        ]
        if let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
            queryItems.append(URLQueryItem(name: "q", value: query))
        }
        if let competitionID = competitionID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !competitionID.isEmpty {
            queryItems.append(URLQueryItem(name: "competition_id", value: competitionID))
        }
        ids.forEach { id in
            queryItems.append(URLQueryItem(name: "id", value: id))
        }

        let request = try buildRequest(path: "teams/catalog", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "team_catalog")
        try validateSuccess(http, data: data, operation: "team_catalog")
        return try JSONDecoder().decode(TeamCatalogResponse.self, from: data)
    }

    func fetchCacheState() async throws -> CacheGenerationSnapshot {
        let request = try buildRequest(path: "cache-state", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "cache_state")
        try validateSuccess(http, data: data, operation: "cache_state")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(CacheStateResponse.self, from: data)
        return payload.generations
    }

    func fetchBbcLiveMatches() async throws -> [BbcMatch] {
        let request = try buildRequest(path: "bbc/live", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "bbc_live")
        try validateSuccess(http, data: data, operation: "bbc_live")
        return try JSONDecoder().decode([BbcMatch].self, from: data)
    }

    func fetchLeagueTables() async throws -> LeagueTablesResponse {
        let request = try buildRequest(path: "tables", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "league_tables")
        try validateSuccess(http, data: data, operation: "league_tables")
        let decodeStartedAt = ProcessInfo.processInfo.systemUptime
        let payload = try JSONDecoder().decode(LeagueTablesEnvelope.self, from: data)
        let decodeMilliseconds = Int(
            ((ProcessInfo.processInfo.systemUptime - decodeStartedAt) * 1_000).rounded()
        )
        if decodeMilliseconds >= 8 {
            performanceDiagnosticLogAsync(
                "[CatalogPerformance] phase=league_tables_decode duration_ms=\(decodeMilliseconds) " +
                "bytes=\(data.count) interaction_active=\(InteractiveMotionGate.shared.isActive ? 1 : 0) " +
                "main_thread=\(Thread.isMainThread ? 1 : 0)"
            )
        }

        let formatter = ISO8601DateFormatter()
        let headerUpdatedAt = http
            .value(forHTTPHeaderField: "X-Last-Updated")
            .flatMap { formatter.date(from: $0) }
        let bodyUpdatedAt = payload.updatedAt.flatMap { formatter.date(from: $0) }

        return LeagueTablesResponse(
            leagues: payload.leagues,
            lastUpdated: headerUpdatedAt ?? bodyUpdatedAt
        )
    }

    func fetchFantasySeasonActive() async throws -> FantasySeasonStatus {
        var request = try buildRequest(path: "fantasy/season-active", queryItems: [])
        request.timeoutInterval = 4
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_season_active",
            maxAttempts: 1
        )
        try validateSuccess(http, data: data, operation: "fantasy_season_active")
        return try JSONDecoder().decode(FantasySeasonStatus.self, from: data)
    }

    func fetchFantasyBootstrapLookup() async throws -> FantasyBootstrapLookup {
        let request = try buildRequest(path: "fantasy/bootstrap/lookup", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "fantasy_bootstrap_lookup")
        try validateSuccess(http, data: data, operation: "fantasy_bootstrap_lookup")
        return try JSONDecoder().decode(FantasyBootstrapLookup.self, from: data)
    }

    func fetchFantasyTeamShortNameMappings() async throws -> FantasyTeamShortNameMappingsResponse {
        let request = try buildRequest(path: "fantasy/team-short-name-mappings", queryItems: [])
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_team_short_name_mappings"
        )
        try validateSuccess(http, data: data, operation: "fantasy_team_short_name_mappings")
        return try JSONDecoder().decode(FantasyTeamShortNameMappingsResponse.self, from: data)
    }

    func fetchFantasyLoadingMessages() async throws -> FantasyLoadingMessagesResponse {
        let request = try buildRequest(path: "fantasy/loading-messages", queryItems: [])
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_loading_messages"
        )
        try validateSuccess(http, data: data, operation: "fantasy_loading_messages")
        return try JSONDecoder().decode(FantasyLoadingMessagesResponse.self, from: data)
    }

    func fetchFantasyAssistantManagerPhrases() async throws -> FantasyAssistantManagerPhrasesResponse {
        let request = try buildRequest(path: "fantasy/assistant-manager/phrases", queryItems: [])
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_assistant_manager_phrases"
        )
        try validateSuccess(http, data: data, operation: "fantasy_assistant_manager_phrases")
        return try JSONDecoder().decode(FantasyAssistantManagerPhrasesResponse.self, from: data)
    }

    func fetchTeamColors() async throws -> TeamColorsCatalogResponse {
        let request = try buildRequest(path: "team-colors", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "team_colors")
        try validateSuccess(http, data: data, operation: "team_colors")
        return try JSONDecoder().decode(TeamColorsCatalogResponse.self, from: data)
    }

    #if DEBUG
    func deleteStadiumArtwork(asset: StadiumArtworkAsset, adminToken: String) async throws -> StadiumArtworkCatalog {
        var request = try buildRequest(path: "stadium-artwork/admin/assets/\(asset.id)", queryItems: [])
        guard request.url?.scheme == "https" else {
            throw NSError(domain: "StadiumArtworkAdmin", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Use an HTTPS API address for artwork administration."])
        }
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(adminToken)", forHTTPHeaderField: "Authorization")
        request.setValue("\"\(asset.sha256)\"", forHTTPHeaderField: "If-Match")
        let (data, http) = try await performRequest(request, operation: "stadium_artwork_delete", maxAttempts: 1)
        if !(200..<300).contains(http.statusCode) {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw NSError(domain: "StadiumArtworkAdmin", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: message ?? "Image deletion failed. Refresh and try again."])
        }
        return try JSONDecoder().decode(StadiumArtworkCatalog.self, from: data)
    }
    #endif

    func fetchStadiumArtworkCatalog(ifNoneMatch: String?) async throws -> StadiumArtworkFetchResult {
        var request = try buildRequest(path: "stadium-artwork/catalog", queryItems: [])
        request.timeoutInterval = 5
        if let ifNoneMatch, !ifNoneMatch.isEmpty {
            request.setValue(ifNoneMatch, forHTTPHeaderField: "If-None-Match")
        }
        let (data, http) = try await performRequest(
            request,
            operation: "stadium_artwork_catalog",
            maxAttempts: 1
        )
        try validateSuccess(http, data: data, operation: "stadium_artwork_catalog")
        let responseETag = http.value(forHTTPHeaderField: "ETag")
        if http.statusCode == 304 {
            return StadiumArtworkFetchResult(
                catalog: nil,
                etag: responseETag ?? ifNoneMatch,
                isNotModified: true
            )
        }
        return StadiumArtworkFetchResult(
            catalog: try JSONDecoder().decode(StadiumArtworkCatalog.self, from: data),
            etag: responseETag,
            isNotModified: false
        )
    }

    func fetchTeamShortNames() async throws -> TeamShortNamesResponse {
        let request = try buildRequest(path: "team-short-names", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "team_short_names")
        try validateSuccess(http, data: data, operation: "team_short_names")
        return try JSONDecoder().decode(TeamShortNamesResponse.self, from: data)
    }

    func fetchFantasyTransferRecommendations(
        elementID: Int,
        valueWindowMillions: Double = 1.5,
        budgetDiscountFraction: Double = 0.30,
        limit: Int = 10
    ) async throws -> FantasyTransferRecommendationsResponse {
        let queryItems: [URLQueryItem] = [
            URLQueryItem(name: "value_window_millions", value: String(valueWindowMillions)),
            URLQueryItem(name: "budget_discount_fraction", value: String(budgetDiscountFraction)),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        var request = try buildRequest(
            path: "fantasy/transfers/recommendations/\(elementID)",
            queryItems: queryItems
        )
        request.timeoutInterval = 10
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_transfer_recommendations",
            maxAttempts: 1
        )
        try validateSuccess(http, data: data, operation: "fantasy_transfer_recommendations")
        return try JSONDecoder().decode(FantasyTransferRecommendationsResponse.self, from: data)
    }

    func syncFantasyAssistantManager(entryID: Int) async throws -> FantasyAssistantManagerResponse {
        var request = try buildRequest(
            path: "fantasy/assistant-manager/\(entryID)/sync",
            queryItems: []
        )
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_assistant_manager_sync",
            maxAttempts: 1
        )
        try validateSuccess(http, data: data, operation: "fantasy_assistant_manager_sync")
        return try JSONDecoder().decode(FantasyAssistantManagerResponse.self, from: data)
    }

    func fetchFantasyAssistantManager(entryID: Int) async throws -> FantasyAssistantManagerResponse {
        let request = try buildRequest(
            path: "fantasy/assistant-manager/\(entryID)",
            queryItems: []
        )
        let (data, http) = try await performRequest(
            request,
            operation: "fantasy_assistant_manager"
        )
        try validateSuccess(http, data: data, operation: "fantasy_assistant_manager")
        return try JSONDecoder().decode(FantasyAssistantManagerResponse.self, from: data)
    }

    func fetchMatchDetails(matchId: String) async throws -> MatchDetailsPayload {
        guard let normalizedID = Self.normalizedMatchDetailsID(matchId) else {
            throw APIClientError.invalidMatchDetailsID(matchId)
        }
        let request = try buildRequest(
            path: "matches/\(normalizedID)",
            queryItems: [URLQueryItem(name: "time_zone", value: TimeZone.current.identifier)]
        )
        let (data, http) = try await performRequest(request, operation: "match_details")
        try validateSuccess(http, data: data, operation: "match_details")
        return try await Self.decodeResponse(MatchDetailsPayload.self, from: data, operation: "match_details")
    }

    func fetchMatchSocial(matchId: String) async throws -> [MatchSocialItem] {
        guard let normalizedID = Self.normalizedMatchDetailsID(matchId) else {
            throw APIClientError.invalidMatchDetailsID(matchId)
        }
        let request = try buildRequest(path: "matches/\(normalizedID)/social", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "match_social")
        try validateSuccess(http, data: data, operation: "match_social")
        return try await Self.decodeResponse([MatchSocialItem].self, from: data, operation: "match_social")
    }

    func fetchMatchPerformance(matchId: String) async throws -> MatchPerformanceResponse {
        let request = try buildRequest(path: "matches/\(matchId)/player-stats", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "match_performance")
        try validateSuccess(http, data: data, operation: "match_performance")
        return try JSONDecoder().decode(MatchPerformanceResponse.self, from: data)
    }

    func fetchMatchCommentary(matchId: String) async throws -> MatchCommentaryPayload {
        guard let normalizedID = Self.normalizedMatchDetailsID(matchId) else {
            throw APIClientError.invalidMatchDetailsID(matchId)
        }
        var request = try buildRequest(path: "matches/\(normalizedID)/commentary", queryItems: [])
        request.timeoutInterval = 15
        let (data, http) = try await performRequest(request, operation: "match_commentary", maxAttempts: 1)
        try validateSuccess(http, data: data, operation: "match_commentary")
        return try await Self.decodeResponse(MatchCommentaryPayload.self, from: data, operation: "match_commentary")
    }

    func fetchPlayerLiveMatch(playerID: String, fantasy: Bool) async throws -> PlayerLiveMatch {
        let query = [URLQueryItem(name: "previous", value: "1")] + (fantasy ? [URLQueryItem(name: "source", value: "fpl")] : [])
        let request = try buildRequest(path: "players/\(playerID)/live-match", queryItems: query)
        let (data, http) = try await performRequest(request, operation: "player_live_match", maxAttempts: 1)
        try validateSuccess(http, data: data, operation: "player_live_match")
        return try JSONDecoder().decode(PlayerLiveMatch.self, from: data)
    }

    func fetchPlayerMatchHistory(playerId: String) async throws -> PlayerMatchHistoryResponse {
        let request = try buildRequest(path: "players/\(playerId)/matches", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "player_history")
        try validateSuccess(http, data: data, operation: "player_history")
        return try JSONDecoder().decode(PlayerMatchHistoryResponse.self, from: data)
    }

    func fetchPlayerDetails(playerId: String) async throws -> PlayerDetails {
        let normalizedID = playerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty, normalizedID.allSatisfy(\.isNumber) else {
            throw APIClientError.invalidPlayerID(playerId)
        }
        var request = try buildRequest(path: "players/\(normalizedID)", queryItems: [])
        request.timeoutInterval = Self.playerDetailsRequestTimeout
        let (data, http) = try await performRequest(
            request,
            operation: "player_details",
            maxAttempts: Self.playerDetailsMaxAttempts
        )
        try validateSuccess(http, data: data, operation: "player_details")
        return try JSONDecoder().decode(PlayerDetails.self, from: data)
    }

    func fetchTeamSquad(teamId: String) async throws -> TeamSquadResponse {
        let normalizedID = teamId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty, normalizedID.allSatisfy(\.isNumber) else {
            throw APIClientError.invalidTeamID(teamId)
        }
        let request = try buildRequest(path: "teams/\(normalizedID)/squad", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "team_squad")
        try validateSuccess(http, data: data, operation: "team_squad")
        return try JSONDecoder().decode(TeamSquadResponse.self, from: data)
    }

    func fetchTeamManager(teamId: String) async throws -> TeamManager? {
        let normalizedID = teamId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty, normalizedID.allSatisfy(\.isNumber) else {
            throw APIClientError.invalidTeamID(teamId)
        }
        let request = try buildRequest(path: "teams/\(normalizedID)/manager", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "team_manager")
        if http.statusCode == 404 { return nil }
        try validateSuccess(http, data: data, operation: "team_manager")
        return try JSONDecoder().decode(TeamManager.self, from: data)
    }

    func fetchManagerCareer(managerId: String) async throws -> ManagerCareerResponse {
        let normalizedID = managerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty, normalizedID.allSatisfy(\.isNumber) else {
            throw APIClientError.invalidManagerID(managerId)
        }
        let request = try buildRequest(path: "managers/\(normalizedID)/career", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "manager_career")
        try validateSuccess(http, data: data, operation: "manager_career")
        return try JSONDecoder().decode(ManagerCareerResponse.self, from: data)
    }

    func fetchMatchStates(
        matchIDs: [String],
        summaryOnly: Bool = false
    ) async throws -> [String: MatchDetailsPayload] {
        let normalizedIDs = Array(
            Set(matchIDs.compactMap { Self.normalizedMatchDetailsID($0) })
        ).sorted()
        guard !normalizedIDs.isEmpty else { return [:] }

        var byID: [String: MatchDetailsPayload] = [:]

        var startIndex = 0
        while startIndex < normalizedIDs.count {
            let endIndex = min(startIndex + Self.matchStatesBatchLimit, normalizedIDs.count)
            let batch = Array(normalizedIDs[startIndex..<endIndex])

            var queryItems = [URLQueryItem(name: "time_zone", value: TimeZone.current.identifier)]
            if summaryOnly {
                queryItems.append(URLQueryItem(name: "summary_only", value: "true"))
            }
            var request = try buildRequest(path: "matches/states", queryItems: queryItems)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(MatchStatesRequestBody(ids: batch))

            let (data, http) = try await performRequest(request, operation: "match_states")
            try validateSuccess(http, data: data, operation: "match_states")
            let payloads = try await Self.decodeResponse([MatchDetailsPayload].self, from: data, operation: "match_states")
            payloads.forEach { payload in
                byID[payload.id] = payload
            }

            startIndex = endIndex
        }
        return byID
    }

    func fetchChannels() async throws -> [String] {
        var request = try buildRequest(path: "channels", queryItems: [])
        request.timeoutInterval = 5
        let (data, httpResponse) = try await performRequest(request, operation: "channels")

        if httpResponse.statusCode == 404 {
            Self.log("WARN", "fallback op=channels using matches page because /channels returned 404")
            return try await fetchChannelsFromMatchesFallback()
        }

        try validateSuccess(httpResponse, data: data, operation: "channels")
        let channels = try JSONDecoder().decode([String].self, from: data)
        return ChannelSelection.selectableChannels(from: channels)
    }

    func fetchTeamRanking(teamName: String, type: String? = "club") async throws -> TeamRankingEntry? {
        let trimmedTeamName = teamName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTeamName.isEmpty else { return nil }

        var queryItems: [URLQueryItem] = []
        if let type, !type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "type", value: type))
        }

        // Defensive normalization for path components that may contain separators.
        let sanitizedPathTeamName = trimmedTeamName.replacingOccurrences(of: "/", with: " ")
        let request = try buildRequest(path: "teams/\(sanitizedPathTeamName)", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "team_ranking_lookup")
        if http.statusCode == 404 {
            return nil
        }
        try validateSuccess(http, data: data, operation: "team_ranking_lookup")
        return try JSONDecoder().decode(TeamRankingEntry.self, from: data)
    }

    func fetchTeamRankings(type: String? = nil) async throws -> [TeamRankingEntry] {
        var queryItems: [URLQueryItem] = []
        if let type, !type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "type", value: type))
        }

        let request = try buildRequest(path: "teams", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "team_rankings")
        try validateSuccess(http, data: data, operation: "team_rankings")
        return try JSONDecoder().decode([TeamRankingEntry].self, from: data)
    }

    func fetchTeamRankingSettings() async throws -> TeamRankingSettingsResponse {
        let request = try buildRequest(path: "teams/config", queryItems: [])
        let (data, http) = try await performRequest(request, operation: "team_ranking_settings")
        try validateSuccess(http, data: data, operation: "team_ranking_settings")
        return try JSONDecoder().decode(TeamRankingSettingsResponse.self, from: data)
    }

    func reportMissingTeamLogos(_ teamNames: [String]) async throws {
        let normalizedTeamNames = Self.normalizedTeamNames(teamNames)
        guard !normalizedTeamNames.isEmpty else { return }

        var request = try buildRequest(path: "audit/missing-team-logos", queryItems: [])
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(normalizedTeamNames)

        let (data, httpResponse) = try await performRequest(
            request,
            operation: "audit_missing_team_logos_post"
        )

        // Allow older servers to ignore this optional telemetry endpoint.
        if httpResponse.statusCode == 404 {
            Self.log("WARN", "missing_logo_audit_endpoint_unavailable op=audit_missing_team_logos_post")
            return
        }

        try validateSuccess(httpResponse, data: data, operation: "audit_missing_team_logos_post")
    }

    func fetchMissingTeamLogosAudit() async throws -> [String] {
        let request = try buildRequest(path: "audit/missing-team-logos", queryItems: [])
        let (data, httpResponse) = try await performRequest(
            request,
            operation: "audit_missing_team_logos_get"
        )
        try validateSuccess(httpResponse, data: data, operation: "audit_missing_team_logos_get")
        return try JSONDecoder().decode([String].self, from: data)
    }

    func removeMissingTeamLogosAuditEntries(_ teamNames: [String]) async throws {
        let normalizedTeamNames = Self.normalizedTeamNames(teamNames)
        guard !normalizedTeamNames.isEmpty else { return }

        let requestBody = try JSONEncoder().encode(normalizedTeamNames)

        var request = try buildRequest(path: "audit/missing-team-logos", queryItems: [])
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = requestBody

        let (data, httpResponse) = try await performRequest(
            request,
            operation: "audit_missing_team_logos_delete"
        )

        if httpResponse.statusCode == 404 {
            var fallbackRequest = try buildRequest(
                path: "audit/missing-team-logos/cleanup",
                queryItems: []
            )
            fallbackRequest.httpMethod = "POST"
            fallbackRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            fallbackRequest.httpBody = requestBody

            let (fallbackData, fallbackResponse) = try await performRequest(
                fallbackRequest,
                operation: "audit_missing_team_logos_cleanup_post"
            )
            try validateSuccess(
                fallbackResponse,
                data: fallbackData,
                operation: "audit_missing_team_logos_cleanup_post"
            )
            return
        }

        try validateSuccess(httpResponse, data: data, operation: "audit_missing_team_logos_delete")
    }

    private func fetchChannelsFromMatchesFallback() async throws -> [String] {
        var queryItems = combinedDateRangeQueryItems()
        queryItems.append(URLQueryItem(name: "page_size", value: "500"))
        let request = try buildRequest(path: "matches", queryItems: queryItems)
        let (data, http) = try await performRequest(request, operation: "channels_fallback_matches")
        try validateSuccess(http, data: data, operation: "channels_fallback_matches")
        let matches = try await decodeMatches(from: data, operation: "channels_fallback_matches")
        return ChannelSelection.selectableChannels(from: matches)
    }

    private func combinedDateRangeQueryItems(now: Date = Date()) -> [URLQueryItem] {
        return [
            URLQueryItem(name: "start", value: Self.dateFormatter.string(from: Self.resultHistoryStartDate(from: now))),
            URLQueryItem(name: "end", value: Self.openEndedFixtureEndDate),
        ]
    }

    private static func dateRangeQueryItems(mode: MatchesViewMode, now: Date = Date()) -> [URLQueryItem] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        switch mode {
        case .fixtures:
            let fixtureStart = Self.fixtureLiveOverlapStartDate(from: today)
            return [
                URLQueryItem(name: "start", value: Self.dateFormatter.string(from: fixtureStart)),
                URLQueryItem(name: "end", value: Self.openEndedFixtureEndDate),
            ]
        case .results:
            return [
                URLQueryItem(name: "start", value: Self.dateFormatter.string(from: Self.resultHistoryStartDate(from: today))),
                URLQueryItem(name: "end", value: Self.dateFormatter.string(from: today)),
            ]
        }
    }

    private static func resultHistoryStartDate(from date: Date) -> Date {
        Calendar.current.date(byAdding: .year, value: -Self.resultsHistoryYears, to: date) ?? date
    }

    private static func fixtureLiveOverlapStartDate(from date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
    }

    private static func dateRangeQueryItems(startDate: Date, endDate: Date) -> [URLQueryItem] {
        let formatter = Self.dateFormatter
        return [
            URLQueryItem(name: "start", value: formatter.string(from: startDate)),
            URLQueryItem(name: "end", value: formatter.string(from: endDate)),
        ]
    }

    private func fetchAllMatches(
        preferences: PreferencesSnapshot,
        mode: MatchesViewMode,
        pageSize: Int = 120,
        dateRangeQueryItems: [URLQueryItem]? = nil,
        includePreferenceFilters: Bool = true,
        hydrateStates: Bool = true,
        ifModifiedSince: Date? = nil
    ) async throws -> MatchResponse {
        var page = 1
        var allMatches: [Match] = []
        var seen = Set<String>()
        var lastUpdated: Date?

        while true {
            let response = try await fetchMatchesPage(
                preferences: preferences,
                mode: mode,
                page: page,
                pageSize: pageSize,
                dateRangeQueryItems: dateRangeQueryItems,
                includePreferenceFilters: includePreferenceFilters,
                hydrateStates: hydrateStates,
                ifModifiedSince: page == 1 ? ifModifiedSince : nil
            )
            if response.isNotModified {
                return MatchResponse(
                    matches: [],
                    lastUpdated: response.lastUpdated,
                    isNotModified: true
                )
            }
            response.matches.forEach { match in
                if !seen.contains(match.id) {
                    seen.insert(match.id)
                    allMatches.append(match)
                }
            }

            if let updated = response.lastUpdated {
                if let current = lastUpdated {
                    lastUpdated = max(current, updated)
                } else {
                    lastUpdated = updated
                }
            }

            if !response.hasMore || response.matches.isEmpty {
                break
            }
            page += 1
        }

        return MatchResponse(
            matches: allMatches,
            lastUpdated: lastUpdated,
            isNotModified: false
        )
    }

    private func hydrateMatchStates(_ matches: [Match]) async throws -> [Match] {
        let ids = matches.compactMap(\.matchDetailsID)
        guard !ids.isEmpty else { return matches }

        let statesByID = try await fetchMatchStates(matchIDs: ids)
        guard !statesByID.isEmpty else { return matches }

        let startedAt = ProcessInfo.processInfo.systemUptime
        let hydrated = matches.map { match in
            guard let matchDetailsID = match.matchDetailsID,
                  let details = statesByID[matchDetailsID] else {
                return match
            }
            return match.withDetails(details, partialState: true)
        }
        let durationMs = Int((ProcessInfo.processInfo.systemUptime - startedAt) * 1000)
        if durationMs >= 16 {
            diagnosticLogAsync("[APIClient][WARN] state_merge_slow matches=\(matches.count) duration_ms=\(durationMs) main_thread=\(Self.isMainThread)")
        }
        return hydrated
    }

    private func hydrateInProgressMatchStatesBestEffort(_ matches: [Match]) async -> [Match] {
        // A stale minute can display as FT before the server has confirmed the result.
        let ids = matches.compactMap { match -> String? in
            guard let status = match.scoreStatus, MatchStatusFormatter.isInProgress(status),
                  match.hasScore || match.isInProgress else { return nil }
            return match.matchDetailsID
        }
        guard !ids.isEmpty else { return matches }

        do {
            let statesByID = try await fetchMatchStates(matchIDs: ids, summaryOnly: true)
            return matches.map { match in
                guard let matchDetailsID = match.matchDetailsID,
                      let details = statesByID[matchDetailsID] else {
                    return match
                }
                return match.withLiveState(details)
            }
        } catch is CancellationError {
            return matches
        } catch {
            Self.log(
                "WARN",
                "fallback op=competition_season_matches using list state because live hydration failed"
            )
            return matches
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let httpDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss 'GMT'"
        return formatter
    }()

    private static func lastUpdated(from response: HTTPURLResponse) -> Date? {
        response
            .value(forHTTPHeaderField: "X-Last-Updated")
            .flatMap { ISO8601DateFormatter().date(from: $0) }
    }

    private func buildRequest(path: String, queryItems: [URLQueryItem]) throws -> URLRequest {
        let resolvedURL = path
            .split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty }
            .reduce(baseURL) { partialURL, component in
                partialURL.appendingPathComponent(component)
            }
        var components = URLComponents(url: resolvedURL, resolvingAgainstBaseURL: false)
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }
        guard let url = components?.url else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("no-cache", forHTTPHeaderField: "Pragma")
        DeviceIdentity.applyHeader(to: &request)
        return request
    }

    private func performRequest(
        _ request: URLRequest,
        operation: String,
        maxAttempts: Int = 2
    ) async throws -> (Data, HTTPURLResponse) {
        let requestID = String(UUID().uuidString.prefix(8))
        let method = request.httpMethod ?? "GET"
        let urlString = request.url?.absoluteString ?? "<unknown>"

        for attempt in 1...maxAttempts {
            try Task.checkCancellation()
            let startedAt = Date()
            Self.log("INFO", "start id=\(requestID) op=\(operation) attempt=\(attempt) method=\(method) url=\(urlString)")

            do {
                let (data, response) = try await session.data(for: request)
                let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)

                guard let httpResponse = response as? HTTPURLResponse else {
                    Self.log("ERROR", "failed id=\(requestID) op=\(operation) reason=invalid_http_response duration_ms=\(durationMs)")
                    throw APIClientError.invalidHTTPResponse(url: urlString)
                }

                let dataSource = httpResponse.value(forHTTPHeaderField: "X-Data-Source") ?? "-"
                let externalDependency = httpResponse.value(forHTTPHeaderField: "X-External-Dependency") ?? "-"
                Self.log(
                    "INFO",
                    "done id=\(requestID) op=\(operation) attempt=\(attempt) status=\(httpResponse.statusCode) bytes=\(data.count) duration_ms=\(durationMs) source=\(dataSource) external=\(externalDependency)"
                )

                if attempt < maxAttempts && Self.retryableStatusCodes.contains(httpResponse.statusCode) {
                    Self.log("WARN", "retrying id=\(requestID) op=\(operation) next_attempt=\(attempt + 1) reason=status_\(httpResponse.statusCode)")
                    try? await Task.sleep(nanoseconds: Self.retryDelayNanos)
                    try Task.checkCancellation()
                    continue
                }

                return (data, httpResponse)
            } catch {
                let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
                Self.log("ERROR", "failed id=\(requestID) op=\(operation) attempt=\(attempt) error=\(error) duration_ms=\(durationMs)")

                if attempt < maxAttempts, Self.isRetryable(error: error) {
                    Self.log("WARN", "retrying id=\(requestID) op=\(operation) next_attempt=\(attempt + 1) reason=transient_error")
                    try? await Task.sleep(nanoseconds: Self.retryDelayNanos)
                    try Task.checkCancellation()
                    continue
                }

                throw error
            }
        }

        throw APIClientError.invalidHTTPResponse(url: urlString)
    }

    private func validateSuccess(
        _ response: HTTPURLResponse,
        data: Data,
        operation: String
    ) throws {
        if response.statusCode == 304 {
            if !data.isEmpty {
                Self.log(
                    "WARN",
                    "not_modified_with_body op=\(operation) status=304 bytes=\(data.count) proceeding_with_cached_body"
                )
            }
            return
        }
        guard (200...299).contains(response.statusCode) else {
            let snippet = String(
                (String(data: data, encoding: .utf8) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(Self.maxLoggedBodyLength)
            )
            let urlString = response.url?.absoluteString ?? "<unknown>"
            Self.log("ERROR", "bad_status op=\(operation) status=\(response.statusCode) url=\(urlString) body=\(snippet)")
            throw APIClientError.badStatus(
                statusCode: response.statusCode,
                url: urlString,
                bodySnippet: snippet
            )
        }
    }

    private func decodeMatches(from data: Data, operation: String) async throws -> [Match] {
        try await Self.decodeResponse([Match].self, from: data, operation: operation) {
            try Self.decodeMatchesPayload(from: $0, operation: operation)
        }
    }

    // Async URLSession requests suspend while waiting for the network, but their
    // callers resume on the main actor. Decode large match/state responses on a
    // detached task so foreground refreshes cannot stop a navigation animation.
    nonisolated static func decodeResponse<Value: Decodable & Sendable>(
        _ type: Value.Type,
        from data: Data,
        operation: String,
        decode: @escaping @Sendable (Data) throws -> Value = { try JSONDecoder().decode(Value.self, from: $0) }
    ) async throws -> Value {
        try Task.checkCancellation()
        let queuedAt = ProcessInfo.processInfo.systemUptime
        let decodingTask = Task.detached(priority: Task.currentPriority) {
            try Task.checkCancellation()
            let startedAt = ProcessInfo.processInfo.systemUptime
            defer {
                let durationMs = Int((ProcessInfo.processInfo.systemUptime - startedAt) * 1000)
                let queueMs = Int((startedAt - queuedAt) * 1000)
                diagnosticLogAsync("[APIClient][INFO] decode_complete op=\(operation) bytes=\(data.count) duration_ms=\(durationMs) queue_ms=\(queueMs) main_thread=\(Self.isMainThread)")
            }
            let value = try decode(data)
            try Task.checkCancellation()
            return value
        }
        return try await withTaskCancellationHandler {
            let value = try await decodingTask.value
            try Task.checkCancellation()
            return value
        } onCancel: {
            decodingTask.cancel()
        }
    }

    private nonisolated static var isMainThread: Bool { Thread.isMainThread }

    private nonisolated static func decodeMatchesPayload(
        from data: Data,
        operation: String
    ) throws -> [Match] {
        do {
            return try JSONDecoder().decode([Match].self, from: data)
        } catch {
            do {
                return try JSONDecoder().decode(MatchesEnvelope.self, from: data).matches
            } catch {
                Self.log("WARN", "decode_failed op=\(operation) strategy=lossy error=\(error)")
                return try decodeMatchesLossy(from: data, operation: operation)
            }
        }
    }

    private nonisolated static func decodeMatchesLossy(
        from data: Data,
        operation: String
    ) throws -> [Match] {
        let root = try JSONSerialization.jsonObject(with: data)
        let items: [Any]
        if let arrayRoot = root as? [Any] {
            items = arrayRoot
        } else if
            let objectRoot = root as? [String: Any],
            let nested = objectRoot["matches"] as? [Any] {
            items = nested
        } else {
            throw APIClientError.invalidMatchesPayload(
                operation: operation,
                reason: "Expected top-level JSON array or object with matches"
            )
        }

        var decoded: [Match] = []
        decoded.reserveCapacity(items.count)
        let decoder = JSONDecoder()

        for (index, item) in items.enumerated() {
            guard JSONSerialization.isValidJSONObject(item) else {
                Self.log("WARN", "decode_skip op=\(operation) index=\(index) reason=invalid_json_object")
                continue
            }
            do {
                let itemData = try JSONSerialization.data(withJSONObject: item)
                let match = try decoder.decode(Match.self, from: itemData)
                decoded.append(match)
            } catch {
                Self.log("WARN", "decode_skip op=\(operation) index=\(index) error=\(error)")
            }
        }

        Self.log("INFO", "decode_lossy_done op=\(operation) kept=\(decoded.count) dropped=\(items.count - decoded.count)")
        return decoded
    }

    private nonisolated static func log(_ level: String, _ message: @autoclosure () -> String) {
        diagnosticLog("[APIClient][\(level)] \(message())")
    }

    private static func isRetryable(error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut,
             .cannotFindHost,
             .cannotConnectToHost,
             .networkConnectionLost,
             .dnsLookupFailed,
             .notConnectedToInternet:
            return true
        default:
            return false
        }
    }

    private static func normalizedMatchDetailsID(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        let allowed = CharacterSet.alphanumerics
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return trimmed
    }

    private static func normalizedTeamNames(_ teamNames: [String]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []

        for teamName in teamNames {
            let normalized = teamName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            guard !normalized.isEmpty else { continue }
            let key = normalized.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            ordered.append(normalized)
        }

        return ordered
    }
}

enum APIClientError: LocalizedError {
    case invalidHTTPResponse(url: String)
    case badStatus(statusCode: Int, url: String, bodySnippet: String)
    case invalidMatchesPayload(operation: String, reason: String)
    case invalidMatchDetailsID(String)
    case invalidPlayerID(String)
    case invalidTeamID(String)
    case invalidManagerID(String)

    var errorDescription: String? {
        switch self {
        case let .invalidHTTPResponse(url):
            return "Invalid HTTP response for request: \(url)"
        case let .badStatus(statusCode, url, bodySnippet):
            if bodySnippet.isEmpty {
                return "Request failed with status \(statusCode): \(url)"
            }
            return "Request failed with status \(statusCode): \(url) body=\(bodySnippet)"
        case let .invalidMatchesPayload(operation, reason):
            return "Invalid matches payload for \(operation): \(reason)"
        case let .invalidMatchDetailsID(matchId):
            return "Invalid match details id: \(matchId)"
        case let .invalidPlayerID(playerId):
            return "Invalid player id: \(playerId)"
        case let .invalidTeamID(teamId):
            return "Invalid team id: \(teamId)"
        case let .invalidManagerID(managerId):
            return "Invalid manager id: \(managerId)"
        }
    }
}

struct MatchResponse {
    let matches: [Match]
    let lastUpdated: Date?
    let isNotModified: Bool
}

struct CompetitionCatalogEntry: Codable, Hashable, Sendable {
    let id: String?
    let name: String
    let aliases: [String]?
    let weight: Double
    let region: String?
    let logoURL: String?
    var supportsTable: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case aliases
        case weight
        case region
        case logoURL = "logo_url"
        case supportsTable = "supports_table"
    }

    nonisolated var stableID: String {
        if let id, !id.isEmpty { return id }
        return name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: "-")
    }

    nonisolated var allNames: [String] {
        [name] + (aliases ?? [])
    }
}

struct CompetitionCatalogResponse: Codable, Hashable, Sendable {
    let competitions: [CompetitionCatalogEntry]
    let updatedAt: String?
    let source: String?

    enum CodingKeys: String, CodingKey {
        case competitions
        case updatedAt = "updated_at"
        case source
    }
}

struct TeamCatalogEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let aliases: [String]
    let competitionIDs: [String]
    let competitionNames: [String]
    let sourceTeamIDs: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case aliases
        case competitionIDs = "competition_ids"
        case competitionNames = "competition_names"
        case sourceTeamIDs = "source_team_ids"
    }
}

struct TeamCatalogResponse: Codable, Hashable, Sendable {
    let teams: [TeamCatalogEntry]
    let count: Int
    let totalCount: Int
    let offset: Int
    let limit: Int
    let hasMore: Bool
    let updatedAt: String?
    let source: String?

    enum CodingKeys: String, CodingKey {
        case teams
        case count
        case totalCount = "total_count"
        case offset
        case limit
        case hasMore = "has_more"
        case updatedAt = "updated_at"
        case source
    }
}

struct FixtureCalendarCompetition: Codable, Hashable, Sendable {
    let id: String
    let matchCount: Int
    let hasUnfinished: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case matchCount = "match_count"
        case hasUnfinished = "has_unfinished"
    }
}

struct FixtureCalendarDay: Codable, Hashable, Identifiable, Sendable {
    let date: String
    let matchCount: Int
    let topMatchCount: Int
    let hasUnfinished: Bool
    let topMatchesHaveUnfinished: Bool
    let competitions: [FixtureCalendarCompetition]

    var id: String { date }

    enum CodingKeys: String, CodingKey {
        case date
        case matchCount = "match_count"
        case topMatchCount = "top_match_count"
        case hasUnfinished = "has_unfinished"
        case topMatchesHaveUnfinished = "top_matches_have_unfinished"
        case competitions
    }
}

struct FixtureCalendarResponse: Codable, Hashable, Sendable {
    let days: [FixtureCalendarDay]
    let selectionApplied: Bool?
    let updatedAt: String?
    let source: String?

    enum CodingKeys: String, CodingKey {
        case days
        case selectionApplied = "selection_applied"
        case updatedAt = "updated_at"
        case source
    }
}

struct TeamShortNamesResponse: Codable, Sendable {
    let updatedAt: String?
    let shortNames: [String: String]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case shortNames = "short_names"
    }
}

struct MatchPageResponse {
    let matches: [Match]
    let lastUpdated: Date?
    let page: Int
    let pageSize: Int
    let totalCount: Int
    let hasMore: Bool
    let isNotModified: Bool
}

private struct MatchStatesRequestBody: Encodable {
    let ids: [String]
}

private nonisolated struct MatchesEnvelope: Decodable {
    let matches: [Match]
}

private struct CacheStateResponse: Decodable {
    let updatedAt: Date?
    let domains: CacheStateDomainsResponse

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case domains
    }

    var generations: CacheGenerationSnapshot {
        CacheGenerationSnapshot(
            matches: domains.matches?.generation ?? 0,
            matchDetails: domains.matchDetails?.generation ?? 0,
            bbcLive: domains.bbcLive?.generation ?? 0,
            updatedAt: updatedAt
        )
    }
}

private struct CacheStateDomainsResponse: Decodable {
    let matches: CacheStateDomainResponse?
    let matchDetails: CacheStateDomainResponse?
    let bbcLive: CacheStateDomainResponse?

    enum CodingKeys: String, CodingKey {
        case matches
        case matchDetails = "match_details"
        case bbcLive = "bbc_live"
    }
}

private struct CacheStateDomainResponse: Decodable {
    let generation: Int
}

struct LeagueTablesResponse: Codable, Hashable, Sendable {
    let leagues: [LeagueTable]
    let lastUpdated: Date?

    private enum CodingKeys: String, CodingKey {
        case leagues
        case lastUpdated
    }

    nonisolated init(leagues: [LeagueTable], lastUpdated: Date?) {
        self.leagues = leagues
        self.lastUpdated = lastUpdated
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        leagues = try container.decodeIfPresent([LeagueTable].self, forKey: .leagues) ?? []
        lastUpdated = try container.decodeIfPresent(Date.self, forKey: .lastUpdated)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(leagues, forKey: .leagues)
        try container.encodeIfPresent(lastUpdated, forKey: .lastUpdated)
    }
}

struct TeamRankingEntry: Codable, Hashable, Sendable {
    let bsdId: String?
    let name: String
    let points: Double?
    let aliases: [String]

    enum CodingKeys: String, CodingKey {
        case bsdId = "BsdId"
        case name = "Name"
        case nameLower = "name"
        case points = "Points"
        case pointsLower = "points"
        case elo = "elo"
        case rating = "rating"
        case aliases = "aliases"
        case aliasesUpper = "Aliases"
    }

    nonisolated init(name: String, points: Double?, aliases: [String], bsdId: String? = nil) {
        self.bsdId = bsdId
        self.name = name
        self.points = points
        self.aliases = aliases
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        bsdId = try container.decodeIfPresent(String.self, forKey: .bsdId)
        if let primaryName = try container.decodeIfPresent(String.self, forKey: .name) {
            name = primaryName
        } else if let fallbackName = try container.decodeIfPresent(String.self, forKey: .nameLower) {
            name = fallbackName
        } else {
            name = ""
        }

        if let numericPoints = try container.decodeIfPresent(Double.self, forKey: .points) {
            points = numericPoints
        } else if let numericPoints = try container.decodeIfPresent(Double.self, forKey: .pointsLower) {
            points = numericPoints
        } else if let numericPoints = try container.decodeIfPresent(Double.self, forKey: .elo) {
            points = numericPoints
        } else if let numericPoints = try container.decodeIfPresent(Double.self, forKey: .rating) {
            points = numericPoints
        } else if let stringPoints = try container.decodeIfPresent(String.self, forKey: .points),
                  let parsed = Double(stringPoints) {
            points = parsed
        } else if let stringPoints = try container.decodeIfPresent(String.self, forKey: .pointsLower),
                  let parsed = Double(stringPoints) {
            points = parsed
        } else if let stringPoints = try container.decodeIfPresent(String.self, forKey: .elo),
                  let parsed = Double(stringPoints) {
            points = parsed
        } else if let stringPoints = try container.decodeIfPresent(String.self, forKey: .rating),
                  let parsed = Double(stringPoints) {
            points = parsed
        } else {
            points = nil
        }

        if let primaryAliases = try container.decodeIfPresent([String].self, forKey: .aliases) {
            aliases = primaryAliases
        } else if let fallbackAliases = try container.decodeIfPresent([String].self, forKey: .aliasesUpper) {
            aliases = fallbackAliases
        } else {
            aliases = []
        }
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(bsdId, forKey: .bsdId)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(points, forKey: .points)
        try container.encode(aliases, forKey: .aliases)
    }
}

struct TeamRankingSettingsResponse: Codable, Hashable, Sendable {
    let defaultElo: Double
    let updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case defaultElo = "default_elo"
        case updatedAt = "updated_at"
    }

    init(defaultElo: Double, updatedAt: Date?) {
        self.defaultElo = defaultElo
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let numericValue = try container.decodeIfPresent(Double.self, forKey: .defaultElo) {
            defaultElo = numericValue
        } else if let stringValue = try container.decodeIfPresent(String.self, forKey: .defaultElo),
                  let parsed = Double(stringValue) {
            defaultElo = parsed
        } else {
            defaultElo = TeamRankingSettings.defaultDefaultElo
        }

        if let updatedAtString = try container.decodeIfPresent(String.self, forKey: .updatedAt) {
            updatedAt = ISO8601DateFormatter().date(from: updatedAtString)
        } else {
            updatedAt = nil
        }
    }
}

nonisolated struct TeamColorsCatalogResponse: Codable, Hashable, Sendable {
    let updatedAt: String?
    let defaultStyle: TeamColorStyleResponse
    let teams: [TeamColorRecordResponse]
    let identityGroups: [TeamIdentityGroupResponse]

    enum CodingKeys: String, CodingKey {
        case updatedAt
        case defaultStyle = "default"
        case teams
        case identityGroups = "identity_groups"
    }

    init(
        updatedAt: String?,
        defaultStyle: TeamColorStyleResponse,
        teams: [TeamColorRecordResponse],
        identityGroups: [TeamIdentityGroupResponse]
    ) {
        self.updatedAt = updatedAt
        self.defaultStyle = defaultStyle
        self.teams = teams
        self.identityGroups = identityGroups
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        defaultStyle = try container.decode(TeamColorStyleResponse.self, forKey: .defaultStyle)
        teams = try container.decodeIfPresent([TeamColorRecordResponse].self, forKey: .teams) ?? []
        identityGroups = try container.decodeIfPresent([TeamIdentityGroupResponse].self, forKey: .identityGroups) ?? []
    }
}

nonisolated struct TeamColorStyleResponse: Codable, Hashable, Sendable {
    let primary: String
    let secondary: String
    let scheme: String?
}

nonisolated struct TeamColorRecordResponse: Codable, Hashable, Sendable {
    let name: String
    let aliases: [String]
    let primary: String
    let secondary: String
    let scheme: String?
}

nonisolated struct TeamIdentityGroupResponse: Codable, Hashable, Sendable {
    let name: String
    let aliases: [String]
}

private extension MatchesViewMode {
    var sortOrder: String {
        switch self {
        case .fixtures:
            return "asc"
        case .results:
            return "desc"
        }
    }
}

struct BbcMatch: Codable, Hashable {
    let homeTeam: String
    let awayTeam: String
    let homeScore: Int
    let awayScore: Int
    let aggregateHomeScore: Int?
    let aggregateAwayScore: Int?
    let matchTime: String
    let detailsURL: String?
    let homeGoalScorers: [MatchGoalScorer]
    let awayGoalScorers: [MatchGoalScorer]
    let homeAssists: [MatchAssistProvider]
    let awayAssists: [MatchAssistProvider]
    let homeRedCards: [MatchRedCardEvent]
    let awayRedCards: [MatchRedCardEvent]

    enum CodingKeys: String, CodingKey {
        case homeTeam = "home_team"
        case awayTeam = "away_team"
        case homeScore = "home_score"
        case awayScore = "away_score"
        case aggregateHomeScore = "aggregate_home_score"
        case aggregateAwayScore = "aggregate_away_score"
        case matchTime = "match_time"
        case detailsURL = "details_url"
        case homeGoalScorers = "home_goal_scorers"
        case awayGoalScorers = "away_goal_scorers"
        case homeAssists = "home_assists"
        case awayAssists = "away_assists"
        case homeRedCards = "home_red_cards"
        case awayRedCards = "away_red_cards"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        homeTeam = try container.decode(String.self, forKey: .homeTeam)
        awayTeam = try container.decode(String.self, forKey: .awayTeam)
        homeScore = try container.decode(Int.self, forKey: .homeScore)
        awayScore = try container.decode(Int.self, forKey: .awayScore)
        aggregateHomeScore = try container.decodeIfPresent(Int.self, forKey: .aggregateHomeScore)
        aggregateAwayScore = try container.decodeIfPresent(Int.self, forKey: .aggregateAwayScore)
        matchTime = try container.decode(String.self, forKey: .matchTime)
        detailsURL = try container.decodeIfPresent(String.self, forKey: .detailsURL)
        homeGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .homeGoalScorers) ?? []
        awayGoalScorers = try container.decodeIfPresent([MatchGoalScorer].self, forKey: .awayGoalScorers) ?? []
        homeAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .homeAssists) ?? []
        awayAssists = try container.decodeIfPresent([MatchAssistProvider].self, forKey: .awayAssists) ?? []
        homeRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .homeRedCards) ?? []
        awayRedCards = try container.decodeIfPresent([MatchRedCardEvent].self, forKey: .awayRedCards) ?? []
    }
}
