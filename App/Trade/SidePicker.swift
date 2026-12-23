import DesignSystem
import SwiftUI
import TradingCore

/// Segmented / Side (design-system.md §18.3): Long or Short at the top of the ticket, built from the
/// Market or Limit control. Normal width, sentence case, the selected word in the brand teal; no direction
/// colour and no glyph, the word carries the side.
struct SidePicker: View {
    let direction: Direction
    let choose: (Direction) -> Void

    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        HStack(spacing: 0) {
            side("Long", .long)
            side("Short", .short)
        }
        .padding(Spacing.s4)
        .frame(minHeight: 40)
        .background(SegmentPaint.track(preferences), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Side")
    }

    private func side(_ title: String, _ value: Direction) -> some View {
        let selected = direction == value
        return Button {
            choose(value)
        } label: {
            Text(title)
                .textStyle(.bodyStrong)
                .foregroundStyle(selected ? Color.brandAccentSoft : Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Capsule().fill(selected ? SegmentPaint.thumb(preferences) : .clear))
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.side.\(title)")
    }
}

/// The track and thumb paints shared by Market or Limit and Long or Short, so the two read as one family;
/// under Reduce Transparency both become opaque (design-system.md §18.9).
enum SegmentPaint {
    static func track(_ preferences: DisplayPreferences) -> Color {
        preferences.reduceTransparency ? .surfaceTintStrongOpaque : .surfaceGlass
    }

    static func thumb(_ preferences: DisplayPreferences) -> Color {
        preferences.reduceTransparency ? .bgRaised : .surfaceGlassStrong
    }
}

/// The note under the figures: an error, an Auto close problem or the Caution and Danger notice.
struct TicketNote: View {
    @Environment(\.dangerColor) private var dangerColor
    let text: String
    let isDanger: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s8) {
            TablerIcon(name: isDanger ? "alert-triangle" : "info-circle")
                .foregroundStyle(isDanger ? dangerColor : Color.textSecondaryStrong)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(isDanger ? Color.textPrimary : Color.textSecondaryStrong)
        .modifier(NoteGround())
        .accessibilityElement(children: .combine)
        // Once, not at each price its figures follow.
        .onAppear { AccessibilityNotification.Announcement(text).post() }
        .accessibilityIdentifier("ticket.note")
    }
}

/// Order type in the ticket's rows card: Market or Limit, the small pill control of the reference (web 15bb005).
struct OrderTypeControl: View {
    let isLimit: Bool
    let choose: (Bool) -> Void

    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        HStack(spacing: 0) {
            kind("Market", limit: false)
            kind("Limit", limit: true)
        }
        .padding(Spacing.s2)
        .background(SegmentPaint.track(preferences), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Order type")
    }

    private func kind(_ title: String, limit: Bool) -> some View {
        let selected = isLimit == limit
        return Button {
            choose(limit)
        } label: {
            Text(title)
                .textStyle(.wideCaption)
                .foregroundStyle(selected ? Color.textPrimary : Color.textSecondary)
                .fixedSize()
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 28)
                .background(Capsule().fill(selected ? SegmentPaint.thumb(preferences) : .clear))
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.kind.\(title)")
    }
}
