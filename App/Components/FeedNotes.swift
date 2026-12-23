import DesignSystem
import SwiftUI
import TradingCore

/// The Prices delayed banner (P1, P2, M1, M2): figures keep their last reading while the feed reconnects.
struct StaleNote: View {
    let lastUpdate: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Label {
                Text("Prices are delayed. Reconnecting. \(RelativeTime.lastUpdated(lastUpdate, now: context.date))")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "clock")
            }
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .padding(Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("feed.stale")
    }
}

/// The line under disabled writes while prices are Stale.
struct WritesPausedLine: View {
    var body: some View {
        Text(pricesDelayedMessage)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("feed.writesPaused")
    }
}

/// The feed never connected: Markets says so and offers Try again.
struct FeedErrorNote: View {
    let retry: () -> Void

    var body: some View {
        VStack(spacing: Spacing.s12) {
            Text("Prices are not updating. Check your connection.")
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            Button("Try again", action: retry)
                .buttonStyle(SecondaryButtonStyle())
                .frame(maxWidth: 200)
                .accessibilityIdentifier("feed.retry")
        }
        .padding(.vertical, Spacing.s24)
        .frame(maxWidth: .infinity)
    }
}

/// Banner / Confirmation: neutral surface, a check, one line, 4 seconds; a tap dismisses it.
struct ConfirmationBannerView: View {
    let text: String
    let dismiss: () -> Void

    /// Rejected and not sent resolutions take the info glyph (Banner Kind=Outcome, flows.md §6 v2.5).
    var isOutcome = false

    var body: some View {
        Button(action: dismiss) {
            Label {
                Text(text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                // Tabler info-circle for an outcome, circle-check for a confirmation (shared/icons/ui).
                TablerIcon(name: isOutcome ? "info-circle" : "circle-check")
            }
            // Figma 1741:3002: a capsule in Body/Default; opaque, as the Reduce Transparency variant 1746:28405.
            .textStyle(.bodyDefault)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised, in: Capsule())
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, Spacing.s16)
        .accessibilityLabel(text)
        .accessibilityHint("Dismisses")
        .accessibilityIdentifier("banner")
        // One announcement per confirmation (flows.md §9 v2.4): this post only; the banner is not a live region.
        .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
}

/// Notice / Inline, Neutral, no glyph (Figma 1737:11786): the second position notice on T1 and T4.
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
    let open: () -> Void
    let dismiss: () -> Void

    private var isLiquidated: Bool {
        if case .away(let away) = event { return away.kind == .liquidated }
        return false
    }

    var body: some View {
        Button(action: open) {
            Label {
                Text(event.text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                if isLiquidated {
                    TablerIcon(name: "alert-triangle").foregroundStyle(dangerColor)
                } else {
                    TablerIcon(name: event.positionID == nil ? "info-circle" : "circle-check")
                }
            }
            .textStyle(.bodyDefault)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised, in: Capsule())
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, Spacing.s16)
        .gesture(DragGesture(minimumDistance: 12).onEnded { if abs($0.translation.height) > 24 { dismiss() } })
        .accessibilityLabel(event.text)
        .accessibilityHint(event.positionID == nil ? "Dismisses" : "Opens the position")
        .accessibilityAction(named: "Dismiss", dismiss)
        .accessibilityIdentifier("banner.event")
        // One announcement per event, at default priority.
        .onAppear { AccessibilityNotification.Announcement(event.text).post() }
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

/// Banner Kind=Pending (design-system.md §18.4): the clock glyph, neutral, first in the layout.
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
