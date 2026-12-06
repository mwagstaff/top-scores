import Foundation
import SwiftUI
import EventKit

enum MatchRowLayoutStyle {
    case standard
    case compactFixture
}

enum MatchRowPresentationStyle {
    case standalone
    case embedded
}

struct MatchRowPreferences: Equatable {
    let hasFantasyManagerEntry: Bool
    let showFantasyExpectedPoints: Bool
    let showFantasyRealTimePoints: Bool
    let showFantasyFixtureLogos: Bool
    let showCompactFixtureFantasyLogo: Bool
    let showCompactFixtureTvLogo: Bool
    let showCompactFixtureStarRating: Bool

    init(preferences: PreferencesStore, hasFantasyManagerEntry: Bool) {
        self.hasFantasyManagerEntry = hasFantasyManagerEntry
        showFantasyExpectedPoints = preferences.showFantasyExpectedPoints
        showFantasyRealTimePoints = preferences.showFantasyRealTimePoints
        showFantasyFixtureLogos = preferences.showFantasyFixtureLogos
        showCompactFixtureFantasyLogo = preferences.showCompactFixtureFantasyLogo
        showCompactFixtureTvLogo = preferences.showCompactFixtureTvLogo
        showCompactFixtureStarRating = preferences.showCompactFixtureStarRating
    }

    static let disabledFantasy = MatchRowPreferences(
        hasFantasyManagerEntry: false,
        showFantasyExpectedPoints: false,
        showFantasyRealTimePoints: false,
        showFantasyFixtureLogos: false,
        showCompactFixtureFantasyLogo: false,
        showCompactFixtureTvLogo: false,
        showCompactFixtureStarRating: false
    )

    private init(
        hasFantasyManagerEntry: Bool,
        showFantasyExpectedPoints: Bool,
        showFantasyRealTimePoints: Bool,
        showFantasyFixtureLogos: Bool,
        showCompactFixtureFantasyLogo: Bool,
        showCompactFixtureTvLogo: Bool,
        showCompactFixtureStarRating: Bool
    ) {
        self.hasFantasyManagerEntry = hasFantasyManagerEntry
        self.showFantasyExpectedPoints = showFantasyExpectedPoints
        self.showFantasyRealTimePoints = showFantasyRealTimePoints
        self.showFantasyFixtureLogos = showFantasyFixtureLogos
        self.showCompactFixtureFantasyLogo = showCompactFixtureFantasyLogo
        self.showCompactFixtureTvLogo = showCompactFixtureTvLogo
        self.showCompactFixtureStarRating = showCompactFixtureStarRating
    }
}

struct MatchRowTeamSummary: Equatable, Sendable {
    let position: Int
    let form: [String]
}

