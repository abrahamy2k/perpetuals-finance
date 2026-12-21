/// The note under the figures: an error, an Auto close problem or the Caution and Danger notice.
struct TicketNote: View {
    let text: String
    let isDanger: Bool

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isDanger ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(isDanger ? Color.riskDanger : Color.textPrimary)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityIdentifier("ticket.note")
    }
}
