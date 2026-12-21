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

    var body: some View {
        Button(action: dismiss) {
            Label {
                Text(text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "checkmark.circle")
            }
            .textStyle(.wideLabel)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Spacing.s16)
        .accessibilityLabel(text)
        .accessibilityHint("Dismisses")
        .accessibilityIdentifier("banner")
        // One announcement per confirmation (flows.md §9 v2.4): this post only; the banner is not a live region.
        .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
}
