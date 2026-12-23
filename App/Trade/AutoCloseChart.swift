import DesignSystem
import SwiftUI
import TradingCore

/// What the Auto close sheet needs to draw its lines: the day's price and whether the position is in Danger.
struct AutoCloseChartSource {
    let points: [PricePoint]
    let isDanger: Bool
}

/// Take profit and stop loss as two lines over the day's price, moved by hand. The scale is still, from liquidation to
/// the top of the gains. A line rests on round returns, 5% apart, and stops at the current price and at liquidation.
/// Nothing is sent from here: Set does that.
struct AutoCloseChart: View {
    let basis: AutoCloseBasis
    let values: [AutoCloseSide: Decimal]
    let source: AutoCloseChartSource
    /// The lines the price of now has gone past, or typed where they cannot be: their fields say why.
    let refused: Set<AutoCloseSide>
    /// What was asked of a line last.
    @Binding var asked: AutoCloseDrag.Ask?
    /// Why a line does not go further, or why there is none to take.
    let reason: String?
    /// The line rests on this step.
    let move: (AutoCloseSide, Int) -> Void

    /// A 220 plot and the reason under it: at 5X a step of 5% is about 5 pt.
    private static let height: CGFloat = 264
    private static let reasonHeight: CGFloat = 36
    /// The part of the plot the finger holds the lines by, at the right.
    static let grips: CGFloat = 72
    /// A line is taken from this far above and below its grip. The nearest one wins.
    private static let reach: CGFloat = 28
    /// A finger that rests on a line and trembles has not moved it.
    private static let slop: CGFloat = 4

    private struct Held {
        var grip: AutoCloseGrip
        var isMoving = false
        /// The scale stays as it was when the finger came.
        let scale: AutoCloseScale
    }

    @State private var held: Held?
    /// How wide the words of each line are drawn.
    @State private var wordsWidth: [AutoCloseSide: CGFloat] = [:]
    @State private var isDown = false
    @State private var steps = 0
    @State private var limits = 0
    @State private var lastTick = Date.distantPast
    /// Back to false by itself however the touch ends, also when the system takes it.
    @GestureState private var isTouched = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    private var against: AutoCloseDrag.Limit? {
        guard let asked, !refused.contains(asked.side) else { return nil }
        return AutoCloseDrag.stop(asked, basis)?.against
    }

