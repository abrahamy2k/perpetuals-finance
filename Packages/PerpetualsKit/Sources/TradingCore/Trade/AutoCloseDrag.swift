import Foundation

public enum AutoCloseSide: Hashable, Sendable, CaseIterable {
    case takeProfit
    case stopLoss

    public var title: String { self == .takeProfit ? "Take profit" : "Stop loss" }
}

/// Auto close by hand: each line rests on a round return, 5% apart, so a drag moves in whole steps. The rules for a
/// typed price decide how far a line may go, and what is shown is always the price the step rounds to. Anything in
/// between is typed. Mirrors the web core.
public enum AutoCloseDrag {
    public static let returnStep = Decimal.exact("0.05")
    /// The most a position can lose is its margin.
    private static let bottomStep = -20
    /// The scale reaches the largest take profit chip, +100%, or 50% past a gain that is already near it.
    private static let lowestTop = 20
    private static let room = 10
    /// A higher top comes in jumps of 25%, so the scale does not creep with the price.
    private static let jump = 5

    /// The line the finger ran into.
    public enum Limit: Hashable, Sendable {
        case liquidation
        case current
    }

    /// What was asked of a line last, as a return. Where it stops, and why, is worked out at the price of now.
    public struct Ask: Hashable, Sendable {
        public let side: AutoCloseSide
        let target: Double
    }

    public struct Stop: Hashable, Sendable {
        public let step: Int
        /// Set when the finger asks for more than the rules allow, with what they say.
        public let against: Limit?
        public let reason: String?
    }

    public static func price(atStep step: Int, _ basis: AutoCloseBasis) -> Decimal {
        AutoCloseForm.price(forReturn: returnStep * Decimal(step), basis)
    }

    /// How many steps a price is from the entry, whole or not.
    private static func steps(at price: Decimal, _ basis: AutoCloseBasis) -> Double {
        Decimal.settled(AutoCloseForm.returnOnMargin(atPrice: price, basis) / returnStep).asDouble
    }

    /// The highest step on the scale at the current price.
    public static func topStep(_ basis: AutoCloseBasis) -> Int {
        let wanted = (steps(at: basis.referencePrice, basis) + Double(room)) / Double(jump)
        return max(lowestTop, Int(wanted.rounded(.up)) * jump)
    }

    private static func issue(_ side: AutoCloseSide, at price: Decimal, _ basis: AutoCloseBasis) -> TicketIssue? {
        let form = side == .takeProfit ? AutoClose(takeProfit: price) : AutoClose(stopLoss: price)
        if let issue = AutoCloseForm.issues(form, basis).first { return issue }
        // A stop that reads as the liquidation price is not a stop.
        let liquidation = NumberFormat.liquidationPrice(basis.liquidationPrice, direction: basis.direction)
        guard side == .stopLoss, NumberFormat.price(price) == liquidation else { return nil }
        return .stopLossBeyondLiquidation(liquidationPrice: basis.liquidationPrice)
    }

    /// Where the line may rest: a take profit on the far side of the current price, a stop loss between the current
    /// price and liquidation. The entry is no limit: a stop past it keeps part of a gain. Nothing when no step fits,
    /// as for a stop on a position that has almost reached its liquidation price.
    public static func range(_ side: AutoCloseSide, _ basis: AutoCloseBasis) -> ClosedRange<Int>? {
        let allowed = (bottomStep...topStep(basis)).filter { step in
            let price = price(atStep: step, basis)
            // A short at low leverage reaches zero before its return runs out: there is no price past it.
            return price > 0 && issue(side, at: price, basis) == nil
        }
        guard let low = allowed.first, let high = allowed.last else { return nil }
        return low...high
    }

    /// The step nearest to a return. Halves go up, as on web.
    static func step(nearest target: Double) -> Int {
        Int((target / returnStep.asDouble + 0.5).rounded(.down))
    }

    /// Where a line stops, held inside its range, and why it was held. Nothing when no step fits.
    public static func stop(_ ask: Ask, _ basis: AutoCloseBasis) -> Stop? {
        range(ask.side, basis).map { stop(ask.side, at: ask.target, basis, in: $0) }
    }

