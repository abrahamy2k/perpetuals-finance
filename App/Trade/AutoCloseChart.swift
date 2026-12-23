import DesignSystem
import SwiftUI
import TradingCore

/// Take profit and stop loss as two lines over the day's price, moved by hand. The scale is still: it runs from
/// liquidation to +100% on the margin, and a take profit typed past its top waits at the edge. A line rests on round
/// returns, 5% apart; it stops at the current price and at liquidation, and says why. Nothing is sent from here.
struct AutoCloseChart: View {
    nonisolated static let plotHeight: CGFloat = 220
    /// The strip at the right the finger holds the lines by.
    private static let grips: CGFloat = 72
    /// How far from a grip the finger still takes it, and how far apart two grips stand at the least.
    private static let reach: CGFloat = 28
    private static let halfGrip: CGFloat = 12
    private static let wordsHeight: CGFloat = 16
    /// From the edge of the plot to the inner side of a grip.
    private static let gripRoom: CGFloat = 52

    let basis: AutoCloseBasis
    let autoClose: AutoClose
    /// A side whose price is where it cannot be: its field says why.
    let refused: Set<AutoCloseSide>
    let points: [PricePoint]
    let isDanger: Bool
    let move: (AutoCloseSide, Decimal) -> Void

    @State private var held: Held?
    /// What was asked of a line last: why it stopped is worked out at the price of now.
    @State private var asked: Asked?
    /// How wide each words are, so those of a reference go only where they would run into others.
    @State private var widths: [Words: CGFloat] = [:]
    @GestureState private var isTouching = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dangerColor) private var dangerColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The line in the hand. The scale it was taken on stays until it is let go.
    private struct Held: Equatable {
        let side: AutoCloseSide?
        /// From the finger to the line when it was taken: the line never jumps to the finger.
        let offset: CGFloat
        let from: Int
        let scale: Scale
        var isMoving = false
    }

    private enum Words: Hashable {
        case line(AutoCloseSide)
        case entry
        case liquidation
    }

    private struct Asked: Equatable {
        let side: AutoCloseSide
        let target: Double
    }

    /// The returns at the two ends of the plot. A long has its best at the top; a short, as its price, at the bottom.
    private struct Scale: Equatable {
        let best: Double
        let worst: Double
        let isLong: Bool

        func y(_ ret: Double) -> CGFloat {
            let share = isLong ? (best - ret) / (best - worst) : (ret - worst) / (best - worst)
            return min(1, max(0, share)) * AutoCloseChart.plotHeight
        }

        func ret(_ y: CGFloat) -> Double {
            let share = Double(y / AutoCloseChart.plotHeight)
            return isLong ? best - share * (best - worst) : worst + share * (best - worst)
        }
    }

    private var isLong: Bool { basis.direction == .long }
    private var entry: Decimal { basis.entryPrice ?? basis.referencePrice }

    private func ret(_ price: Decimal) -> Double {
        NSDecimalNumber(decimal: AutoCloseForm.returnOnMargin(atPrice: price, basis)).doubleValue
    }

    private func value(_ side: AutoCloseSide) -> Decimal? {
        side == .takeProfit ? autoClose.takeProfit : autoClose.stopLoss
    }

    var body: some View {
        let drag = AutoCloseDrag(basis: basis)
        // Room past the highest return for the whole grip, and past liquidation for its words.
        let scale =
            held?.scale
            ?? Scale(best: Double(drag.top) * 0.05 + 0.15, worst: ret(basis.liquidationPrice) - 0.22, isLong: isLong)
        let stop = asked.flatMap { refused.contains($0.side) ? nil : drag.stop($0.side, target: $0.target) }
        VStack(alignment: .leading, spacing: Spacing.s8) {
            plot(drag, scale, against: stop?.against)
            // A fixed height: the reason comes and goes, and nothing moves under the finger.
            Text(stop?.reason ?? (drag.ranges[.stopLoss] == nil ? AutoCloseDrag.noStopFits : ""))
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                .accessibilityIdentifier("autoClose.reason")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: held?.side) { _, side in side != nil }
        .sensoryFeedback(.selection, trigger: autoClose) { _, _ in held?.isMoving == true }
        .sensoryFeedback(.impact(flexibility: .rigid), trigger: stop?.against) { _, against in against != nil }
        .interactiveDismissDisabled(held != nil)
    }

    private func plot(_ drag: AutoCloseDrag, _ scale: Scale, against: AutoCloseDrag.Against?) -> some View {
        let grips = grips(drag, scale)
        return GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                priceLine(scale, width: width - Self.grips)
                    .stroke(Color.brandAccent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                Circle().fill(Color.textPrimary).frame(width: 6, height: 6)
                    .background { if against == .current { Circle().fill(Color.textMuted).padding(-4) } }
                    .position(x: width - Self.grips, y: scale.y(ret(basis.referencePrice)))
                references(scale, width: width, against: against, lines: grips)
                ForEach(AutoCloseSide.allCases, id: \.self) { side in
                    if let place = place(side, drag) {
                        ZStack(alignment: .topLeading) {
                            line(side, at: place, scale: scale, width: width)
                            if let y = grips[side] {
                                grip(side, at: place, drag: drag).position(x: width - Spacing.s12 - 20, y: y)
                            }
                        }
                        // It follows the finger from one step to the next: 80 ms joins two steps into one movement.
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: place)
                    }
                }
            }
        }
        .frame(height: Self.plotHeight)
        .background(Color.bgRaised)
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .overlay(alignment: .trailing) {
            // The finger takes a line anywhere on this strip, near the line: wider than the grip that is drawn.
            Color.clear.frame(width: Self.grips).contentShape(Rectangle())
                .highPriorityGesture(hand(drag, scale, grips))
                .accessibilityHidden(true)
        }
        .onChange(of: isTouching) { _, touching in if !touching { held = nil } }
        // Prices went stale under the finger: the line stays where it is, and the finger must take it again.
        .onChange(of: isEnabled) { held = nil }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("autoClose.chart")
    }

    // MARK: - The hand

    private func hand(_ drag: AutoCloseDrag, _ scale: Scale, _ grips: [AutoCloseSide: CGFloat]) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                guard isEnabled else { return }
                if held == nil { take(at: value.startLocation.y, drag, scale, grips) }
                guard let current = held, let side = current.side else { return }
                let target = current.scale.ret(value.location.y + current.offset)
                let step = Int((target * 20).rounded())
                // A typed price stays as it was typed until the finger reaches another step; one past the scale, until
                // it is on it.
                let waits = step == current.from || (step > drag.top && isPastTop(self.value(side), drag))
                if !current.isMoving, waits { return }
                held?.isMoving = true
                ask(side, target, drag)
            }
            .onEnded { _ in held = nil }
    }

    private func isPastTop(_ price: Decimal?, _ drag: AutoCloseDrag) -> Bool {
        price.map { ret($0) > Double(drag.top) * 0.05 } ?? false
    }

    /// The nearest grip, so two that are close never fight over the finger.
    private func take(at y: CGFloat, _ drag: AutoCloseDrag, _ scale: Scale, _ grips: [AutoCloseSide: CGFloat]) {
        let near = grips.min { abs($0.value - y) < abs($1.value - y) }
        guard let near, abs(near.value - y) <= Self.reach, let place = place(near.key, drag) else {
            held = Held(side: nil, offset: 0, from: 0, scale: scale)
            return
        }
        let ret = ret(place)
        held = Held(side: near.key, offset: scale.y(ret) - y, from: Int((ret * 20).rounded()), scale: scale)
        asked = nil
    }

    private func ask(_ side: AutoCloseSide, _ target: Double, _ drag: AutoCloseDrag) {
        asked = Asked(side: side, target: target)
        guard let stop = drag.stop(side, target: target) else { return }
        let price = drag.price(at: stop.step)
        if value(side) != price { move(side, price) }
    }

    /// Where a line is drawn: its price, or where it waits until it is set.
    private func place(_ side: AutoCloseSide, _ drag: AutoCloseDrag) -> Decimal? {
        value(side) ?? drag.rest(side).map { drag.price(at: $0) }
    }

    /// Where the grips stand: on their lines, whole inside the plot, and when these are close, both move apart.
    private func grips(_ drag: AutoCloseDrag, _ scale: Scale) -> [AutoCloseSide: CGFloat] {
        var result: [AutoCloseSide: CGFloat] = [:]
        for side in AutoCloseSide.allCases where drag.ranges[side] != nil {
            guard let place = place(side, drag) else { continue }
            result[side] = min(Self.plotHeight - Self.halfGrip, max(Self.halfGrip, scale.y(ret(place))))
        }
        guard let take = result[.takeProfit], let stop = result[.stopLoss], abs(take - stop) < Self.reach else {
            return result
        }
        let edge = Self.halfGrip + Self.reach / 2
        let middle = min(Self.plotHeight - edge, max(edge, (take + stop) / 2))
        result[.takeProfit] = middle + (isLong ? -1 : 1) * Self.reach / 2
        result[.stopLoss] = middle + (isLong ? 1 : -1) * Self.reach / 2
        return result
    }

    // MARK: - What is drawn

    /// The day's price, across the plot. A return is a straight line in the price, so one slope is enough for all.
    private func priceLine(_ scale: Scale, width: CGFloat) -> Path {
        guard let first = points.first?.time, let last = points.last?.time, last > first else { return Path() }
        let span = last.timeIntervalSince(first)
        let start = NSDecimalNumber(decimal: entry).doubleValue
        let slope = ret(entry * .exact("1.1")) / (start * 0.1)
        return Path { path in
            path.addLines(
                points.map { point in
                    CGPoint(
                        x: point.time.timeIntervalSince(first) / span * width,
                        y: scale.y((point.price - start) * slope))
                })
        }
    }

    /// Entry and liquidation. The one a line runs into lights while more is asked of it. Where their words would run
    /// into those of a line, or into a grip, they go and their own line stays.
    private func references(
        _ scale: Scale, width: CGFloat, against: AutoCloseDrag.Against?, lines: [AutoCloseSide: CGFloat]
    ) -> some View {
        let entryY = scale.y(ret(entry))
        let liquidationY = scale.y(ret(basis.liquidationPrice))
        let liquidationInk = isDanger ? dangerColor : Color.textPrimary
        let liquidation = NumberFormat.liquidationPrice(basis.liquidationPrice, direction: basis.direction)
        return ZStack(alignment: .topLeading) {
            Path { $0.addLines([CGPoint(x: 0, y: entryY), CGPoint(x: width, y: entryY)]) }
                .stroke(Color.textPrimary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            Rectangle().fill(liquidationInk.opacity(against == .liquidation ? 1 : 0.6))
                .frame(width: width, height: 1).offset(y: liquidationY)
            // On the side of its line the price is not.
            words(
                "Entry \(NumberFormat.price(entry))", .entry, beside: entryY,
                isAbove: scale.y(ret(basis.referencePrice)) > entryY, in: Room(width: width, lines: lines, scale: scale)
            )
            .foregroundStyle(Color.textSecondary)
            if NumberFormat.hasLiquidationPrice(basis.liquidationPrice) {
                words(
                    "Liquidation \(liquidation)", .liquidation, beside: liquidationY, isAbove: !isLong,
                    in: Room(width: width, lines: lines, scale: scale)
                )
                .foregroundStyle(
                    isDanger ? dangerColor : against == .liquidation ? Color.textPrimary : Color.textSecondary)
            }
        }
    }

    /// What stands around the words of a reference.
    private struct Room {
        let width: CGFloat
        let lines: [AutoCloseSide: CGFloat]
        let scale: Scale
    }

    private func words(_ text: String, _ name: Words, beside y: CGFloat, isAbove: Bool, in room: Room) -> some View {
        let height = Self.wordsHeight
        let above = y - 2 - height
        let below = y + 2
        let top = isAbove ? (above < 0 ? below : above) : (below + height > Self.plotHeight ? above : below)
        let isCovered = isCovered(top, right: Spacing.s12 + (widths[name] ?? 0), in: room)
        return Text(text).textStyle(.wideCaption).monospacedDigit().lineLimit(1)
            .frame(height: height)
            .padding(.trailing, Spacing.s4)
            .background(Color.bgRaised)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[name] = $0 }
            .offset(x: Spacing.s12, y: top)
            .opacity(isCovered ? 0 : 1)
            .animation(.easeOut(duration: 0.12), value: isCovered)
    }

    /// The words would run into those of a line that is moved, or into a grip.
    private func isCovered(_ top: CGFloat, right: CGFloat, in room: Room) -> Bool {
        let bottom = top + Self.wordsHeight
        let drag = AutoCloseDrag(basis: basis)
        return AutoCloseSide.allCases.contains { side in
            guard let place = place(side, drag) else { return false }
            let line = lineWordsTop(side, room.scale.y(ret(place)), room.scale)
            let left = room.width - Self.grips - (widths[.line(side)] ?? 0)
            if line <= bottom, line + Self.wordsHeight >= top, right >= left { return true }
            guard let grip = room.lines[side], right >= room.width - Self.gripRoom else { return false }
            return grip - Self.halfGrip <= bottom && grip + Self.halfGrip >= top
        }
    }

    /// The words of a line stand away from the entry; at the edges of the plot and at liquidation, on the side with
    /// room.
    private func lineWordsTop(_ side: AutoCloseSide, _ y: CGFloat, _ scale: Scale) -> CGFloat {
        let room = Self.wordsHeight + 12
        let liquidation = scale.y(ret(basis.liquidationPrice))
        let isAbove =
            if (side == .takeProfit) == isLong {
                y > room && (isLong || y > liquidation + room - 4)
            } else {
                y > (isLong ? liquidation - room + 4 : Self.plotHeight - room)
            }
        return isAbove ? y - 3 - Self.wordsHeight : y + 3
    }

    private func line(_ side: AutoCloseSide, at place: Decimal, scale: Scale, width: CGFloat) -> some View {
        let y = scale.y(ret(place))
        let isSet = value(side) != nil
        let isWrong = refused.contains(side)
        let ink = isSet && !isWrong ? Color.textPrimary : Color.textSecondary
        let result = AutoCloseForm.resultValue(at: place, basis).map { NumberFormat.signedDollars($0) }
        return ZStack(alignment: .topLeading) {
            if isSet {
                Rectangle().fill(Color.textPrimary.opacity(isWrong ? 0.6 : 1)).frame(width: width, height: 1)
                    .offset(y: y - 0.5)
            }
            HStack(spacing: 6) {
                Text(side.title)
                if isSet, !isWrong, let result { Text(result) }
            }
            .textStyle(.wideCaption)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(ink)
            .frame(height: Self.wordsHeight)
            .padding(.leading, 6)
            .background(Color.bgRaised.opacity(0.9))
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[.line(side)] = $0 }
            .frame(width: width - Self.grips, alignment: .trailing)
            .offset(y: lineWordsTop(side, y, scale))
            .accessibilityHidden(true)
        }
    }

    private func grip(_ side: AutoCloseSide, at place: Decimal, drag: AutoCloseDrag) -> some View {
        let isSet = value(side) != nil
        return Grip(isSet: isSet, isHeld: held?.side == side)
            .opacity(isEnabled ? 1 : 0.4)
            .accessibilityElement()
            .accessibilityLabel("\(side.title) line")
            .accessibilityValue(isSet ? spoken(place) : "Not set")
            .accessibilityAdjustableAction { adjust(side, place, isSet: isSet, up: $0 == .increment, drag) }
            .accessibilityIdentifier("autoClose.\(side.key).line")
    }

    private func spoken(_ price: Decimal) -> String {
        let ret = AutoCloseForm.returnOnMargin(atPrice: price, basis).rounded(scale: 4)
        return [NumberFormat.price(price), AutoCloseForm.returnText(ret), AutoCloseForm.result(at: price, basis)]
            .compactMap(\.self).joined(separator: ", ")
    }

    /// VoiceOver moves a line one step at a time; the first move takes an unset line where it waits.
    private func adjust(_ side: AutoCloseSide, _ place: Decimal, isSet: Bool, up: Bool, _ drag: AutoCloseDrag) {
        guard isEnabled, let step = isSet ? drag.next(side, from: place, up: up) : drag.rest(side) else { return }
        ask(side, Double(step) * 0.05, drag)
    }
}

/// What the finger holds a line by: solid once the line is set.
private struct Grip: View {
    let isSet: Bool
    let isHeld: Bool

    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in
                Rectangle().fill(isSet ? Color.bgCanvas : Color.textSecondary).frame(width: 12, height: 1)
            }
        }
        .frame(width: 40, height: 24)
        .background(isSet ? Color.textPrimary : Color.bgRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(isSet ? .clear : Color.textSecondary, lineWidth: 1))
        .scaleEffect(isHeld ? 1.12 : 1)
        .animation(.easeOut(duration: 0.1), value: isHeld)
    }
}

extension AutoCloseSide {
    var title: String { self == .takeProfit ? "Take profit" : "Stop loss" }
    var key: String { self == .takeProfit ? "tp" : "sl" }
}
