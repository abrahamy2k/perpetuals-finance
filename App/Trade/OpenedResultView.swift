import DesignSystem
import SwiftUI
import TradingCore
import UIKit

/// Where the result of an opening goes: the position, or the list it is now part of.
enum OpenedExit {
    case view
    case done
}

/// The result of a position that opened. What opens is the distance: the meter is drawn once from the liquidation line
/// out to the position, the figure shows when the marker rests, and the receipt follows. The buttons work from the
/// first frame; a tap ends the draw. View position takes the reading to the detail's card.
struct OpenedResultView: View {
    let outcome: OrderOutcome
    /// Review has left the screen.
    let mayDraw: Bool
    /// Where the detail holds the reading, once it is known.
    let target: CGRect?
    /// How the position ended, if it did while this was on screen: the screen turns into its ending.
    let ended: ClosedSummary?
    let leave: (OpenedExit) -> Void
    let finished: () -> Void

    @State private var isShown = false
    /// It ended before anyone left: on its way out the screen stays as it was.
    @State private var hasTurned = false
    @State private var opening: MeterOpening?
    @State private var hasLanded = false
    @State private var hasFollowed = false
    @State private var exit: OpenedExit?
    @State private var isReceiptGone = false
    @State private var isGroundGone = false
    @State private var travel: CGFloat = 0
    /// The card holds the reading 16 pt further in than this screen does.
    @State private var inset: CGFloat = 0
    @State private var place = CGRect.zero
    @State private var lightTicks = 0
    @State private var firmTicks = 0
    @Environment(\.reducesMotion) private var reduceMotion

    private var preview: OrderPreview { outcome.preview }

    init(
        outcome: OrderOutcome,
        mayDraw: Bool,
        target: CGRect?,
        ended: ClosedSummary?,
        leave: @escaping (OpenedExit) -> Void,
        finished: @escaping () -> Void
    ) {
        self.outcome = outcome
        self.mayDraw = mayDraw
        self.target = target
        self.ended = ended
        self.leave = leave
        self.finished = finished
        _opening = State(
            initialValue: MeterOpening(moment: OpenMoment(distance: outcome.preview.distanceToLiquidation)))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                ZStack(alignment: .top) {
                    if let ended, hasTurned {
                        let ending = Ending(ended)
                        EndingContent(title: ending.title, rows: ending.rows, notes: ending.notes) {
                            EndingFigure(ending: ending)
                        }
                        .opacity(isReceiptGone ? 0 : 1)
                        .transition(.opacity)
                    } else {
                        content.transition(.opacity)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .bottomScrollEdge(padding: Spacing.s24)
            // Nothing comes over the draw, nor over the way out.
            .keepsEventsAbove(waits: exit != nil || !(hasFollowed || reduceMotion), holds: exit != nil)
            EndingButtons(
                done: EndingButton(title: "Done", identifier: "result.done") { go(.done) },
                primary: hasTurned
                    ? nil : EndingButton(title: "View position", identifier: "result.view") { go(.view) }
            )
            .opacity(isReceiptGone ? 0 : 1)
        }
        .opacity(isShown ? 1 : 0)
        .background {
            GrainField().ignoresSafeArea()
                .opacity(isShown && !isGroundGone ? 1 : 0)
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: lightTicks)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: firmTicks)
        .onAppear { withAnimation(.easeOut(duration: reduceMotion ? 0.12 : 0.24)) { isShown = true } }
        .task(id: mayDraw) { if mayDraw { await draw() } }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: hasTurned)
        .onChange(of: ended != nil, initial: true) { _, hasEnded in if hasEnded, exit == nil { turn() } }
        .onChange(of: target) { _, new in
            if let new { move(to: new) }
        }
    }

    private var content: some View {
        EndingContent(
            title: TicketCopy.resultTitle(outcome),
            rows: [
                Ending.Row("Size", NumberFormat.dollars(preview.size)),
                Ending.Row("Margin", NumberFormat.dollars(preview.margin)),
                Ending.Row("Entry price", NumberFormat.price(preview.entryPrice)),
                Ending.Row("Fee", NumberFormat.dollars(preview.fee)),
            ],
            titleOpacity: isReceiptGone ? 0 : 1,
            rowsOpacity: isReceiptGone || !(hasFollowed || reduceMotion) ? 0 : 1
        ) { reading }
    }

    private var reading: some View {
        let reading = PositionReading(preview: preview)
        return DistanceReadingView(
            reading: reading, opening: reduceMotion ? nil : opening, glide: exit == .view,
            showsFigure: hasLanded || reduceMotion, showsWords: hasFollowed || reduceMotion
        )
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            if exit == nil { place = $0 }
        }
        .padding(.horizontal, inset)
        .offset(y: travel)
        .opacity(isReceiptGone && (exit == .done || reduceMotion) ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.figure) to liquidation, \(reading.spokenState)")
        .accessibilityIdentifier("result.toLiquidation")
    }
}

