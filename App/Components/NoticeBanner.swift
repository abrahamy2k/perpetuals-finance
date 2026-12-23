import DesignSystem
import SwiftUI
import TradingCore

/// The glyph and the words of a notice on their opaque ground. Danger's triangle is the only colour.
struct NoticeLabel: View {
    @Environment(\.dangerColor) private var dangerColor
    let notice: Notice
    var style = TextStyleToken.bodyDefault
    var trailing = Spacing.s16

    private var icon: String {
        switch notice.tone {
        case .confirmation, .event: "circle-check"
        case .outcome, .cancelled: "info-circle"
        case .liquidated: "alert-triangle"
        }
    }

    var body: some View {
        // The corner holds a second line, which a capsule would cut.
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(spacing: Spacing.s8) {
            TablerIcon(name: icon)
                .foregroundStyle(notice.tone == .liquidated ? dangerColor : Color.textPrimary)
            Text(notice.text).fixedSize(horizontal: false, vertical: true)
        }
        .textStyle(style)
        .foregroundStyle(Color.textPrimary)
        .padding(.leading, Spacing.s16)
        .padding(.trailing, trailing)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.bgSheet, in: shape)
        .overlay(shape.strokeBorder(Color.glassRim, lineWidth: 1))
        .contentShape(shape)
    }
}

/// One announcement per notice, also when it goes from over a sheet to the screen under it.
@MainActor enum NoticeVoice {
    private static var saidID: Int?

    static func say(_ notice: Notice) {
        guard notice.id != saidID else { return }
        saidID = notice.id
        AccessibilityNotification.Announcement(notice.text).post()
    }
}

/// A notice at the foot of a screen. A tap opens the position it tells about, or lets it go when there is none.
struct NoticeBanner: View {
    let notice: Notice
    let open: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        Button {
            if let id = notice.positionID { open(id) } else { dismiss() }
        } label: {
            NoticeLabel(notice: notice, trailing: notice.positionID == nil ? Spacing.s16 : 52)
        }
        .buttonStyle(.press)
        // The banner opens what it reports; the small button only lets it go.
        .overlay(alignment: .trailing) {
            if notice.positionID != nil {
                Button(action: dismiss) {
                    Image("UI/x").resizable().frame(width: 14, height: 14)
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Spacing.s16)
        .gesture(DragGesture(minimumDistance: 12).onEnded { if abs($0.translation.height) > 16 { dismiss() } })
        .accessibilityLabel(notice.text)
        .accessibilityHint(notice.positionID == nil ? "Dismisses" : "Opens the position")
        .accessibilityAction(named: "Dismiss", dismiss)
        .accessibilityIdentifier(notice.positionID == nil ? "banner" : "banner.event")
        // One announcement per notice (flows.md §9 v2.4): this post only; the banner is not a live region.
        .onAppear { NoticeVoice.say(notice) }
        .task {
            guard let hold = notice.holdSeconds else { return }
            try? await Task.sleep(for: .seconds(hold))
            if !Task.isCancelled { dismiss() }
        }
    }
}
