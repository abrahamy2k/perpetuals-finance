import DesignSystem
import SwiftUI
import TradingCore

/// The Prices delayed banner (P1, P2, M1, M2): figures keep their last reading while the feed reconnects.
struct StaleNote: View {
    let lastUpdate: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            NoteLine(
                icon: "clock",
                text: "Prices are delayed. Reconnecting. \(RelativeTime.lastUpdated(lastUpdate, now: context.date))")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("feed.stale")
    }
}

/// Why a button waits for prices: over the buttons of a screen, or in a sheet.
struct WritesPausedLine: View {
    enum Place { case screen, sheet }
    var place = Place.sheet

    static let screen = "Trading is paused until prices update."

    var body: some View {
        Text(place == .screen ? Self.screen : pricesDelayedMessage)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("feed.writesPaused")
    }
}

/// Prices never came: only a new try brings them back.
struct FeedErrorNote: View {
    let retry: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s12) { parts }
            VStack(alignment: .leading, spacing: Spacing.s4) { parts }
        }
        .modifier(NoteGround())
    }

    @ViewBuilder private var parts: some View {
        NoteWords(icon: "wifi-off", text: "Prices are not updating. Check your connection.")
            .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
        TextLink(title: "Try again", identifier: "feed.retry", action: retry).fixedSize()
    }
}

/// A 16 pt icon and a sentence.
struct NoteWords: View {
    let icon: String
    let text: String
    var color = Color.textPrimary

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s8) {
            TablerIcon(name: icon).foregroundStyle(Color.textSecondaryStrong)
            Text(text).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
        }
        .textStyle(.wideCaption)
    }
}

/// A note of its own on a screen.
struct NoteLine: View {
    let icon: String
    let text: String
    var color = Color.textPrimary

    var body: some View {
        NoteWords(icon: icon, text: text, color: color).modifier(NoteGround())
    }
}

/// Notice / Inline, Neutral, no glyph (Figma 1737:11786): the second position notice on T1 and T4.
struct InlineNotice: View {
    let text: String
    var identifier = "notice"

    var body: some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(NoteGround())
            .accessibilityIdentifier(identifier)
    }
}

/// A 16 pt Tabler outline icon from the asset catalog, drawn in the current foreground style.
struct TablerIcon: View {
    let name: String
    var size: CGFloat = 16

    var body: some View {
        Image("UI/\(name)")
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Banner Kind=Pending (design-system.md §18.4): the clock glyph, neutral, first in the layout.
struct PendingBanner: View {
    let text: String

    var body: some View {
        NoteLine(icon: "clock", text: text, color: .textSecondaryStrong)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pending.banner")
    }
}
