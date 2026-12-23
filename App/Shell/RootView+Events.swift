import DesignSystem
import SwiftUI
import TradingCore

/// An event with a sheet or a result open: over it, at the top of the screen. A tap dismisses it there, since opening
/// its position would lose what is being done. Home's line and History still tell it.
extension RootView {
    func withEventsOverSheets(_ content: some View) -> some View {
        let event = stage.isCovered ? model.eventBanner : nil
        let isWaiting: Bool = event.map { stage.telling($0) == .waits } ?? true
        let touchable: CGRect = isWaiting ? .zero : stage.strip
        return
            content
            .environment(stage)
            .onChange(of: event == nil) { _, isOver in if isOver { stage.clear() } }
            .onChange(of: stage.isBusy) { _, isBusy in model.cover(isBusy) }
            .background {
                EventWindow(isActive: event != nil, touchable: touchable) {
                    EventStrip(event: event, stage: stage, dismiss: model.dismissEvent)
                        .environment(\.dangerColor, overlayDanger)
                        .environment(\.reducesMotion, reduceMotion)
                }
            }
    }
}

/// The event where it is told. It is laid out whole first, unseen: its height says whether there is room for it.
private struct EventStrip: View {
    let event: AccountEvent?
    let stage: EventStage
    let dismiss: (AccountEvent) -> Void

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        let telling = event.map { stage.telling($0) } ?? .waits
        ZStack(alignment: .top) {
            Color.clear.accessibilityHidden(true)
            if let event {
                // Only measured: it is not seen, said or touched.
                EventBannerView(event: event, dismiss: {}, isNews: { false })
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.frame(in: .global).maxY
                    } action: {
                        stage.wholeBottom = $0
                    }
                if telling != .waits {
                    banner(event, telling)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .global)
                        } action: {
                            stage.strip = $0
                        }
                        .id(event.id)
                        .transition(.opacity)
                }
            }
        }
        .padding(.top, Spacing.s8)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom
        } action: {
            stage.screenHeight = $0
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: telling)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: event?.id)
    }

    private func banner(_ event: AccountEvent, _ telling: EventPlaces.Telling) -> some View {
        EventBannerView(
            event: event, dismiss: { dismiss(event) }, isTight: telling == .tight, isNews: { stage.isNews(event.id) })
    }
}
