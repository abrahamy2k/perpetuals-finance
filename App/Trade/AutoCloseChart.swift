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
    /// Why a line does not go further, while the finger asks for more.
    @Binding var stop: AutoCloseDrag.Stop?
    /// The line rests on this step.
    let move: (AutoCloseSide, Int) -> Void

    /// As tall as the keypad that takes its place: four keys of 52 and three gaps of 8.
    private static let height: CGFloat = 232
    private static let reasonHeight: CGFloat = 36
    /// The part of the plot the finger holds the lines by, at the right.
    static let grips: CGFloat = 72
    /// A line is taken from this far above and below it. The nearest one wins.
    private static let reach: CGFloat = 28

    private struct Held {
        var grip: AutoCloseGrip
        /// The scale stays as it was when the finger came.
        let scale: AutoCloseScale
    }

    @State private var held: Held?
    @State private var isDown = false
    @State private var steps = 0
    @State private var limits = 0
    @State private var lastTick = Date.distantPast
    /// Back to false by itself however the touch ends, also when the system takes it.
    @GestureState private var isTouched = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    private var plotHeight: CGFloat { Self.height - Self.reasonHeight - Spacing.s8 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            GeometryReader { proxy in plot(width: proxy.size.width) }
                .frame(height: plotHeight)
                .background(Color.bgRaised)
                .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            // Its room is always there, so nothing moves under the finger. At the largest sizes the sheet shows it
            // with the figures above, where it fits whole.
            Text(typeSize.isAccessibilitySize ? "" : stop?.reason ?? "")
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
    }

    // MARK: Drawing

    private func plot(width: CGFloat) -> some View {
        let scale = held?.scale ?? AutoCloseScale(basis)
        let plotWidth = max(0, width - Self.grips)
        return ZStack(alignment: .topLeading) {
            AutoCloseBackdrop(
                basis: basis, source: source, scale: scale, against: held == nil ? nil : stop?.against,
                size: CGSize(width: width, height: plotHeight))
            ForEach(AutoCloseSide.allCases, id: \.self) { side in
                if let range = AutoCloseDrag.range(side, basis) {
                    line(side, range: range, scale: scale, width: width)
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
        _ side: AutoCloseSide, range: ClosedRange<Int>, scale: AutoCloseScale, width: CGFloat
    ) -> some View {
        let price = position(of: side, range)
        return AutoCloseLine(
            side: side, isSet: values[side] != nil, result: AutoCloseForm.signedResult(at: price, basis),
            isHeld: held?.grip.side == side, labelAbove: isLabelAbove(side, price: price, scale: scale), width: width,
            y: CGFloat(scale.share(ofPrice: price)) * plotHeight
        )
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

    /// Where the line is, or where it waits when it is not set.
    private func position(of side: AutoCloseSide, _ range: ClosedRange<Int>) -> Decimal {
        values[side] ?? AutoCloseDrag.price(atStep: AutoCloseDrag.restStep(side, in: range), basis)
    }

    /// Away from the entry. At the edges of the plot and near liquidation's label, on the side with room.
    private func isLabelAbove(_ side: AutoCloseSide, price: Decimal, scale: AutoCloseScale) -> Bool {
        let y = CGFloat(scale.share(ofPrice: price)) * plotHeight
        let liquidation = CGFloat(scale.share(ofPrice: basis.liquidationPrice)) * plotHeight
        let isLong = basis.direction == .long
        if (side == .takeProfit) == isLong { return y > 28 && (isLong || y > liquidation + 24) }
        return isLong ? y > liquidation - 24 : y > plotHeight - 28
    }

    private func spoken(_ side: AutoCloseSide) -> String {
        guard let price = values[side] else { return "Not set" }
        let figures = [
            NumberFormat.price(price),
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: price, basis)),
            AutoCloseForm.result(at: price, basis),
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
        for side in AutoCloseSide.allCases {
            guard let range = AutoCloseDrag.range(side, basis) else { continue }
            let share = scale.share(ofPrice: position(of: side, range))
            let distance = abs(CGFloat(share) * plotHeight - y)
            guard distance <= closest else { continue }
            closest = distance
            nearest = (side, share)
        }
        guard let nearest else { return }
        stop = nil
        held = Held(
            grip: AutoCloseGrip(side: nearest.side, start: scale.returnValue(atShare: nearest.share)), scale: scale)
    }

    private func follow(_ distance: CGFloat) {
        guard isEnabled, var held else { return }
        let change = held.scale.returnValue(atShare: Double(distance / plotHeight)) - held.scale.returnValue(atShare: 0)
        let next = held.grip.move(by: change, basis)
        self.held = held
        if let next { rest(held.grip.side, on: next) }
    }

    private func letGo() {
        isDown = false
        held = nil
    }

    private func adjust(_ side: AutoCloseSide, up: Bool, _ range: ClosedRange<Int>) {
        guard isEnabled else { return }
        let next = AutoCloseDrag.adjusted(side, from: values[side], up: up, basis, in: range)
        rest(side, on: next)
        if let reason = next.reason { AccessibilityNotification.Announcement(reason).post() }
    }

    private func rest(_ side: AutoCloseSide, on next: AutoCloseDrag.Stop) {
        if next.against != nil, next.against != stop?.against { limits += 1 }
        if stop != next { stop = next }
        guard values[side] != AutoCloseDrag.price(atStep: next.step, basis) else { return }
        // On a fast drag, no more than one tick every 40 ms.
        if Date().timeIntervalSince(lastTick) >= 0.04 {
            lastTick = Date()
            steps += 1
        }
        move(side, next.step)
    }
}
