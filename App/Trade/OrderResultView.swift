import DesignSystem
import SwiftUI
import TradingCore

/// The end of an order. A position that opened shows its distance first, drawn once by the meter; a limit order that
/// is placed shows the price that opens it. The buttons work from the first frame.
struct OrderResultView: View {
    let outcome: OrderOutcome
    let done: () -> Void
    /// View position, or View order for a placed limit.
    let view: () -> Void

    @State private var birth: MeterBirth?
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preview: OrderPreview { outcome.preview }
    private var isLimit: Bool { outcome.isLimit }
    private let timeline: OpenTimeline

    init(outcome: OrderOutcome, done: @escaping () -> Void, view: @escaping () -> Void) {
        self.outcome = outcome
        self.done = done
        self.view = view
        timeline = OpenTimeline(distance: outcome.preview.distanceToLiquidation)
        _birth = State(initialValue: outcome.isLimit ? nil : MeterBirth(timeline))
    }

    /// With Reduce Motion the final reading is there at once.
    private var moment: MeterBirth? { reduceMotion ? nil : birth }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s32) {
                    Text(TicketCopy.resultTitle(outcome))
                        .textStyle(.wideTitle)
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if isLimit { limitFigure } else { distance }
                    VStack(spacing: Spacing.s16) {
                        Rectangle().fill(Color.borderSubtle).frame(height: 1).padding(.bottom, Spacing.s8)
                        FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
                        FigureRow(label: "Margin", value: NumberFormat.dollars(preview.margin))
                        if isLimit {
                            FigureRow(
                                label: "Liquidation price",
                                value: NumberFormat.liquidationPrice(
                                    preview.liquidationPrice, direction: preview.direction))
                        } else {
                            FigureRow(label: "Entry price", value: NumberFormat.price(preview.entryPrice))
                        }
                        FigureRow(label: isLimit ? "Fee at the fill" : "Fee", value: NumberFormat.dollars(preview.fee))
                    }
                    .follows(moment)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.s16)
                .padding(.top, 68)
                .padding(.bottom, Spacing.s24)
            }
            .scrollBounceBehavior(.basedOnSize)
            buttons
        }
        .opacity(isShown || reduceMotion ? 1 : 0)
        .animation(.easeOut(duration: 0.24), value: isShown)
        // On the grain field, as every full screen (design-system.md §18.7).
        .background { GrainField().ignoresSafeArea() }
        .sensoryFeedback(trigger: birth) { old, new in
            guard let old, let new else { return nil }
            if new.hasLanded != old.hasLanded { return .impact(weight: .medium) }
            return new.passed != old.passed ? .impact(weight: .light) : nil
        }
        .task { await draw() }
    }

    private var distance: some View {
        DistanceReading(reading: PositionReading(preview: preview), birth: moment)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(NumberFormat.riskPercent(preview.distanceToLiquidation)) to liquidation")
            .accessibilityValue(preview.assessment.label ?? "Safe")
            .accessibilityIdentifier("result.toLiquidation")
    }

    /// Nothing has opened yet, so the price that opens it is the figure.
    private var limitFigure: some View {
        HStack(spacing: Spacing.s12) {
            Text(NumberFormat.price(preview.entryPrice))
                .textStyle(.wideBalance)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            VStack(alignment: .leading, spacing: 0) {
                Text("opens")
                Text("if reached")
            }
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: Spacing.s12) {
            Button("Done", action: done)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("result.done")
            Button(isLimit ? "View order" : "View position", action: view)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("result.view")
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.bottom, Spacing.s8)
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