struct MatchRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var teamColorCatalog = TeamColorCatalog.shared
    @State private var loadedTeamEvents: MatchDetailsPayload?

    let match: Match
    var showTeamEvents: Bool = false
    var apiBaseURL: String? = nil
    var showLeague: Bool = false
    var showBroadcastDetails: Bool = true
    var showWatchabilityRating: Bool = false
    var showFantasyBadge: Bool = true
    var showFantasyPlayerContributions: Bool = false
    var centerFooterText: String? = nil
    var centerFooterColor: Color = .secondary
    var isLargePresentation: Bool = false
    var teamLogoScale: CGFloat = 1.0
    var showsFinishedInlineAggregateBrackets: Bool = false
    var layoutStyle: MatchRowLayoutStyle = .standard
    var presentationStyle: MatchRowPresentationStyle = .standalone
    var broadcastRegionCode: String? = nil
    var fantasyContext: FantasyMatchRowContext = .empty
    var rowPreferences: MatchRowPreferences = .disabledFantasy
    var homeTeamSummary: MatchRowTeamSummary? = nil
    var awayTeamSummary: MatchRowTeamSummary? = nil
    var enablesTeamDetailsNavigation: Bool = false
    var prefersShortTeamNames: Bool = true
    var body: some View {
        matchCard
            .task(id: "\(match.matchDetailsID ?? match.id)|\(showTeamEvents)|\(match.isInProgress)|\(match.isFinished)|\(match.isAbandoned)") {
                await loadTeamEventsIfNeeded()
            }
    }

    private func loadTeamEventsIfNeeded() async {
        guard showTeamEvents,
              match.isInProgress || match.isFinished || match.isAbandoned,
              let detailsID = match.matchDetailsID,
              let apiBaseURL,
              let baseURL = URL(string: apiBaseURL) else { return }

        if !match.isInProgress, let cached = await MatchDetailsCache.shared.load(for: detailsID),
           !Task.isCancelled {
            loadedTeamEvents = cached
        }

        repeat {
            do {
                let details = try await APIClient(baseURL: baseURL).fetchMatchDetails(matchId: detailsID)
                guard !Task.isCancelled else { return }
                loadedTeamEvents = details
                await MatchDetailsCache.shared.save(details, for: detailsID)
            } catch {
                if Task.isCancelled { return }
            }
            guard match.isInProgress else { return }
            try? await Task.sleep(for: .seconds(30))
        } while !Task.isCancelled
    }

    private var teamEventDetails: MatchDetailsPayload? {
        guard showTeamEvents, loadedTeamEvents?.id == match.matchDetailsID else { return nil }
        return loadedTeamEvents
    }

    private var matchCard: some View {
        Group {
            switch layoutStyle {
            case .standard:
                standardMatchCard
            case .compactFixture:
                compactFixtureMatchCard
            }
        }
    }

    private var standardMatchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showLeague {
                Text(match.displayLeague)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 10) {
                    TeamLogo(
                        name: match.homeTeam,
                        teamId: match.homeTeamId,
                        alternateNames: [match.homeShortName].compactMap { $0 },
                        size: logoSize
                    )

                    HStack(alignment: .center, spacing: 8) {
                        teamNameLabel(isHome: true)

                        scoreAndStatusRow

                        teamNameLabel(isHome: false)
                    }
                    .frame(maxWidth: .infinity)

                    TeamLogo(
                        name: match.awayTeam,
                        teamId: match.awayTeamId,
                        alternateNames: [match.awayShortName].compactMap { $0 },
                        size: logoSize
                    )
                }
                .frame(maxWidth: .infinity)

                if let extendedMatchStatusText = match.extendedMatchStatusText {
                    Text(extendedMatchStatusText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                } else if !shouldShowInlineAggregateBrackets,
                          let winnerSummaryText = match.winnerSummaryText {
                    Text(winnerSummaryText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                } else if !shouldShowInlineAggregateBrackets,
                          let aggregateSummaryText = match.aggregateSummaryText {
                    Text("(\(aggregateSummaryText))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                if match.winnerSummaryText == nil, let penaltyResult = match.penaltyResult {
                    Text(penaltyResult)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }

                if showTeamEvents && hasTeamMatchEvents {
                    MatchTeamEventListView(entries: teamEventEntries)
                        .padding(.top, 4)
                }

                if let footerLabel = resolvedCenterFooterText, !footerLabel.isEmpty {
                    Text(footerLabel)
                        .font(centerFooterFont)
                        .fontWeight(.semibold)
                        .foregroundStyle(resolvedCenterFooterColor)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
            }

            let contributions = fantasyPlayerContributions
            if shouldShowFooterRow(contributions: contributions) {
                footerRow(contributions: contributions)
            }
        }
        .padding(cardPadding)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(
            MatchCardChrome(
                cornerRadius: cardCornerRadius,
                isLive: match.isInProgress,
                isFinal: match.isFinalRound,
                isEmbedded: presentationStyle == .embedded
            )
        )
    }

    private var compactFixtureMatchCard: some View {
        VStack(alignment: .leading, spacing: compactFixtureVerticalSpacing) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    if showLeague {
                        Text(match.displayLeague)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    compactFixtureCenterContent
                        .frame(maxWidth: .infinity, alignment: .center)

                    accessibilityCompactTeamLine(isHome: true)
                    accessibilityCompactTeamLine(isHome: false)

                    if !showWatchabilityRating {
                        compactFixtureSecondRow
                    }
                }
            } else {
                if showLeague {
                    Text(match.displayLeague)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .center, spacing: compactFixtureHorizontalSpacing) {
                    TeamLogo(
                        name: match.homeTeam,
                        teamId: match.homeTeamId,
                        alternateNames: [match.homeShortName].compactMap { $0 },
                        size: logoSize
                    )

                    VStack(spacing: compactFixtureContentRowSpacing) {
                        HStack(alignment: .firstTextBaseline, spacing: compactFixtureHorizontalSpacing) {
                            teamNameLabel(isHome: true)

                            compactFixtureCenterContent

                            teamNameLabel(isHome: false)
                        }

                        if !showWatchabilityRating {
                            compactFixtureSecondRow
                        }
                    }
                    .frame(maxWidth: .infinity)

                    TeamLogo(
                        name: match.awayTeam,
                        teamId: match.awayTeamId,
                        alternateNames: [match.awayShortName].compactMap { $0 },
                        size: logoSize
                    )
                }
            }

            if let extendedMatchStatusText = match.extendedMatchStatusText {
                Text(extendedMatchStatusText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if showTeamEvents && hasTeamMatchEvents {
                MatchTeamEventListView(entries: teamEventEntries)
                    .padding(.top, 4)
            }

            if showWatchabilityRating {
                compactFixtureSecondRow
            }
        }
        .padding(cardPadding)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(
            MatchCardChrome(
                cornerRadius: cardCornerRadius,
                isLive: match.isInProgress,
                isFinal: match.isFinalRound,
                isEmbedded: presentationStyle == .embedded
            )
        )
    }

    private func accessibilityCompactTeamLine(isHome: Bool) -> some View {
        HStack(spacing: 12) {
            TeamLogo(
                name: isHome ? match.homeTeam : match.awayTeam,
                teamId: isHome ? match.homeTeamId : match.awayTeamId,
                alternateNames: [isHome ? match.homeShortName : match.awayShortName].compactMap { $0 },
                size: max(logoSize, 36)
            )

            if enablesTeamDetailsNavigation {
                NavigationLink(value: teamDetailsContext(isHome: isHome)) {
                    accessibilityCompactTeamName(isHome: isHome)
                }
                .buttonStyle(.plain)
                .accessibilityHint("View team details")
                .prewarmTeamStadiumPhotoFromEnvironment(
                    for: teamDetailsContext(isHome: isHome),
                    candidateMatches: [match]
                )
            } else {
                accessibilityCompactTeamName(isHome: isHome)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func accessibilityCompactTeamName(isHome: Bool) -> some View {
        let displayName = teamDisplayName(isHome: isHome)
        let summary = isHome ? homeTeamSummary : awayTeamSummary

        return VStack(alignment: .leading, spacing: 4) {
            Text(displayName)
                .font(teamNameFont)
                .foregroundStyle(.primary)
                .opacity(match.isAbandoned ? 0.5 : 1.0)
                .lineLimit(2)

            if let summary {
                Text(Self.ordinal(summary.position))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .opacity(match.isAbandoned ? 0.5 : 1.0)

                if !summary.form.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(Array(summary.form.prefix(5).enumerated()), id: \.offset) { _, result in
                            MatchRowFormBadge(result: result)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(teamAccessibilityLabel(isHome: isHome, summary: summary))
    }

    private var homeScoreText: String? {
        if match.isPostponed {
            return nil
        }
        return match.homeScore.map(String.init)
    }

    @ViewBuilder
    private func teamNameLabel(isHome: Bool) -> some View {
        if enablesTeamDetailsNavigation {
            NavigationLink(value: teamDetailsContext(isHome: isHome)) {
                teamNameContent(isHome: isHome)
            }
            .buttonStyle(.plain)
            .accessibilityHint("View team details")
            .prewarmTeamStadiumPhotoFromEnvironment(
                for: teamDetailsContext(isHome: isHome),
                candidateMatches: [match]
            )
        } else {
            teamNameContent(isHome: isHome)
        }
    }

    private func teamNameContent(isHome: Bool) -> some View {
        let displayName = teamDisplayName(isHome: isHome)
        let summary = isHome ? homeTeamSummary : awayTeamSummary
        let horizontalAlignment: HorizontalAlignment = isHome ? .trailing : .leading
        let frameAlignment: Alignment = isHome ? .trailing : .leading

        return VStack(alignment: horizontalAlignment, spacing: 3) {
            Text(displayName)
                .font(teamNameFont)
                .foregroundStyle(.primary)
                .opacity(match.isAbandoned ? 0.5 : 1.0)
                .lineLimit(1)
                .truncationMode(.tail)

            if let summary {
                Text(Self.ordinal(summary.position))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .opacity(match.isAbandoned ? 0.5 : 1.0)

                if !summary.form.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(Array(summary.form.prefix(5).enumerated()), id: \.offset) { _, result in
                            MatchRowFormBadge(result: result)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .layoutPriority(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(teamAccessibilityLabel(isHome: isHome, summary: summary))
    }

    private func teamDetailsContext(isHome: Bool) -> TeamDetailsContext {
        let teamName = isHome ? match.homeTeam : match.awayTeam
        let teamID = isHome ? match.homeTeamId : match.awayTeamId
        let shortName = isHome ? match.homeShortName : match.awayShortName
        return TeamDetailsContext(
            teamID: teamID,
            teamName: teamName,
            displayName: teamName,
            alternateNames: [shortName].compactMap { $0 },
            originatingLeagueID: match.leagueId,
            originatingLeagueName: match.league,
            originatingMatch: match
        )
    }

    private func teamDisplayName(isHome: Bool) -> String {
        let fullName = isHome ? match.homeTeam : match.awayTeam
        guard prefersShortTeamNames else { return fullName }

        let providerName = isHome ? match.homeShortName : match.awayShortName
        return TeamIdentityStore.shared.preferredDisplayShortName(
            for: fullName,
            providerShortName: providerName
        ) ?? fullName
    }

    private func teamAccessibilityLabel(isHome: Bool, summary: MatchRowTeamSummary?) -> String {
        let teamName = isHome ? match.homeTeam : match.awayTeam
        guard let summary else { return teamName }
        let form = summary.form.prefix(5).joined(separator: ", ")
        return form.isEmpty
            ? "\(teamName), \(Self.ordinal(summary.position))"
            : "\(teamName), \(Self.ordinal(summary.position)), form \(form)"
    }

    private static func ordinal(_ value: Int) -> String {
        let remainder100 = value % 100
        if remainder100 >= 11 && remainder100 <= 13 { return "\(value)th" }
        switch value % 10 {
        case 1: return "\(value)st"
        case 2: return "\(value)nd"
        case 3: return "\(value)rd"
        default: return "\(value)th"
        }
    }

    private var awayScoreText: String? {
        if match.isPostponed {
            return nil
        }
        return match.awayScore.map(String.init)
    }

    private var centerStatusText: String {
        if match.isPostponed {
            return isLargePresentation ? "Postponed" : "Postp"
        }
        if match.isAbandoned {
            return "ABD"
        }
        if let status = match.displayScoreStatus {
            return status
        }
        if match.hasScore {
            return "-"
        }
        return match.time
    }

    private var isMatchFinished: Bool {
        match.isFinished
    }

    private var shouldShowFantasyParticipationBadge: Bool {
        fantasyParticipationBadgeVisibility(
            for: match,
            showFantasyBadge: showFantasyBadge,
            layoutStyle: layoutStyle,
            rowPreferences: rowPreferences,
            fantasyContext: fantasyContext
        )
    }

    // nil hides points. An empty list means points are enabled but no players match.
    private var fantasyPlayerContributions: [FantasyMatchContributionDisplay]? {
        guard showFantasyPlayerContributions,
              !match.isPostponed, !match.isAbandoned,
              rowPreferences.hasFantasyManagerEntry,
              fantasyContext.isEligibleFixture(match),
              let lookup = fantasyContext.lookup
        else {
            return nil
        }

        let shouldShowExpectedPoints = match.isUpcomingScorelessFixture &&
            rowPreferences.showFantasyExpectedPoints &&
            lookup.hasExpectedPoints
        let shouldShowRealTimePoints = match.isInProgress && rowPreferences.showFantasyRealTimePoints

        guard shouldShowExpectedPoints || shouldShowRealTimePoints else {
            return nil
        }

        return lookup.involvedPlayers(
            in: match,
            preferExpectedPoints: shouldShowExpectedPoints
        )
    }

    private func shouldShowFooterRow(contributions: [FantasyMatchContributionDisplay]?) -> Bool {
        if match.isPostponed || match.isAbandoned {
            return false
        }
        return (showBroadcastDetails && !isMatchFinished) ||
        shouldShowFantasyParticipationBadge ||
        contributions != nil
    }

    private var resolvedCenterFooterText: String? {
        if match.isPostponed {
            return "Match postponed"
        }
        return centerFooterText
    }

    private var resolvedCenterFooterColor: Color {
        match.isPostponed ? .secondary : centerFooterColor
    }

    @ViewBuilder
    private func footerRow(contributions: [FantasyMatchContributionDisplay]?) -> some View {
        HStack(alignment: .center, spacing: 8) {
            footerLeadingContent(contributions: contributions ?? [])

            if contributions?.isEmpty == true {
                Text("-")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 3)
                    .background(Color.gray.opacity(0.32), in: Capsule())
                    .accessibilityLabel("No FPL players involved")
            }

            if showBroadcastDetails && !isMatchFinished {
                TvLogoRow(channels: filteredBroadcastChannels)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if shouldShowFantasyParticipationBadge {
                FantasyMatchParticipationBadge()
                    .padding(.leading, showBroadcastDetails && !isMatchFinished ? 4 : 0)
            }
        }
    }

    @ViewBuilder
    private func footerLeadingContent(contributions: [FantasyMatchContributionDisplay]) -> some View {
        if !contributions.isEmpty {
            FantasyMatchContributionStrip(contributions: contributions)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
        } else if showBroadcastDetails && !isMatchFinished {
            Text(match.tvChannels.isEmpty ? "TV TBA" : match.tvChannels.map(\.name).joined(separator: " • "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
        } else {
            Spacer(minLength: 0)
        }
    }

    private var scoreAndStatusRow: some View {
        HStack(spacing: 8) {
            if let aggregateHomeBracketText {
                Text(aggregateHomeBracketText)
                    .font(aggregateBracketFont)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
            }

            if let homeScoreText {
                Text(homeScoreText)
                    .font(scoreFont)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(minWidth: 14, alignment: .trailing)
            }

            TimelineView(.explicit(match.delayCheckDates)) { _ in
                MatchTimeStatusView(
                    text: centerStatusText,
                    isLive: match.isInProgress,
                    isLargePresentation: isLargePresentation,
                    accessibilityText: match.isPostponed ? "Match postponed" : match.isAbandoned ? "Match abandoned" : nil
                )
            }
            .fixedSize(horizontal: true, vertical: false)

            if let awayScoreText {
                Text(awayScoreText)
                    .font(scoreFont)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(minWidth: 14, alignment: .leading)
            }

            if let aggregateAwayBracketText {
                Text(aggregateAwayBracketText)
                    .font(aggregateBracketFont)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .opacity(match.isAbandoned ? 0.5 : 1.0)
    }

    private var aggregateHomeBracketText: String? {
        guard shouldShowInlineAggregateBrackets,
              let aggregateHomeScore = match.resolvedAggregateHomeScore else {
            return nil
        }
        return "(\(aggregateHomeScore))"
    }

    private var aggregateAwayBracketText: String? {
        guard shouldShowInlineAggregateBrackets,
              let aggregateAwayScore = match.resolvedAggregateAwayScore else {
            return nil
        }
        return "(\(aggregateAwayScore))"
    }

    static func shouldShowInlineAggregateBrackets(
        match: Match,
        layoutStyle: MatchRowLayoutStyle,
        showsFinishedInlineAggregateBrackets: Bool
    ) -> Bool {
        if match.shouldShowAggregateBracketScoresInline {
            return true
        }

        return (layoutStyle == .compactFixture || showsFinishedInlineAggregateBrackets) &&
        (match.isFinished || match.isInProgress) &&
        match.hasDisplayableAggregateScore
    }

    private var shouldShowInlineAggregateBrackets: Bool {
        Self.shouldShowInlineAggregateBrackets(
            match: match,
            layoutStyle: layoutStyle,
            showsFinishedInlineAggregateBrackets: showsFinishedInlineAggregateBrackets
        )
    }

    private var teamNameFont: Font {
        if isLargePresentation {
            return .caption
        }
        switch layoutStyle {
        case .standard:
            return .subheadline
        case .compactFixture:
            return .subheadline
        }
    }

    private var centerFooterFont: Font {
        isLargePresentation ? .caption : .caption2
    }

    private var scoreFont: Font {
        if isLargePresentation {
            return .caption
        }
        switch layoutStyle {
        case .standard:
            return .headline
        case .compactFixture:
            return .headline
        }
    }

    private var aggregateBracketFont: Font {
        if isLargePresentation {
            return .caption2
        }
        switch layoutStyle {
        case .standard:
            return .caption
        case .compactFixture:
            return .caption
        }
    }

    private var logoSize: CGFloat {
        let baseSize: CGFloat
        if isLargePresentation {
            baseSize = 34
        } else {
            switch layoutStyle {
            case .standard:
                baseSize = 22
            case .compactFixture:
                baseSize = 24
            }
        }
        return baseSize * teamLogoScale
    }

    private var cardPadding: CGFloat {
        if isLargePresentation {
            return 16
        }
        switch layoutStyle {
        case .standard:
            return 12
        case .compactFixture:
            return 8
        }
    }

    private var cardCornerRadius: CGFloat {
        isLargePresentation ? 18 : 14
    }

    private var compactFixtureCenterContent: some View {
        scoreAndStatusRow
            .fixedSize(horizontal: true, vertical: false)
    }

    var compactWatchabilityIndex: MatchWatchabilityIndex? {
        // Compact ratings accompany the broadcast row and share its lifecycle.
        guard showWatchabilityRating, Self.shouldShowCompactBroadcastLogo(for: match) else { return nil }
        return match.watchabilityIndex
    }

    @ViewBuilder
    private var compactFixtureSecondRow: some View {
        if compactPrimaryBroadcastChannel != nil || compactWatchabilityIndex != nil {
            ZStack(alignment: .trailing) {
                Group {
                    if let channel = compactPrimaryBroadcastChannel {
                        if let logo = compactPrimaryBroadcastLogo {
                            Image(uiImage: logo)
                                .resizable()
                                .scaledToFit()
                                .frame(height: dynamicTypeSize.isAccessibilitySize ? 32 : 24)
                                .scaleEffect(0.8)
                                .accessibilityLabel("Watch on \(channel.name)")
                        } else {
                            compactBroadcastLabel(channel)
                        }
                    }
                }
                // Reserve equal space on both sides so stars never shift the TV logo.
                .padding(.horizontal, compactWatchabilityIndex == nil ? 0 : 64)
                .frame(maxWidth: .infinity, minHeight: 24)

                if let index = compactWatchabilityIndex {
                    WatchabilityRatingView(index: index, showsLabel: false)
                        .font(.system(size: 8, weight: .semibold))
                        .fixedSize()
                }
            }
        }
    }

    private func compactBroadcastLabel(_ channel: TvChannel) -> some View {
        VStack(spacing: 3) {
            Image(systemName: "tv")
                .accessibilityHidden(true)

            Text(channel.name)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Watch on \(channel.name)")
    }

    private var compactPrimaryBroadcastChannel: TvChannel? {
        guard Self.shouldShowCompactBroadcastLogo(for: match) else { return nil }
        guard rowPreferences.showCompactFixtureTvLogo else { return nil }
        return filteredBroadcastChannels.first
    }

    private var filteredBroadcastChannels: [TvChannel] {
        localeFilteredChannels(
            match.tvChannels,
            regionCode: broadcastRegionCode ?? Locale.current.region?.identifier
        )
    }

    private var compactPrimaryBroadcastLogo: UIImage? {
        guard let compactPrimaryBroadcastChannel else { return nil }
        return TvLogoResolver.shared.expandedImage(
            for: compactPrimaryBroadcastChannel.name, isDarkAppearance: colorScheme == .dark
        )
    }

    static func shouldShowCompactBroadcastLogo(for match: Match) -> Bool {
        !match.isFinished && !match.isAbandoned
    }

    private var compactFixtureVerticalSpacing: CGFloat {
        8
    }

    private var compactFixtureHorizontalSpacing: CGFloat {
        12
    }

    private var compactFixtureContentRowSpacing: CGFloat {
        8
    }

    private var hasTeamMatchEvents: Bool {
        !teamEventEntries.isEmpty
    }

    private var teamEventEntries: [MatchTeamEventEntry] {
        MatchTimelineBuilder.mergedTeamTimelineEvents(
            homeGoals: teamEventDetails?.homeGoalScorers ?? match.homeGoalScorers,
            homeAssists: teamEventDetails?.homeAssists ?? match.homeAssists,
            homeRedCards: teamEventDetails?.homeRedCards ?? match.homeRedCards,
            awayGoals: teamEventDetails?.awayGoalScorers ?? match.awayGoalScorers,
            awayAssists: teamEventDetails?.awayAssists ?? match.awayAssists,
            awayRedCards: teamEventDetails?.awayRedCards ?? match.awayRedCards
        )
    }
}

func fantasyParticipationBadgeVisibility(
    for match: Match,
    showFantasyBadge: Bool,
    layoutStyle: MatchRowLayoutStyle,
    rowPreferences: MatchRowPreferences,
    fantasyContext: FantasyMatchRowContext
) -> Bool {
    guard showFantasyBadge,
          !match.isPostponed, !match.isAbandoned,
          rowPreferences.hasFantasyManagerEntry,
          isFantasyBadgeEnabled(
            for: layoutStyle,
            rowPreferences: rowPreferences
          ),
          fantasyContext.isEligibleFixture(match),
          let lookup = fantasyContext.lookup
    else {
        return false
    }

    return lookup.participationCount(in: match) > 0
}

func isFantasyBadgeEnabled(
    for layoutStyle: MatchRowLayoutStyle,
    rowPreferences: MatchRowPreferences
) -> Bool {
    switch layoutStyle {
    case .standard:
        return rowPreferences.showFantasyFixtureLogos
    case .compactFixture:
        return rowPreferences.showCompactFixtureFantasyLogo
    }
}

struct FantasyMatchParticipationBadge: View {
    var diameter: CGFloat = 28
    var iconSize: CGFloat = 14
    var iconScale: CGFloat = 1.10
    var shadowOpacity: Double = 0.18

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.95, green: 0.20, blue: 0.66),
                            Color(red: 1.0, green: 0.29, blue: 0.29)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)

            FantasyLionIconView(size: iconSize, scale: iconScale)
                .foregroundStyle(.white)
        }
            .frame(width: diameter, height: diameter)
            .shadow(color: Color.red.opacity(shadowOpacity), radius: 3, x: 0, y: 1)
            .accessibilityLabel("Fantasy players involved")
    }
}

struct FantasyMatchContributionDisplay: Identifiable, Hashable {
    enum PointsDisplay: Hashable {
        case actual(Int)
        case expected(Int)

        var value: Int {
            switch self {
            case .actual(let value), .expected(let value):
                return value
            }
        }

        var text: String {
            switch self {
            case .actual(let value):
                return "\(value)"
            case .expected(let value):
                return "xP: \(value)"
            }
        }

        var accessibilityText: String {
            switch self {
            case .actual(let value):
                return "\(value) points"
            case .expected(let value):
                return "expected \(value) points"
            }
        }
    }

    let elementID: Int
    let displayName: String
    let pointsDisplay: PointsDisplay
    let teamOrder: Int
    let pickPosition: Int
    let isRealMatchSubstitute: Bool

    var isStarter: Bool {
        pickPosition <= 11
    }

    var id: Int {
        elementID
    }
}

private struct FantasyMatchContributionStrip: View {
    let contributions: [FantasyMatchContributionDisplay]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(contributions) { contribution in
                    FantasyMatchContributionChip(contribution: contribution)
                }
            }
            .padding(.vertical, 1)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct FantasyMatchContributionChip: View {
    let contribution: FantasyMatchContributionDisplay

    private var textOpacity: Double {
        contribution.isStarter ? 1.0 : 0.6
    }

    private var pillOpacity: Double {
        contribution.isStarter ? 0.92 : 0.55
    }

    var body: some View {
        HStack(spacing: 5) {
            Text(contribution.displayName)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .opacity(textOpacity)
                .lineLimit(1)

            if contribution.isRealMatchSubstitute {
                MatchLineupFantasySubstituteWarningIcon()
                    .opacity(textOpacity)
            }

            if !contribution.isStarter {
                Text("(bench)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(0.5)
            }

            Text(contribution.pointsDisplay.text)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(fantasyPointsHeatmapColor(contribution.pointsDisplay.value).opacity(pillOpacity))
                )
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(
            contribution.isStarter
                ? contributionAccessibilityLabel(role: "starter")
                : contributionAccessibilityLabel(role: "bench")
        )
    }

    private func contributionAccessibilityLabel(role: String) -> String {
        if contribution.isRealMatchSubstitute {
            return "\(contribution.displayName), listed as substitute in real match, \(role), \(contribution.pointsDisplay.accessibilityText)"
        }
        return "\(contribution.displayName), \(role), \(contribution.pointsDisplay.accessibilityText)"
    }
}


private enum MatchTeamSide {
    case home
    case away

    var sortOrder: Int {
        switch self {
        case .home: return 0
        case .away: return 1
        }
    }
}

private struct MatchTeamEventEntry {
    let side: MatchTeamSide
    let event: MatchTeamTimelineEvent
}

private struct MatchTeamEventListView: View {
    let entries: [MatchTeamEventEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                MatchTeamEventLineView(entry: entry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MatchTeamEventLineView: View {
    let entry: MatchTeamEventEntry

    var body: some View {
        HStack(spacing: 4) {
            if entry.side == .home {
                MatchEventIconView(kind: entry.event.kind)
                Text(entry.event.displayMinute)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Text(entry.event.homePlayerAssistText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                Text(entry.event.awayPlayerAssistText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(entry.event.displayMinute)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                MatchEventIconView(kind: entry.event.kind)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MatchEventIconView: View {
    let kind: MatchEventKind

    var body: some View {
        Group {
            switch kind {
            case .goal:
                Text("⚽️")
            case .redCard:
                Text("🟥")
            case .ownGoal:
                ZStack {
                    Text("⚽️")
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(.red)
                        .shadow(color: .black.opacity(0.45), radius: 0.5, x: 0, y: 0)
                }
            case .disallowedGoal:
                ZStack {
                    Text("⚽️")
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 16, height: 1.8)
                        .rotationEffect(.degrees(-28))
                        .shadow(color: .black.opacity(0.35), radius: 0.4, x: 0, y: 0)
                }
            }
        }
        .font(.caption2)
        .frame(width: 18, height: 18, alignment: .center)
    }
}

private enum MatchEventKind: Equatable {
    case goal
    case ownGoal
    case redCard
    case disallowedGoal
}

private struct ParsedMinute {
    let base: Int
    let extra: Int
    let display: String
    let isPenalty: Bool

    var lookupKey: String {
        extra > 0 ? "\(base)+\(extra)" : "\(base)"
    }
}

private struct MatchAssistLookup {
    let exact: [String: String]
    let base: [Int: String]

    func name(for minute: ParsedMinute) -> String? {
        if let exactName = exact[minute.lookupKey] {
            return exactName
        }
        return base[minute.base]
    }
}

private struct MatchTeamTimelineEvent {
    let kind: MatchEventKind
    let displayMinute: String
    let playerName: String
    let assistName: String?
    let minute: ParsedMinute
    let sequence: Int

    var awayPlayerAssistText: String {
        if kind == .ownGoal {
            return "\(playerName) (OG)"
        }
        if kind == .disallowedGoal {
            var result = "Goal disallowed for \(playerName)"
            if minute.isPenalty {
                result += " (pen)"
            } else if let assistName, !assistName.isEmpty {
                result += " (\(assistName))"
            }
            return result
        }
        guard kind == .goal else {
            return playerName
        }

        var result = playerName
        if minute.isPenalty {
            result += " (pen)"
        } else if let assistName, !assistName.isEmpty {
            result += " (\(assistName))"
        }
        return result
    }

    var homePlayerAssistText: String {
        awayPlayerAssistText
    }
}

private enum MatchMinuteParser {
    static let regex = try! NSRegularExpression(pattern: "(\\d{1,3})(?:\\s*'\\s*)?(?:\\+\\s*(\\d{1,2}))?")
}

private enum MatchTimelineBuilder {
    static func mergedTeamTimelineEvents(
        homeGoals: [MatchGoalScorer],
        homeAssists: [MatchAssistProvider],
        homeRedCards: [MatchRedCardEvent],
        awayGoals: [MatchGoalScorer],
        awayAssists: [MatchAssistProvider],
        awayRedCards: [MatchRedCardEvent]
    ) -> [MatchTeamEventEntry] {
        let homeEvents = teamTimelineEvents(
            goals: homeGoals,
            assists: homeAssists,
            redCards: homeRedCards
        ).filter { $0.kind != .disallowedGoal }
            .map { MatchTeamEventEntry(side: $0.kind == .ownGoal ? .away : .home, event: $0) }

        let awayEvents = teamTimelineEvents(
            goals: awayGoals,
            assists: awayAssists,
            redCards: awayRedCards
        ).filter { $0.kind != .disallowedGoal }
            .map { MatchTeamEventEntry(side: $0.kind == .ownGoal ? .home : .away, event: $0) }

        return (homeEvents + awayEvents).sorted { lhs, rhs in
            if lhs.event.minute.base != rhs.event.minute.base {
                return lhs.event.minute.base < rhs.event.minute.base
            }
            if lhs.event.minute.extra != rhs.event.minute.extra {
                return lhs.event.minute.extra < rhs.event.minute.extra
            }
            if lhs.event.sequence != rhs.event.sequence {
                return lhs.event.sequence < rhs.event.sequence
            }
            return lhs.side.sortOrder < rhs.side.sortOrder
        }
    }

    static func teamTimelineEvents(
        goals: [MatchGoalScorer],
        assists: [MatchAssistProvider],
        redCards: [MatchRedCardEvent]
    ) -> [MatchTeamTimelineEvent] {
        let assistLookup = buildAssistLookup(assists)
        var events: [MatchTeamTimelineEvent] = []
        var sequence = 0

        for scorer in goals {
            let playerName = displayName(from: scorer.player)
            guard !playerName.isEmpty else { continue }

            for rawMinute in scorer.goalTimes {
                guard let minute = parseMinute(rawMinute) else { continue }
                events.append(
                    MatchTeamTimelineEvent(
                        kind: .goal,
                        displayMinute: minute.display,
                        playerName: playerName,
                        assistName: assistLookup.name(for: minute),
                        minute: minute,
                        sequence: sequence
                    )
                )
                sequence += 1
            }

            for rawMinute in scorer.ownGoalTimes {
                guard let minute = parseMinute(rawMinute) else { continue }
                events.append(
                    MatchTeamTimelineEvent(
                        kind: .ownGoal,
                        displayMinute: minute.display,
                        playerName: playerName,
                        assistName: nil,
                        minute: minute,
                        sequence: sequence
                    )
                )
                sequence += 1
            }

            for rawMinute in scorer.disallowedGoalTimes {
                guard let minute = parseMinute(rawMinute) else { continue }
                events.append(
                    MatchTeamTimelineEvent(
                        kind: .disallowedGoal,
                        displayMinute: minute.display,
                        playerName: playerName,
                        assistName: assistLookup.name(for: minute),
                        minute: minute,
                        sequence: sequence
                    )
                )
                sequence += 1
            }
        }

        for redCard in redCards {
            let playerName = displayName(from: redCard.player)
            guard !playerName.isEmpty else { continue }

            for rawMinute in redCard.redCardTimes {
                guard let minute = parseMinute(rawMinute) else { continue }
                events.append(
                    MatchTeamTimelineEvent(
                        kind: .redCard,
                        displayMinute: minute.display,
                        playerName: playerName,
                        assistName: nil,
                        minute: minute,
                        sequence: sequence
                    )
                )
                sequence += 1
            }
        }

        return events.sorted { lhs, rhs in
            if lhs.minute.base != rhs.minute.base {
                return lhs.minute.base < rhs.minute.base
            }
            if lhs.minute.extra != rhs.minute.extra {
                return lhs.minute.extra < rhs.minute.extra
            }
            return lhs.sequence < rhs.sequence
        }
    }

    private static func buildAssistLookup(_ assists: [MatchAssistProvider]) -> MatchAssistLookup {
        var exact: [String: String] = [:]
        var base: [Int: String] = [:]
        var conflictingBaseMinutes = Set<Int>()

        for assist in assists {
            let assisterName = displayName(from: assist.player)
            guard !assisterName.isEmpty else { continue }

            for rawMinute in assist.assistTimes {
                guard let minute = parseMinute(rawMinute) else { continue }
                exact[minute.lookupKey] = assisterName

                if let existing = base[minute.base], existing != assisterName {
                    conflictingBaseMinutes.insert(minute.base)
                    base.removeValue(forKey: minute.base)
                } else if !conflictingBaseMinutes.contains(minute.base) {
                    base[minute.base] = assisterName
                }
            }
        }

        return MatchAssistLookup(exact: exact, base: base)
    }

    private static func parseMinute(_ rawValue: String) -> ParsedMinute? {
        let normalized = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "'", with: "'")
            .replacingOccurrences(of: "′", with: "'")
        guard !normalized.isEmpty else { return nil }

        let isPenalty = normalized.lowercased().contains("pen")

        let nsRange = NSRange(normalized.startIndex..., in: normalized)
        guard let match = MatchMinuteParser.regex.firstMatch(in: normalized, options: [], range: nsRange) else {
            return nil
        }

        guard let baseRange = Range(match.range(at: 1), in: normalized),
              let base = Int(normalized[baseRange])
        else {
            return nil
        }

        var extra = 0
        if let extraRange = Range(match.range(at: 2), in: normalized),
           let parsedExtra = Int(normalized[extraRange]) {
            extra = parsedExtra
        }

        let display = extra > 0 ? "\(base)+\(extra)'" : "\(base)'"
        return ParsedMinute(base: base, extra: extra, display: display, isPenalty: isPenalty)
    }

    private static func displayName(from rawName: String) -> String {
        abbreviatePlayerName(rawName.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func abbreviatePlayerName(_ fullName: String) -> String {
        let components = fullName.split(separator: " ").map(String.init)
        guard components.count > 1 else { return fullName }

        let abbreviated = components.dropLast().map { component in
            guard let firstChar = component.first else { return "" }
            return "\(firstChar)."
        }

        let lastName = components.last ?? ""
        return (abbreviated + [lastName]).joined(separator: " ")
    }
}


extension Color {
    /// Shared "live / in-progress" green, matched to the website's `--live` token.
    static let liveMatch = Color(red: 0.32, green: 0.82, blue: 0.51)
    /// High-contrast red reserved for live match-status pills.
    static let inPlayStatus = Color(red: 0.89, green: 0.024, blue: 0.239)
    /// Green used for completed match-status pills.
    static let finishedMatchStatus = liveMatch
    /// Gold used to highlight Final-round fixtures (e.g. World Cup Final).
    static let finalMatch = Color(red: 0.85, green: 0.68, blue: 0.21)
}

/// Card background + border for a match row. In-progress matches get an elegant
/// green glow (border + soft outer glow + faint inner tint); Final-round matches
/// get the same treatment in gold, static when not live; everything else stays plain.
private struct MatchCardChrome: ViewModifier {
    let cornerRadius: CGFloat
    let isLive: Bool
    var isFinal: Bool = false
    var isEmbedded = false

    private var tintColor: Color {
        isLive ? .liveMatch : .finalMatch
    }

    private var showsHighlight: Bool {
        isLive || isFinal
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEmbedded {
            content
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(showsHighlight ? tintColor.opacity(0.08) : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(borderColor, lineWidth: showsHighlight ? 1.5 : 1)
                )
                .shadow(
                    color: showsHighlight ? tintColor.opacity(0.30) : .clear,
                    radius: showsHighlight ? 9 : 0,
                    y: showsHighlight ? 1 : 0
                )
        }
    }

    private var borderColor: Color {
        if showsHighlight {
            return tintColor.opacity(0.85)
        }
        return .clear
    }
}

struct KickoffUpdateView: View {
    let update: KickoffUpdate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let revised = update.revised {
                Text("Revised kick-off · \(revised.formatted(date: .abbreviated, time: .shortened))")
                    .font(.subheadline.bold())
                if let source = update.timeSource { sourceLink(source) }
            }
            if let reason = update.reason {
                Text(verbatim: reason).font(.subheadline)
            }
            sourceLink(update.attribution)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func sourceLink(_ source: KickoffSource) -> some View {
        if let url = source.sourceURL {
            Link(destination: url) {
                Label {
                    Text(verbatim: source.source + (source.published.map {
                        " · " + (source.observed == true ? "Checked " : "") + $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? ""))
                    .underline()
                } icon: {
                    Image(systemName: "arrow.up.right.square")
                }
                .font(.footnote)
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the source report")
        }
    }
}

struct LivePulseBorder<Border: InsettableShape>: View {
    let shape: Border
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let red = Color(red: 1, green: 0.08, blue: 0.2)

    var body: some View {
        if reduceMotion {
            shape.strokeBorder(red, lineWidth: 2)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
                let phase = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4
                let glow = Color.white.opacity(0.82 + 0.18 * cos(phase * 4 * .pi))
                shape.strokeBorder(AngularGradient(stops: [
                    .init(color: red, location: 0), .init(color: glow, location: 0.1),
                    .init(color: red, location: 0.2), .init(color: red, location: 1)
                ], center: .center, angle: .degrees(360 * phase)), lineWidth: 2)
            }
        }
    }
}

struct MatchTimeStatusView: View {
    let text: String
    let isLive: Bool
    var isLargePresentation: Bool = false
    var accessibilityText: String? = nil

    private var isWaiting: Bool { ["Postp", "Postponed", "Delayed"].contains(text) }

    private var showsBadge: Bool {
        isLive || isFinished || isWaiting
    }

    private var isFinished: Bool {
        !isLive && MatchStatusFormatter.isFinished(text)
    }

    private var isActivelyPlaying: Bool {
        isLive && MatchStatusFormatter.isActivelyPlaying(text)
    }

    private var tintColor: Color {
        isWaiting ? Color(red: 1, green: 0.76, blue: 0.34) : isLive ? .inPlayStatus : .finishedMatchStatus
    }

    var body: some View {
        HStack(spacing: isLive ? 5 : 0) {
            if isLive {
                Circle()
                    .fill(Color.white)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }

            Text(text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.9)
        }
            .font(statusFont)
            .fontWeight(isLive ? .bold : showsBadge ? .semibold : .regular)
            .foregroundStyle(isLive ? Color.white : showsBadge ? tintColor : Color.secondary)
            .padding(.horizontal, showsBadge ? 8 : 0)
            .padding(.vertical, showsBadge ? 5 : 0)
            .frame(minWidth: showsBadge ? 28 : nil)
            .background {
                if isLive {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tintColor)
                } else if isFinished || isWaiting {
                    // The dark backing keeps the translucent green legible over stadium photos.
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(white: 0.08))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tintColor.opacity(0.14))
                }
            }
            .overlay {
                if isActivelyPlaying {
                    LivePulseBorder(shape: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .allowsHitTesting(false)
                } else if isFinished || isWaiting {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(tintColor.opacity(0.95), lineWidth: 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: accessibilityText ?? accessibilityStatusText))
    }

    private var statusFont: Font {
        isLargePresentation ? .subheadline : .caption
    }

    private var accessibilityStatusText: String {
        guard isLive else { return text }
        let elapsedTime = text.hasSuffix("'") ? "\(text.dropLast()) minutes" : text
        return "Live, \(elapsedTime)"
    }
}


struct MatchLineupFantasySubstituteWarningIcon: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.19))
            .accessibilityLabel("Fantasy player listed as substitute")
            .accessibilityHint("This player is on the bench in the real match lineup")
    }
}


// MARK: - FantasyMatchRowContext

/// A stable, Equatable snapshot of the fantasy state needed to render a MatchRow.
/// Built once in FantasyViewModel when its underlying data changes, then passed as a
/// value parameter to MatchRow so rows only re-render when the fantasy data actually changes.
struct FantasyMatchRowContext: Equatable {
    let lookup: FantasySquadMembershipLookup?
    /// Normalised team name keys for every EPL team from the bootstrap, used to
    /// determine whether a match is an eligible fantasy fixture without accessing FantasyViewModel.
    let eligibleLeagueTeamKeys: Set<String>
    /// Monotonically-increasing version bumped whenever the underlying data changes.
    /// Used as the Equatable key so SwiftUI can skip re-rendering rows whose context
    /// is unchanged even if FantasyViewModel publishes unrelated state (isLoading, etc.).
    private let version: Int

    static func == (lhs: FantasyMatchRowContext, rhs: FantasyMatchRowContext) -> Bool {
        lhs.version == rhs.version
    }

    static let empty = FantasyMatchRowContext(lookup: nil, eligibleLeagueTeamKeys: [], version: 0)

    init(lookup: FantasySquadMembershipLookup?, eligibleLeagueTeamKeys: Set<String>, version: Int) {
        self.lookup = lookup
        self.eligibleLeagueTeamKeys = eligibleLeagueTeamKeys
        self.version = version
    }

    func isEligibleFixture(_ match: Match) -> Bool {
        guard match.league.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("Premier League") == .orderedSame
        else { return false }
        guard !eligibleLeagueTeamKeys.isEmpty else { return true }
        let homeKeys = fantasyTeamLookupKeys(match.homeTeam)
        let awayKeys = fantasyTeamLookupKeys(match.awayTeam)
        return !homeKeys.isDisjoint(with: eligibleLeagueTeamKeys) &&
               !awayKeys.isDisjoint(with: eligibleLeagueTeamKeys)
    }
}

// MARK: - FantasySquadMembershipLookup

struct FantasySquadMembershipLookup {
    private struct SquadPlayerSummary {
        let elementID: Int
        let displayName: String
        let fullName: String
        let pickPosition: Int
    }

    private let memberKeys: Set<String>
    private let teamCounts: [String: Int]
    private let fixtureScoresByTeam: [String: Int]
    private let fixturePointsByKey: [String: Int]
    private let fixturePointsByElementID: [Int: Int]
    private let expectedPointsByElementID: [Int: Int]
    private let playersByTeam: [String: [SquadPlayerSummary]]

    var hasExpectedPoints: Bool { !expectedPointsByElementID.isEmpty }

    init?(squad: FantasySquadDisplayData?, expectedPointsByElementID: [Int: Int] = [:]) {
        guard let squad else { return nil }

        var keys = Set<String>()
        var counts: [String: Int] = [:]
        var fixtureScores: [String: Int] = [:]
        var fixturePoints: [String: Int] = [:]
        var fixturePointsByElementID: [Int: Int] = [:]
        var playersByTeam: [String: [SquadPlayerSummary]] = [:]
        for player in squad.allPlayers {
            let teamKey = Self.normalizeTeamName(player.teamName)
            counts[teamKey, default: 0] += 1
            fixtureScores[teamKey, default: 0] += player.rawPoints
            fixturePointsByElementID[player.elementID] = player.rawPoints
            playersByTeam[teamKey, default: []].append(
                SquadPlayerSummary(
                    elementID: player.elementID,
                    displayName: player.displayName,
                    fullName: player.fullName,
                    pickPosition: player.pickPosition
                )
            )
            for nameVariant in Self.nameVariants(
                fullName: player.fullName,
                displayName: player.displayName
            ) {
                let key = "\(teamKey)|\(nameVariant)"
                keys.insert(key)
                fixturePoints[key] = player.rawPoints
            }
        }
        memberKeys = keys
        teamCounts = counts
        fixtureScoresByTeam = fixtureScores
        fixturePointsByKey = fixturePoints
        self.fixturePointsByElementID = fixturePointsByElementID
        self.expectedPointsByElementID = expectedPointsByElementID
        self.playersByTeam = playersByTeam
    }

    func contains(player: MatchLineupPlayer, teamName: String) -> Bool {
        let teamKeys = fantasyTeamLookupKeys(teamName)
        let candidateKeys = Self.nameVariants(
            fullName: player.name,
            displayName: condensedLineupPlayerName(player.name)
        )
        return matchingMemberKeys(teamKeys: teamKeys, nameKeys: candidateKeys).isEmpty == false
    }

    func participationCount(in match: Match) -> Int {
        let homeCount = fantasyTeamLookupKeys(match.homeTeam).reduce(0) { partialResult, teamKey in
            partialResult + teamCounts[teamKey, default: 0]
        }
        let awayCount = fantasyTeamLookupKeys(match.awayTeam).reduce(0) { partialResult, teamKey in
            partialResult + teamCounts[teamKey, default: 0]
        }
        return homeCount + awayCount
    }

    func effectiveScore(in match: Match) -> Int {
        let homeScore = effectiveScore(for: match.homeTeam)
        let awayScore = effectiveScore(for: match.awayTeam)
        return homeScore + awayScore
    }

    func points(for player: MatchLineupPlayer, teamName: String) -> Int? {
        let candidateKeys = Self.nameVariants(
            fullName: player.name,
            displayName: condensedLineupPlayerName(player.name)
        )
        let memberKeys = matchingMemberKeys(
            teamKeys: fantasyTeamLookupKeys(teamName),
            nameKeys: candidateKeys
        )

        guard !memberKeys.isEmpty else {
            return nil
        }

        return memberKeys.compactMap { fixturePointsByKey[$0] }.max() ?? 0
    }

    func involvedPlayers(
        in match: Match,
        preferExpectedPoints: Bool = false
    ) -> [FantasyMatchContributionDisplay] {
        var output: [FantasyMatchContributionDisplay] = []
        var seenElementIDs = Set<Int>()
        let substituteMemberKeys = self.substituteMemberKeys(in: match)

        appendPlayers(
            for: match.homeTeam,
            teamOrder: 0,
            preferExpectedPoints: preferExpectedPoints,
            substituteMemberKeys: substituteMemberKeys,
            output: &output,
            seenElementIDs: &seenElementIDs
        )
        appendPlayers(
            for: match.awayTeam,
            teamOrder: 1,
            preferExpectedPoints: preferExpectedPoints,
            substituteMemberKeys: substituteMemberKeys,
            output: &output,
            seenElementIDs: &seenElementIDs
        )

        return output.sorted { lhs, rhs in
            if lhs.pointsDisplay.value != rhs.pointsDisplay.value {
                return lhs.pointsDisplay.value > rhs.pointsDisplay.value
            }
            if lhs.teamOrder != rhs.teamOrder {
                return lhs.teamOrder < rhs.teamOrder
            }
            if lhs.pickPosition != rhs.pickPosition {
                return lhs.pickPosition < rhs.pickPosition
            }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    private func appendPlayers(
        for teamName: String,
        teamOrder: Int,
        preferExpectedPoints: Bool,
        substituteMemberKeys: Set<String>,
        output: inout [FantasyMatchContributionDisplay],
        seenElementIDs: inout Set<Int>
    ) {
        for teamKey in fantasyTeamLookupKeys(teamName) {
            for player in playersByTeam[teamKey] ?? [] {
                guard seenElementIDs.insert(player.elementID).inserted else { continue }
                let playerMemberKeys = matchingMemberKeys(
                    teamKeys: fantasyTeamLookupKeys(teamName),
                    nameKeys: Self.nameVariants(
                        fullName: player.fullName,
                        displayName: player.displayName
                    )
                )
                let pointsDisplay: FantasyMatchContributionDisplay.PointsDisplay = {
                    if preferExpectedPoints {
                        return .expected(expectedPointsByElementID[player.elementID] ?? 0)
                    }
                    return .actual(fixturePointsByElementID[player.elementID] ?? 0)
                }()
                output.append(
                    FantasyMatchContributionDisplay(
                        elementID: player.elementID,
                        displayName: player.displayName,
                        pointsDisplay: pointsDisplay,
                        teamOrder: teamOrder,
                        pickPosition: player.pickPosition,
                        isRealMatchSubstitute: playerMemberKeys.contains(where: substituteMemberKeys.contains)
                    )
                )
            }
        }
    }

    private func effectiveScore(for teamName: String) -> Int {
        fantasyTeamLookupKeys(teamName).reduce(0) { partialResult, teamKey in
            partialResult + fixtureScoresByTeam[teamKey, default: 0]
        }
    }

    private static func nameVariants(fullName: String, displayName: String) -> Set<String> {
        var variants = Set<String>()
        for candidate in [
            fullName,
            displayName,
            condensedLineupPlayerName(fullName),
            condensedLineupPlayerName(displayName)
        ] {
            let normalized = normalizeName(candidate)
            if !normalized.isEmpty {
                variants.insert(normalized)
            }
        }
        return variants
    }

    private static func normalizeTeamName(_ value: String) -> String {
        normalizeName(TeamIdentityStore.shared.canonicalName(for: value))
    }

    private func matchingMemberKeys(teamKeys: Set<String>, nameKeys: Set<String>) -> [String] {
        teamKeys.flatMap { teamKey in
            nameKeys.map { "\(teamKey)|\($0)" }
        }
        .filter { memberKeys.contains($0) }
    }

    private func substituteMemberKeys(in match: Match) -> Set<String> {
        var keys = Set<String>()

        func append(lineup: MatchTeamLineup?, fallbackTeamName: String) {
            guard let lineup else { return }
            let teamKeys = fantasyTeamLookupKeys(lineup.team ?? fallbackTeamName)
            for player in lineup.substitutes {
                let nameKeys = Self.nameVariants(
                    fullName: player.name,
                    displayName: condensedLineupPlayerName(player.name)
                )
                for teamKey in teamKeys {
                    for nameKey in nameKeys {
                        keys.insert("\(teamKey)|\(nameKey)")
                    }
                }
            }
        }

        append(lineup: match.teamLineups?.home, fallbackTeamName: match.homeTeam)
        append(lineup: match.teamLineups?.away, fallbackTeamName: match.awayTeam)

        return keys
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
}

func fantasyPointsHeatmapColor(_ points: Int) -> Color {
    switch points {
    case ..<1:
        return Color(red: 0.78, green: 0.16, blue: 0.14)
    case 1...2:
        return Color(red: 0.91, green: 0.37, blue: 0.15)
    case 3...4:
        return Color(red: 0.95, green: 0.68, blue: 0.16)
    case 5...7:
        return Color(red: 0.29, green: 0.71, blue: 0.27)
    default:
        return Color.green
    }
}

func fantasyTeamLookupKeys(_ value: String) -> Set<String> {
    let cacheKey = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() as NSString
    if let cached = FantasyTeamLookupKeyCache.cache.object(forKey: cacheKey) {
        return Set(cached.allObjects.compactMap { $0 as? String })
    }

    let clubAdornments: Set<String> = ["afc", "cf", "fc"]
    let candidates = [value] + TeamIdentityStore.shared.names(for: value) + BundledTeamIdentityCatalog.shared.names(for: value)
    let resolved = candidates.reduce(into: Set<String>()) { keys, candidate in
        let normalized = normalizeFantasyLookupName(candidate)
        guard !normalized.isEmpty else { return }
        keys.insert(normalized)

        var components = normalized.split(separator: " ").map(String.init)
        while components.count > 1, let first = components.first, clubAdornments.contains(first) {
            components.removeFirst()
        }
        while components.count > 1, let last = components.last, clubAdornments.contains(last) {
            components.removeLast()
        }
        keys.insert(components.joined(separator: " "))
    }
    FantasyTeamLookupKeyCache.cache.setObject(resolved as NSSet, forKey: cacheKey)
    return resolved
}

private enum FantasyTeamLookupKeyCache {
    static let cache: NSCache<NSString, NSSet> = {
        let cache = NSCache<NSString, NSSet>()
        cache.countLimit = 256
        return cache
    }()
}

private func normalizeFantasyLookupName(_ value: String) -> String {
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

func condensedLineupPlayerName(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return trimmed }

    let hasCaptainSuffix = trimmed.range(of: "(c)", options: .caseInsensitive) != nil
    let baseName = trimmed.replacingOccurrences(of: "(c)", with: "", options: .caseInsensitive)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = baseName.split(separator: " ").map(String.init)
    guard let last = parts.last else {
        return trimmed
    }
    let particles = Set([
        "al", "bin", "bint", "da", "de", "del", "della", "den", "der", "di", "dos", "du",
        "el", "la", "le", "st", "ten", "ter", "van", "von"
    ])

    var surnameParts = [last]
    var index = parts.count - 2
    while index >= 0 {
        let candidate = parts[index].lowercased().trimmingCharacters(in: .punctuationCharacters)
        if particles.contains(candidate) {
            surnameParts.insert(parts[index], at: 0)
            index -= 1
            continue
        }
        break
    }

    let condensed = surnameParts.joined(separator: " ")
    return hasCaptainSuffix ? "\(condensed) (c)" : condensed
}

func lineupPlayerMarkerLabel(name: String, fantasyPoints: Int?) -> String {
    if let fantasyPoints {
        return "\(fantasyPoints)"
    }
    return lineupPlayerInitials(name)
}

func shouldShowFantasySubstituteWarning(fantasyPoints: Int?) -> Bool {
    fantasyPoints != nil
}

func lineupPlayerInitials(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "?" }

    let baseName = trimmed
        .replacingOccurrences(of: "(c)", with: "", options: .caseInsensitive)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = baseName
        .split(whereSeparator: { $0.isWhitespace })
        .map(String.init)

    guard let firstPart = parts.first else { return "?" }

    let surname = condensedLineupPlayerName(baseName)
        .replacingOccurrences(of: "(c)", with: "", options: .caseInsensitive)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let particles = Set([
        "al", "bin", "bint", "da", "de", "del", "della", "den", "der", "di", "dos", "du",
        "el", "la", "le", "st", "ten", "ter", "van", "von"
    ])

    let firstInitial = lineupInitialFragment(from: firstPart, lowercaseParticles: false, particles: particles)
    guard parts.count > 1 else {
        return firstInitial.isEmpty ? "?" : firstInitial
    }
    let surnameInitials = surname
        .split(whereSeparator: { $0.isWhitespace })
        .map(String.init)
        .map { lineupInitialFragment(from: $0, lowercaseParticles: true, particles: particles) }
        .joined()

    let initials = firstInitial + surnameInitials
    if initials.isEmpty {
        return "?"
    }
    return initials
}

private func lineupInitialFragment(from value: String, lowercaseParticles: Bool, particles: Set<String>) -> String {
    let cleaned = value.trimmingCharacters(in: .punctuationCharacters)
    guard !cleaned.isEmpty else { return "" }

    let segments = cleaned
        .split(whereSeparator: { $0 == "-" || $0 == "‑" || $0 == "–" || $0 == "—" })
        .map(String.init)

    return segments.map { segment in
        let normalized = segment.trimmingCharacters(in: .punctuationCharacters)
        guard let first = normalized.first else { return "" }
        if lowercaseParticles && particles.contains(normalized.lowercased()) {
            return String(first).lowercased()
        }
        return String(first).uppercased()
    }
    .joined()
}



nonisolated func localeFilteredChannels(
    _ channels: [TvChannel],
    regionCode: String? = Locale.current.region?.identifier
) -> [TvChannel] {
    let local = regionCode.map { code in channels.filter { broadcastCountryCode(for: $0) == code } } ?? []
    return local.isEmpty ? [] : local
}

private nonisolated func broadcastCountryCode(for channel: TvChannel) -> String? {
    if let countryCode = channel.countryCode {
        return countryCode
    }
    if channel.name.localizedCaseInsensitiveContains("bbc") ||
        channel.name.localizedCaseInsensitiveContains("itv") {
        return "GB"
    }
    return nil
}

private struct TvLogoRow: View {
    let channels: [TvChannel]

    var body: some View {
        let images = TvLogoResolver.shared.images(for: channels.map(\.name))
        if images.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: 6) {
                ForEach(images.indices, id: \.self) { index in
                    Image(uiImage: images[index])
                        .resizable()
                        .scaledToFit()
                        .frame(height: 16)
                }
            }
        }
    }
}

private struct MatchRowFormBadge: View {
    let result: String

    private var normalizedResult: String {
        String(result.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().prefix(1))
    }

    private var color: Color {
        switch normalizedResult {
        case "W": return .green
        case "D": return .gray
        case "L": return .red
        default: return .secondary
        }
    }

    var body: some View {
        Text(normalizedResult.isEmpty ? "–" : normalizedResult)
            .font(.system(size: 8, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 13, height: 13)
            .background(color, in: Circle())
    }
}

private struct TeamLogo: View {
    let name: String
    var teamId: String? = nil
    var alternateNames: [String] = []
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let image = LogoResolver.shared.image(for: name, teamId: teamId, alternateNames: alternateNames) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "shield")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityHidden(true)
    }
}


#Preview {
    MatchRow(match: Match(date: "2026-02-11", time: "19:45", homeTeam: "Arsenal", awayTeam: "Chelsea", league: "Premier League", tvChannels: [TvChannel(name: "NBC"), TvChannel(name: "Peacock")]))
        .environmentObject(PreferencesStore())
        .environmentObject(FantasyViewModel())
        .padding()
}