    /// The step for a return under the finger, held inside the range, and why it was held.
    static func stop(
        _ side: AutoCloseSide, at target: Double, _ basis: AutoCloseBasis, in range: ClosedRange<Int>
    ) -> Stop {
        let wanted = step(nearest: target)
        let step = min(range.upperBound, max(range.lowerBound, wanted))
        // Inside the range, or a take profit at the top of the scale: a higher one is typed.
        if wanted == step || (side == .takeProfit && wanted > step) {
            return Stop(step: step, against: nil, reason: nil)
        }
        // The first step that is refused, so the reason holds still while the finger goes on.
        let refused = price(atStep: step + (wanted > step ? 1 : -1), basis)
        return Stop(
            step: step,
            against: side == .stopLoss && wanted < step ? .liquidation : .current,
            reason: issue(side, at: refused, basis).flatMap { AutoCloseForm.message(for: $0, basis) })
    }

    /// Where a line that is not set waits: near the entry, on its own side, two steps clear of the current price.
    public static func restStep(_ side: AutoCloseSide, in range: ClosedRange<Int>) -> Int {
        side == .takeProfit
            ? min(range.upperBound, max(2, range.lowerBound + 2)) : max(range.lowerBound, min(-2, range.upperBound - 2))
    }

    /// Said when a stop has no step to rest on, as close to liquidation.
    public static let noStep = "Too close to drag a stop loss. Type it."

    /// One adjustment, as VoiceOver asks for it: up is a higher return. It goes to the next step whose price is another
    /// price, since at high leverage several steps can round to the same one. A line that is not set takes the step it
    /// waits on.
    public static func adjusted(
        _ side: AutoCloseSide, from value: Decimal?, up: Bool, _ basis: AutoCloseBasis, in range: ClosedRange<Int>
    ) -> Ask {
        guard let value else { return ask(side, step: restStep(side, in: range)) }
        let from = steps(at: value, basis)
        func isPast(_ step: Int) -> Bool {
            let at = steps(at: price(atStep: step, basis), basis)
            return up ? at > from : at < from
        }
        let move = up ? 1 : -1
        var step = Int(from.rounded(up ? .down : .up)) + move
        while up ? step < range.upperBound : step > range.lowerBound, !isPast(step) { step += move }
        return ask(side, step: step)
    }

    private static func ask(_ side: AutoCloseSide, step: Int) -> Ask {
        Ask(side: side, target: Double(step) * returnStep.asDouble)
    }
}

/// A finger on one of the lines. Touching a line changes nothing: it moves once the finger reaches another step, and
/// it never jumps to the finger.
public struct AutoCloseGrip: Hashable, Sendable {
    public let side: AutoCloseSide
    /// The return of the line, as it is drawn, when it was taken.
    private let start: Double
    private var hasMoved = false

    public init(side: AutoCloseSide, start: Double) {
        self.side = side
        self.start = start
    }

    /// The finger has moved by this much return since it landed. Nothing while the line has not left where it was.
    public mutating func move(by change: Double) -> AutoCloseDrag.Ask? {
        let target = start + change
        if !hasMoved, AutoCloseDrag.step(nearest: target) == AutoCloseDrag.step(nearest: start) { return nil }
        hasMoved = true
        return AutoCloseDrag.Ask(side: side, target: target)
    }
}

/// The still scale the lines move on: from liquidation, with room for its label, to the top step. Heights are shares of
/// the plot, 0 at its top. On a short the winning side is down, as the price is.
public struct AutoCloseScale: Hashable, Sendable {
    private let best: Double
    private let worst: Double
    private let isLong: Bool
    private let base: Double
    private let leverage: Double

    /// Room past the highest return for the whole grip, and past liquidation for its label. A take profit typed past
    /// the top waits at the edge.
    public init(_ basis: AutoCloseBasis) {
        best = AutoCloseDrag.returnStep.asDouble * Double(AutoCloseDrag.topStep(basis)) + 0.15
        worst = AutoCloseForm.returnOnMargin(atPrice: basis.liquidationPrice, basis).asDouble - 0.22
        isLong = basis.direction == .long
        base = basis.returnBase.asDouble
        leverage = basis.returnLeverage.asDouble
    }

    /// The height of a return, held inside the plot.
    public func share(ofReturn value: Double) -> Double {
        let fromBest = (best - value) / (best - worst)
        return min(max(isLong ? fromBest : 1 - fromBest, 0), 1)
    }

    public func share(ofPrice price: Double) -> Double {
        guard base > 0 else { return 0 }
        let move = price / base - 1
        return share(ofReturn: (isLong ? move : -move) * leverage)
    }

    public func share(ofPrice price: Decimal) -> Double { share(ofPrice: price.asDouble) }

    /// The return drawn at a height.
    public func returnValue(atShare share: Double) -> Double {
        best - (isLong ? share : 1 - share) * (best - worst)
    }
}

extension Decimal {
    fileprivate var asDouble: Double { NSDecimalNumber(decimal: self).doubleValue }
}
