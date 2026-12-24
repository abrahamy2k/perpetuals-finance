import DesignSystem
import SwiftUI
import TradingCore

/// The end of an order. A position that opened shows its distance first, drawn once by the meter; a limit order that
/// is placed shows the price that opens it. The buttons work from the first frame. If the position ends while this is
/// on screen, the screen turns into its ending: nothing here goes on saying that it is safe.
struct OrderResultView: View {
    let outcome: OrderOutcome
    /// How the position it opened has ended, if it has.
    var ended: ClosedSummary?
    /// The market's move over a day, shown under the meter while no warning applies.
    var dayMove: String?
    let done: () -> Void
    let view: () -> Void

    @State private var birth: MeterBirth?
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preview: OrderPreview { outcome.preview }
    private let timeline: OpenTimeline

    init(
        outcome: OrderOutcome, ended: ClosedSummary? = nil, dayMove: String? = nil,
        done: @escaping () -> Void, view: @escaping () -> Void
    ) {
        self.outcome = outcome
        self.ended = ended
        self.dayMove = dayMove
        self.done = done
        self.view = view
        timeline = OpenTimeline(distance: outcome.preview.distanceToLiquidation)
        _birth = State(initialValue: outcome.isLimit ? nil : MeterBirth(timeline))
    }

    /// With Reduce Motion the final reading is there at once.
    private var moment: MeterBirth? { reduceMotion ? nil : birth }

    var body: some View {
        EndingView(
            words: ended?.words ?? outcome.words,
            done: EndingAction(title: "Done", identifier: "result.done", action: done),
            // A placed limit has opened nothing: Done goes to its row in Positions.
            primary: outcome.isLimit || ended != nil
                ? nil : EndingAction(title: "View position", identifier: "result.view", action: view),
            birth: ended == nil ? moment : nil
        ) {
            if !outcome.isLimit && ended == nil { distance }
        }
        .opacity(isShown || reduceMotion ? 1 : 0)
        .animation(.easeOut(duration: 0.24), value: isShown)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: ended)
        .sensoryFeedback(trigger: birth) { old, new in
            guard let old, let new else { return nil }
            if new.hasLanded != old.hasLanded { return .impact(weight: .medium) }
            return new.passed != old.passed ? .impact(weight: .light) : nil
        }
        .task { await draw() }
    }

    private var distance: some View {
        DistanceReading(reading: PositionReading(preview: preview, dayMove: dayMove), birth: moment)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(NumberFormat.riskPercent(preview.distanceToLiquidation)) to liquidation "
                    + NumberFormat.liquidationAt(preview.liquidationPrice, direction: preview.direction)
            )
            .accessibilityValue(preview.assessment.label ?? dayMove ?? TicketCopy.noWarning)
            .accessibilityIdentifier("result.toLiquidation")
    }

    /// Plays the timeline once. Every instant counts from the same start, so a late wake never adds up.
    private func draw() async {
        isShown = true
        guard birth != nil else { return }
        let start = ContinuousClock.now
        func reach(_ milliseconds: Int) async -> Bool {
            try? await Task.sleep(until: start + .milliseconds(milliseconds), clock: .continuous)
            return !Task.isCancelled
        }
        guard await reach(OpenTimeline.delay) else { return }
        birth?.isDrawn = true
        for crossing in timeline.crossings {
            guard await reach(crossing.milliseconds) else { return }
            birth?.passed.insert(crossing.threshold)
        }
        guard await reach(timeline.land) else { return }
        birth?.hasLanded = true
        guard await reach(timeline.follow) else { return }
        birth?.isFollowed = true
    }
}