    private var plotHeight: CGFloat { Self.height - Self.reasonHeight - Spacing.s8 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            GeometryReader { proxy in plot(width: proxy.size.width) }
                .frame(height: plotHeight)
                .background(Color.bgRaised)
                .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            // Its room is always there, so nothing moves under the finger. At the largest sizes the sheet shows it
            // with the figures above, where it fits whole.
            Text(typeSize.isAccessibilitySize ? "" : reason ?? "")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: Self.reasonHeight, alignment: .topLeading)
                .accessibilityIdentifier("autoClose.reason")
        }
        .interactiveDismissDisabled(isDown)
        .sensoryFeedback(.selection, trigger: steps)
        .sensoryFeedback(.impact(flexibility: .rigid), trigger: limits)
        .onChange(of: isTouched) { _, touched in
            // Lifted, or taken by the system: the line stays on the step it rests on.
            if !touched { letGo() }
        }
        .onChange(of: isEnabled) { _, enabled in
            // Prices are delayed under the finger: the line stays where it is, and must be taken again.
            if !enabled { held = nil }
        }
    }

    // MARK: Drawing

    private func plot(width: CGFloat) -> some View {
        let scale = held?.scale ?? AutoCloseScale(basis)
        let plotWidth = max(0, width - Self.grips)
        let grips = gripPlaces(scale)
        return ZStack(alignment: .topLeading) {
            AutoCloseBackdrop(
                basis: basis, source: source, scale: scale, against: against, words: words(scale, left: plotWidth),
                size: CGSize(width: width, height: plotHeight))
            ForEach(AutoCloseSide.allCases, id: \.self) { side in
                if let range = AutoCloseDrag.range(side, basis) {
                    adjustable(side, range: range, grip: grips[side], scale: scale, width: width)
                } else if let price = values[side] {
                    // No step to rest on: the line shows, and is only typed.
                    line(side, at: price, grip: nil, scale: scale, width: width).accessibilityHidden(true)
                }
            }
            // The finger takes a line anywhere on this strip, near the line: wider than the grip that is drawn.
            Color.clear
                .contentShape(Rectangle())
                .frame(width: Self.grips, height: plotHeight)
                .highPriorityGesture(drag(scale))
                .accessibilityHidden(true)
                .offset(x: plotWidth)
        }
    }

    private func line(
        _ side: AutoCloseSide, at price: Decimal, grip: CGFloat?, scale: AutoCloseScale, width: CGFloat
    ) -> some View {
        let isRefused = refused.contains(side)
        let y = height(of: price, scale)
        return AutoCloseLine(
            side: side, isSet: values[side] != nil, isRefused: isRefused, gripOffset: grip.map { $0 - y },
            result: isRefused ? nil : AutoCloseForm.signedResult(at: price, basis), isHeld: held?.grip.side == side,
            labelAbove: isLabelAbove(side, price: price, scale: scale), width: width, y: y
        ) { wordsWidth[side] = $0 }
    }

    private func adjustable(
        _ side: AutoCloseSide, range: ClosedRange<Int>, grip: CGFloat?, scale: AutoCloseScale, width: CGFloat
    ) -> some View {
        line(side, at: position(of: side, range), grip: grip, scale: scale, width: width)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(side.title) line")
            .accessibilityValue(spoken(side))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(side, up: true, range)
                case .decrement: adjust(side, up: false, range)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("autoClose.line.\(side == .takeProfit ? "tp" : "sl")")
    }

    private func height(of price: Decimal, _ scale: AutoCloseScale) -> CGFloat {
        CGFloat(scale.share(ofPrice: price)) * plotHeight
    }

    /// Where the grips stand. When the lines are close, both move apart so neither covers the other.
    private func gripPlaces(_ scale: AutoCloseScale) -> [AutoCloseSide: CGFloat] {
        var lines: [AutoCloseSide: Double] = [:]
        for side in AutoCloseSide.allCases {
            guard let range = AutoCloseDrag.range(side, basis) else { continue }
            lines[side] = Double(height(of: position(of: side, range), scale))
        }
        return AutoCloseLayout.grips(lines: lines, direction: basis.direction, height: Double(plotHeight))
            .mapValues { CGFloat($0) }
    }

    /// The words of the lines on screen, for those of the entry and of liquidation to give them room.
    private func words(_ scale: AutoCloseScale, left plotWidth: CGFloat) -> [AutoCloseLayout.Words] {
        AutoCloseSide.allCases.compactMap { side in
            let range = AutoCloseDrag.range(side, basis)
            guard let price = range.map({ position(of: side, $0) }) ?? values[side], let width = wordsWidth[side] else {
                return nil
            }
            let isAbove = isLabelAbove(side, price: price, scale: scale)
            let top = height(of: price, scale) + (isAbove ? -19 : 3)
            return AutoCloseLayout.Words(top: Double(top), left: Double(plotWidth - width))
        }
    }

    /// Where the line is, or where it waits when it is not set.
    private func position(of side: AutoCloseSide, _ range: ClosedRange<Int>) -> Decimal {
        values[side] ?? AutoCloseDrag.price(atStep: AutoCloseDrag.restStep(side, in: range), basis)
    }

    /// Away from the entry. At the edges of the plot and near liquidation's label, on the side with room.
    private func isLabelAbove(_ side: AutoCloseSide, price: Decimal, scale: AutoCloseScale) -> Bool {
        let y = height(of: price, scale)
        let liquidation = height(of: basis.liquidationPrice, scale)
        let isLong = basis.direction == .long
        if (side == .takeProfit) == isLong { return y > 28 && (isLong || y > liquidation + 24) }
        return isLong ? y > liquidation - 24 : y > plotHeight - 28
    }

    private func spoken(_ side: AutoCloseSide) -> String {
        guard let price = values[side] else { return "Not set" }
        let figures = [
            NumberFormat.price(price),
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: price, basis)),
            refused.contains(side) ? nil : AutoCloseForm.result(at: price, basis),
        ]
        return figures.compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Moving

    private func drag(_ scale: AutoCloseScale) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouched) { _, touched, _ in touched = true }
            .onChanged { value in
                if !isDown {
                    isDown = true
                    take(at: value.location.y - value.translation.height, scale)
                }
                follow(value.translation.height)
            }
            .onEnded { _ in letGo() }
    }

    private func take(at y: CGFloat, _ scale: AutoCloseScale) {
        guard isEnabled else { return }
        var nearest: (side: AutoCloseSide, share: Double)?
        var closest = Self.reach
        let grips = gripPlaces(scale)
        for side in AutoCloseSide.allCases {
            guard let range = AutoCloseDrag.range(side, basis) else { continue }
            let share = scale.share(ofPrice: position(of: side, range))
            // The nearest grip, so two that are close never fight over the finger.
            let distance = abs((grips[side] ?? CGFloat(share) * plotHeight) - y)
            guard distance <= closest else { continue }
            closest = distance
            nearest = (side, share)
        }
        guard let nearest else { return }
        asked = nil
        held = Held(
            grip: AutoCloseGrip(side: nearest.side, start: scale.returnValue(atShare: nearest.share)), scale: scale)
    }

    private func follow(_ distance: CGFloat) {
        guard isEnabled, var held, held.isMoving || abs(distance) >= Self.slop else { return }
        held.isMoving = true
        let change = held.scale.returnValue(atShare: Double(distance / plotHeight)) - held.scale.returnValue(atShare: 0)
        let next = held.grip.move(by: change)
        self.held = held
        if let next { ask(next) }
    }

    private func letGo() {
        isDown = false
        held = nil
    }

    private func adjust(_ side: AutoCloseSide, up: Bool, _ range: ClosedRange<Int>) {
        guard isEnabled else { return }
        let next = AutoCloseDrag.adjusted(side, from: values[side], up: up, basis, in: range)
        ask(next)
        if let reason = AutoCloseDrag.stop(next, basis)?.reason {
            AccessibilityNotification.Announcement(reason).post()
        }
    }

    private func ask(_ next: AutoCloseDrag.Ask) {
        guard let stop = AutoCloseDrag.stop(next, basis) else { return }
        let side = next.side
        if stop.against != nil, stop.against != against { limits += 1 }
        asked = next
        guard values[side] != AutoCloseDrag.price(atStep: stop.step, basis) else { return }
        // On a fast drag, no more than one tick every 40 ms.
        if Date().timeIntervalSince(lastTick) >= 0.04 {
            lastTick = Date()
            steps += 1
        }
        move(side, stop.step)
    }
}
