import DesignSystem
import SwiftUI
import TradingCore

/// What is wrong with the prices, the same on every screen that depends on them: delayed, or not updating, which always
/// brings Try again. With `lastUpdate` it also says how old the figures are; Home says it under the balance.
struct FeedStatus: View {
    let feed: FeedMode
    var lastUpdate: Date?
    var retry: () -> Void = {}

    var body: some View {
        switch feed {
        case .live:
            EmptyView()
        case .stale:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                line(HomeDelayed.staleBanner + age(now: context.date))
            }
        case .error:
            line(HomeDelayed.errorBanner)
        }
    }

    private func age(now: Date) -> String {
        lastUpdate.map { " " + RelativeTime.lastUpdated($0, now: now) } ?? ""
    }

    private func line(_ text: String) -> some View {
        HStack(spacing: Spacing.s8) {
            Label {
                Text(text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "clock")
            }
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(feed == .error ? "feed.error" : "feed.stale")
            Spacer(minLength: Spacing.s8)
            if feed == .error { TextLink(title: "Try again", identifier: "feed.retry", action: retry) }
        }
        .padding(.horizontal, Spacing.s12)
        .padding(.vertical, Spacing.s8)
        .frame(minHeight: 44)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

/// The line under disabled writes while prices are Stale.
struct WritesPausedLine: View {
    /// On a screen whose banner already says that prices are delayed.
    var isUnderBanner = false

    var body: some View {
        Text(isUnderBanner ? Self.underBanner : "Prices delayed. Trading is paused.")
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("feed.writesPaused")
    }

    static let underBanner = "Trading is paused until prices update."
}

/// Banner / Confirmation: neutral surface, a check, one line, 4 seconds; a tap dismisses it.
struct ConfirmationBannerView: View {
    let text: String
    let dismiss: () -> Void

    /// Rejected and not sent resolutions take the info glyph.
    var isOutcome = false

    var body: some View {
        Button(action: dismiss) {
            Label {
                Text(text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                // Tabler info-circle for an outcome, circle-check for a confirmation.
                TablerIcon(name: isOutcome ? "info-circle" : "circle-check")
            }
            // Figma 1741:3002: a capsule in Body/Default; opaque, as the Reduce Transparency variant 1746:28405.
            .textStyle(.bodyDefault)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgSheet, in: Capsule())
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, Spacing.s16)
        .accessibilityLabel(text)
        .accessibilityHint("Dismisses")
        .accessibilityIdentifier("banner")
        // One announcement per confirmation: this post only; the banner is not a live region.
        .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
}

/// Notice / Inline, Neutral, no glyph (Figma 1737:11786): the second position notice on the ticket and on Review.
struct InlineNotice: View {
    let text: String
    var identifier = "notice"

    var body: some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .accessibilityIdentifier(identifier)
    }
}

/// Banner / Event: a position the system closed while the person was elsewhere, or a limit that reached its price. Held
/// until tapped (opens the position) or swiped away. Liquidated carries the Danger triangle, the only colour.
struct EventBannerView: View {
    @Environment(\.dangerColor) private var dangerColor
    let event: AccountEvent
    /// Nothing over a sheet or a result: there a tap only dismisses it.
    var open: (() -> Void)?
    let dismiss: () -> Void
    /// Over the title of a sheet with no room above it: small enough to leave the figure under the title in sight.
    var isTight = false
    /// VoiceOver says it once, wherever it is told first.
    let isNews: () -> Bool

    var body: some View {
        Button(action: open ?? dismiss) {
            Label {
                Text(event.text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                if event.isLiquidation {
                    TablerIcon(name: "alert-triangle").foregroundStyle(dangerColor)
                } else {
                    TablerIcon(name: event.positionID == nil ? "info-circle" : "circle-check")
                }
            }
            .textStyle(open == nil ? .wideCaption : .bodyDefault)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, isTight ? Spacing.s8 : Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Round at one line, as a capsule, and a card at more.
            .background(Color.bgSheet, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, Spacing.s16)
        .gesture(DragGesture(minimumDistance: 12).onEnded { if abs($0.translation.height) > 24 { dismiss() } })
        .accessibilityLabel(event.text)
        .accessibilityHint(event.positionID == nil || open == nil ? "Dismisses" : "Opens the position")
        .accessibilityAction(named: "Dismiss", dismiss)
        .accessibilityIdentifier("banner.event")
        .onAppear { if isNews() { announce() } }
        // Beyond this it would reach the buttons under it.
        .dynamicTypeSize(...largest)
    }

    private var largest: DynamicTypeSize { isTight ? .accessibility3 : .accessibility5 }

    /// A liquidation is said over what VoiceOver is reading. The others wait, and may be left unsaid.
    private func announce() {
        guard event.isLiquidation else {
            AccessibilityNotification.Announcement(event.text).post()
            return
        }
        var words = AttributedString(event.text)
        words.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(words).post()
    }
}

/// A 16 pt Tabler outline icon from the asset catalog, drawn in the current foreground style.
struct TablerIcon: View {
    let name: String

    var body: some View {
        Image("UI/\(name)")
            .renderingMode(.template)
            .resizable()
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}

/// Banner Kind=Pending: the clock glyph, neutral, first in the layout.
struct PendingBanner: View {
    let text: String

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "clock")
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondaryStrong)
        .padding(Spacing.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pending.banner")
    }
}
