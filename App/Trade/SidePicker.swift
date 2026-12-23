import DesignSystem
import SwiftUI
import TradingCore

/// Segmented / Side: Long or Short at the top of the ticket, built from the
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
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.side.\(title)")
    }
}

/// The track and thumb paints shared by Market or Limit and Long or Short, so the two read as one family;
/// under Reduce Transparency both become opaque.
enum SegmentPaint {
    static func track(_ preferences: DisplayPreferences) -> Color {
        preferences.reduceTransparency ? .surfaceTintStrongOpaque : .surfaceGlass
    }

    static func thumb(_ preferences: DisplayPreferences) -> Color {
        preferences.reduceTransparency ? .bgRaised : .surfaceGlassStrong
    }
}

/// What a sheet or the ticket has to say about what is on it, with its sign, on its own ground.
struct TicketNote: View {
    @Environment(\.dangerColor) private var dangerColor
    let text: String
    var isDanger = false
    var identifier = "ticket.note"

    var body: some View {
        Label {
            // No word is left alone on the last line, at any width.
            Text(text.keepingLastWordsTogether).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isDanger ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(isDanger ? dangerColor : Color.textPrimary)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(text)
        .accessibilityIdentifier(identifier)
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
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 28)
                .background(Capsule().fill(selected ? SegmentPaint.thumb(preferences) : .clear))
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.kind.\(title)")
    }
}
