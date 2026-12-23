import Observation
import SwiftUI
import TradingCore

/// Where the events of the visit are told now, shared by the screens, the sheets and the results.
@MainActor
@Observable
final class EventStage {
    private var places = EventPlaces()
    /// From one sheet to its result there is a moment with nothing between them: no event is told in it.
    private var isBetween = false
    /// How far down the event ends when it is told whole, once it is laid out.
    var wholeBottom: CGFloat = 0
    /// Where the event on screen is.
    var strip = CGRect.zero
    var screenHeight: CGFloat = 0
    @ObservationIgnored private var spoken: Set<String> = []

    var isCovered: Bool { places.isCovered }
    /// Covered, or uncovered a moment ago.
    var isBusy: Bool { isCovered || isBetween }

    func telling(_ event: AccountEvent) -> EventPlaces.Telling {
        places.telling(endingAt: wholeBottom, screenHeight: screenHeight, cannotWait: event.isLiquidation)
    }

    /// VoiceOver says an event once, wherever it is told first.
    func isNews(_ id: String) -> Bool { spoken.insert(id).inserted }

    /// The event is over, or nothing covers the tabs any more.
    func clear() {
        wholeBottom = 0
        strip = .zero
    }

    fileprivate func room(for id: String) -> CGFloat {
        places.room(for: id, endingAt: wholeBottom, screenHeight: screenHeight)
    }

    fileprivate func set(_ cover: EventPlaces.Cover, isBusy: Bool, for id: String) {
        places.set(cover, isBusy: isBusy, for: id)
    }

    fileprivate func remove(_ id: String) {
        places.remove(id)
        guard !places.isCovered else { return }
        isBetween = true
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            isBetween = false
        }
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
            .onDisappear { stage?.remove(id) }
    }

    private func update() {
        stage?.set(.sheet(height: height, makesRoom: makesRoom), isBusy: isSending || height == 0, for: id)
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
            .onDisappear { stage?.remove(id) }
    }

    private func update() { stage?.set(.screen(titleTop: top), isBusy: waits, for: id) }
}
