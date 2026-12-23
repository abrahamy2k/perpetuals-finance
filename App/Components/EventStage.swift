import Observation
import SwiftUI
import TradingCore

/// Where the events of the visit are told now, shared by the screens, the sheets and the results.
@MainActor
@Observable
final class EventStage {
    fileprivate(set) var places = EventPlaces()
    /// Where the event lies at the top of the screen, once it is laid out there.
    var strip = CGRect.zero
    var screenHeight: CGFloat = 0
    @ObservationIgnored private var spoken: String?

    var isCovered: Bool { places.isCovered }
    var isTold: Bool { places.isTold(endingAt: strip.maxY, screenHeight: screenHeight) }

    fileprivate func room(for id: String) -> CGFloat {
        places.room(for: id, endingAt: strip.maxY, screenHeight: screenHeight)
    }

    /// VoiceOver says an event once, wherever it is told first.
    func isNews(_ id: String) -> Bool {
        guard spoken != id else { return false }
        spoken = id
        return true
    }
}

extension View {
    /// A sheet an event may be told over: never while it sends, and with its content lower when it is full height.
    func coversEvents(isSending: Bool, makesRoom: Bool) -> some View {
        modifier(SheetCover(isSending: isSending, makesRoom: makesRoom))
    }

    /// The title of a result over the whole screen: an event may be told above it.
    func keepsEventsAbove(waits: Bool = false) -> some View {
        modifier(TitleCover(waits: waits))
    }
}

private struct SheetCover: ViewModifier {
    let isSending: Bool
    let makesRoom: Bool

    @State private var id = UUID().uuidString
    @State private var height: CGFloat = 0
    @Environment(EventStage.self) private var stage: EventStage?

    func body(content: Content) -> some View {
        content
            .padding(.top, stage?.room(for: id) ?? 0)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height + $0.safeAreaInsets.bottom
            } action: {
                height = $0
                update()
            }
            .onChange(of: [isSending, makesRoom], initial: true) { _, _ in update() }
            .onDisappear { stage?.places.remove(id) }
    }

    private func update() {
        stage?.places.set(.sheet(height: height, makesRoom: makesRoom), isBusy: isSending || height == 0, for: id)
    }
}

private struct TitleCover: ViewModifier {
    let waits: Bool

    @State private var id = UUID().uuidString
    @State private var top: CGFloat = 0
    @Environment(EventStage.self) private var stage: EventStage?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY
            } action: {
                top = $0
                update()
            }
            .onChange(of: waits, initial: true) { _, _ in update() }
            .onDisappear { stage?.places.remove(id) }
    }

    private func update() { stage?.places.set(.screen(titleTop: top), isBusy: waits, for: id) }
}
