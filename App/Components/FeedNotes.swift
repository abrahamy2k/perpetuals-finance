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
