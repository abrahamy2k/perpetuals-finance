import DesignSystem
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
    @ObservationIgnored private var between: Task<Void, Never>?

    /// Kept apart from the places: the root hears of a sheet coming and going, not of each height it is dragged to.
    private(set) var isCovered = false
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
        guard wholeBottom > 0 else { return 0 }
        return places.room(for: id, endingAt: wholeBottom, screenHeight: screenHeight)
    }

    fileprivate func set(_ cover: EventPlaces.Cover, isBusy: Bool, for id: String) {
        between?.cancel()
        var next = places
        next.set(cover, isBusy: isBusy, for: id)
        if next != places { places = next }
        if !isCovered { isCovered = true }
        if isBetween { isBetween = false }
    }

    /// The last to leave starts the wait: an earlier one never ends it.
    fileprivate func remove(_ id: String) {
        between?.cancel()
        places.remove(id)
        guard !places.isCovered else { return }
        if !isBetween { isBetween = true }
        if isCovered { isCovered = false }
        between = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            isBetween = false
        }
    }
}

extension View {
    /// A sheet an event may be told over: never while it sends, and with its content lower when it is full height.
    func coversEvents(isSending: Bool, makesRoom: Bool) -> some View {
        modifier(SheetCover(isSending: isSending, makesRoom: makesRoom))
    }

    /// What an ending says, from its title down: an event is told above it, and it moves down as far as it has to.
    func keepsEventsAbove(waits: Bool = false, holds: Bool = false) -> some View {
        modifier(TitleCover(waits: waits, holds: holds))
    }
}

private struct SheetCover: ViewModifier {
    let isSending: Bool
    let makesRoom: Bool

    @State private var id = UUID().uuidString
    @State private var height: CGFloat = 0
    /// Nothing is said of a sheet that has left: it would cover the tabs for the rest of the visit.
    @State private var isGone = false
    @Environment(EventStage.self) private var stage: EventStage?
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let room: CGFloat = stage?.room(for: id) ?? 0
        content
            .padding(.top, room)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: room)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height + $0.safeAreaInsets.bottom
            } action: {
                height = $0
                update()
            }
            .onChange(of: [isSending, makesRoom], initial: true) { _, _ in update() }
            .onAppear {
                isGone = false
                update()
            }
            .onDisappear {
                isGone = true
                stage?.remove(id)
            }
    }

    private func update() {
        guard !isGone else { return }
        stage?.set(.sheet(height: height, makesRoom: makesRoom), isBusy: isSending || height == 0, for: id)
    }
}

private struct TitleCover: ViewModifier {
    let waits: Bool
    /// On its way out it keeps the room it has: what travels was measured with it.
    let holds: Bool

    @State private var kept: CGFloat = 0
    @State private var id = UUID().uuidString
    @State private var top: CGFloat = 0
    @State private var isGone = false
    @Environment(EventStage.self) private var stage: EventStage?
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let asked: CGFloat = stage?.room(for: id) ?? 0
        let room: CGFloat = holds ? kept : asked
        content
            .padding(.top, room)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: room)
            .onChange(of: asked) { _, new in if !holds { kept = new } }
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY + Spacing.s8
            } action: {
                top = $0
                update()
            }
            .onChange(of: waits, initial: true) { _, _ in update() }
            .onAppear {
                isGone = false
                update()
            }
            .onDisappear {
                isGone = true
                stage?.remove(id)
            }
    }

    private func update() {
        guard !isGone else { return }
        stage?.set(.screen(titleTop: top), isBusy: waits || top == 0, for: id)
    }
}
