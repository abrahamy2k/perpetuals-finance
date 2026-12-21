/// The note under the figures: an error, an Auto close problem or the Caution and Danger notice.
struct TicketNote: View {
    @Environment(\.dangerColor) private var dangerColor
    let text: String
    let isDanger: Bool

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isDanger ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(isDanger ? dangerColor : Color.textPrimary)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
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
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 28)
                .background(Capsule().fill(selected ? SegmentPaint.thumb(preferences) : .clear))
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.kind.\(title)")
    }
}
