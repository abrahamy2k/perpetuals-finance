import DesignSystem
import SwiftUI
import TradingCore

/// An event with a sheet or a result open: over it, at the top of the screen. A tap dismisses it there, since opening
/// its position would lose what is being done. Home and History still tell it.
extension RootView {
    func withEventsOverSheets(_ content: some View) -> some View {
        let event = stage.isCovered ? model.eventBanner : nil
        return
            content
            .environment(stage)
            .onChange(of: event == nil) { _, isOver in if isOver { stage.strip = .zero } }
            .background {
                EventWindow(isActive: event != nil, touchable: stage.isTold ? stage.strip : .zero) {
                    EventStrip(event: event, stage: stage, dismiss: model.dismissEvent)
                        .environment(\.dangerColor, overlayDanger)
                        .environment(\.reducesMotion, reduceMotion)
                }
            }
    }
}

/// The event where it is told, laid out before it shows: its height says whether there is room for it.
private struct EventStrip: View {
    let event: AccountEvent?
    let stage: EventStage
    let dismiss: () -> Void

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if let event {
                EventBannerView(
                    event: event, dismiss: dismiss, isTold: stage.isTold, isNews: { stage.isNews(event.id) }
                )
                .id(event.id)
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    stage.strip = $0
                }
                .opacity(stage.isTold ? 1 : 0)
                .accessibilityHidden(!stage.isTold)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, Spacing.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom
        } action: {
            stage.screenHeight = $0
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: stage.isTold)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: event?.id)
    }
}
