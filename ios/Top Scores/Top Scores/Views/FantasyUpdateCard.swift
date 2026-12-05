import SwiftUI

struct FantasyUpdateCard: View {
    let status: FantasyServiceStatus
    let cached: Bool
    let checking: Bool
    let retry: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let horizontal = cached && !typeSize.isAccessibilitySize
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 15))
        layout {
            ServerFootball(compact: cached)
            VStack(alignment: horizontal ? .leading : .center, spacing: 6) {
                Text(status.title)
                    .font(cached ? .headline : .title2.bold())
                Text(status.detail(cached: cached))
                    .font(cached ? .footnote : .body)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(horizontal ? .leading : .center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: horizontal ? .leading : .center)
            .accessibilityElement(children: .combine)

            Button(checking ? "Checking…" : "Check now", action: retry)
                .font(horizontal ? .footnote.weight(.medium) : .body.weight(.medium))
                .buttonStyle(.bordered)
                .tint(.accentColor)
                .buttonBorderShape(.capsule)
                .frame(minHeight: 44)
                .disabled(checking)
        }
        .padding(cached ? 12 : 22)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.accentColor.opacity(0.12)))
    }
}

private struct ServerFootball: View {
    private static let sheet = UIImage(named: "fpl-updating")
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width: CGFloat = compact ? 67 : 134
        let height: CGFloat = compact ? 47 : 94
        // Only the illustration ticks. The shared sheet has six rows of ten frames.
        TimelineView(.animation(minimumInterval: 0.05, paused: reduceMotion)) { context in
            let frame = reduceMotion ? 0 : Int(context.date.timeIntervalSince1970 * 20) % 60
            if let sheet = Self.sheet {
                Image(uiImage: sheet)
                    .resizable()
                    .frame(width: width * 10, height: height * 6)
                    .offset(x: -CGFloat(frame % 10) * width, y: -CGFloat(frame / 10) * height)
                    .frame(width: width, height: height, alignment: .topLeading)
                    .clipped()
            } else {
                Image(systemName: "soccerball").font(.largeTitle)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack {
        FantasyUpdateCard(status: .updating, cached: false, checking: false) {}
        FantasyUpdateCard(status: .waiting, cached: true, checking: false) {}
    }
}