// MARK: - The moment

extension OpenedResultView {
    /// Follows the timeline: each threshold passed is a light tick, the rest is the firm one.
    private func draw() async {
        guard exit == nil else { return }
        // Review has gone: VoiceOver starts from the title, also when the position ended behind it.
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        guard !hasTurned else { return }
        guard !reduceMotion, let moment = opening?.moment else {
            firmTicks += 1
            return
        }
        opening?.isDrawn = true
        var now = 0
        for step in moment.steps {
            try? await Task.sleep(for: .milliseconds(step.at - now))
            guard !Task.isCancelled, exit == nil, !hasTurned else { return }
            now = step.at
            play(step.event)
        }
    }

    /// The position ended: a draw stops where it is, with nothing more to feel, and VoiceOver starts from the title.
    private func turn() {
        hasTurned = true
        opening = nil
        hasLanded = true
        hasFollowed = true
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private func play(_ event: OpenMoment.Event) {
        switch event {
        case .crossing(let threshold):
            lightTicks += 1
            light(threshold)
        case .landing:
            firmTicks += 1
            withAnimation(.easeOut(duration: 0.12)) { opening?.isLanded = true }
            withAnimation(.timingCurve(0.165, 0.84, 0.44, 1, duration: Double(OpenMoment.land) / 1_000)) {
                hasLanded = true
            }
        case .following:
            withAnimation(.easeOut(duration: Double(OpenMoment.follow) / 1_000)) { hasFollowed = true }
        }
    }

    /// The tick answers and settles.
    private func light(_ threshold: Double) {
        let up = 84
        withAnimation(.easeOut(duration: Double(up) / 1_000)) { opening?.lit = threshold }
        Task {
            try? await Task.sleep(for: .milliseconds(up))
            guard opening?.lit == threshold else { return }
            withAnimation(.easeOut(duration: Double(OpenMoment.tick - up) / 1_000)) { opening?.lit = nil }
        }
    }

    private func go(_ exit: OpenedExit) {
        guard self.exit == nil else { return }
        // A tap that ends the draw is its rest: the firm tick now, and nothing after it.
        if !hasLanded && !reduceMotion { firmTicks += 1 }
        opening = nil
        hasLanded = true
        hasFollowed = true
        self.exit = exit
        leave(exit)
        withAnimation(.easeOut(duration: Double(LeaveMoment.out) / 1_000)) {
            isReceiptGone = true
            if reduceMotion { isGroundGone = true }
        }
        let end = reduceMotion ? LeaveMoment.out : LeaveMoment.end
        Task {
            try? await Task.sleep(for: .milliseconds(end))
            finished()
        }
        guard !reduceMotion else { return }
        withAnimation(
            .easeOut(duration: Double(LeaveMoment.screen) / 1_000).delay(Double(LeaveMoment.screenDelay) / 1_000)
        ) { isGroundGone = true }
    }

    private func move(to target: CGRect) {
        guard exit == .view, !reduceMotion else { return }
        withAnimation(Self.travelling) {
            travel = target.minY - place.minY
            inset = Spacing.s16
        }
    }

    private static var travelling: Animation {
        let curve = LeaveMoment.travelCurve
        return .timingCurve(
            curve.x1, curve.y1, curve.x2, curve.y2, duration: Double(LeaveMoment.travel) / 1_000
        )
        .delay(Double(LeaveMoment.travelDelay) / 1_000)
    }
}
