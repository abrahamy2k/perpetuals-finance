import Foundation

/// Auto close by hand: each line rests on a round return, 5% apart, so a drag moves in whole steps. The rules for a
/// typed price decide how far a line may go, and what is shown is always the price the step rounds to. Anything in
/// between is typed.
public enum AutoCloseSide: Hashable, Sendable, CaseIterable {
    case takeProfit
    case stopLoss
}

/// How far each line may go and where a finger puts it, for one position at the price of now.
public struct AutoCloseDrag: Sendable {
    public static let step = Decimal.exact("0.05")
    /// The price is so near liquidation that no step fits a stop loss between them.
    public static let noStopFits = "Too close to drag a stop loss. Type it."
    /// The most a position can lose is its margin.
    private static let bottom = -20

    public enum Against: Hashable, Sendable {
        case liquidation
        case current
    }

    /// The step under a finger, held inside the range, and why it was held.
    public struct Stop: Hashable, Sendable {
        public let step: Int
        public let against: Against?
        public let reason: String?
    }

    public let basis: AutoCloseBasis
    /// The highest step on the scale: +100%, or 50% past a gain that is already near it, in jumps of 25% so the scale
    /// does not creep with the price.
    public let top: Int
    /// Where each line may rest. Nothing when no step fits, as for a stop on a position almost at liquidation.
    public let ranges: [AutoCloseSide: ClosedRange<Int>]

    public init(basis: AutoCloseBasis) {
        self.basis = basis
        let now = Self.steps(at: basis.referencePrice, basis)
        top = max(20, Int(((now + 10) / 5).rounded(.up)) * 5)
        var ranges: [AutoCloseSide: ClosedRange<Int>] = [:]
        for side in AutoCloseSide.allCases {
            let fits = (Self.bottom...top).filter { Self.allows(side, $0, basis) }
            if let low = fits.first, let high = fits.last { ranges[side] = low...high }
        }
        self.ranges = ranges
    }

    public func price(at step: Int) -> Decimal { Self.price(at: step, basis) }

    /// The step for a return under the finger. A take profit at the top of the scale is held with no reason: a higher
    /// one is typed.
    public func stop(_ side: AutoCloseSide, target: Double) -> Stop? {
        guard let range = ranges[side] else { return nil }
        let wanted = Int((min(max(target, -100), 100) * 20).rounded())
        let step = min(max(wanted, range.lowerBound), range.upperBound)
        if wanted == step || (side == .takeProfit && wanted > step) {
            return Stop(step: step, against: nil, reason: nil)
        }
        let below = wanted < step
        let against: Against = side == .stopLoss && below ? .liquidation : .current
        // The first step that is refused, so the reason holds still while the finger goes on.
        let refused = price(at: step + (below ? -1 : 1))
        let issue =
            Self.issue(side, refused, basis)
            ?? (against == .liquidation ? .stopLossBeyondLiquidation(liquidationPrice: basis.liquidationPrice) : nil)
        return Stop(step: step, against: against, reason: issue.flatMap { AutoCloseForm.message(for: $0, basis) })
    }

    /// The next step whose price is another price, for VoiceOver's adjust. At high leverage several steps round to
    /// the same one.
    public func next(_ side: AutoCloseSide, from value: Decimal, up: Bool) -> Int? {
        guard let range = ranges[side] else { return nil }
        let at = Self.steps(at: value, basis)
        let from = AutoCloseForm.returnOnMargin(atPrice: value, basis)
        var step = Int(up ? at.rounded(.down) : at.rounded(.up))
        repeat {
            step += up ? 1 : -1
            let ret = AutoCloseForm.returnOnMargin(atPrice: price(at: step), basis)
            if up ? ret > from : ret < from { break }
        } while up ? step < range.upperBound : step > range.lowerBound
        return min(max(step, range.lowerBound), range.upperBound)
    }

    /// Where a line that is not set waits: near the entry, on its own side, two steps clear of the current price.
    public func rest(_ side: AutoCloseSide) -> Int? {
        ranges[side].map { range in
            side == .takeProfit
                ? min(range.upperBound, max(2, range.lowerBound + 2))
                : max(range.lowerBound, min(-2, range.upperBound - 2))
        }
    }

    private static func price(at step: Int, _ basis: AutoCloseBasis) -> Decimal {
        AutoCloseForm.price(forReturn: Self.step * Decimal(step), basis)
    }

    private static func steps(at price: Decimal, _ basis: AutoCloseBasis) -> Double {
        NSDecimalNumber(decimal: AutoCloseForm.returnOnMargin(atPrice: price, basis) / step).doubleValue
    }

    private static func issue(_ side: AutoCloseSide, _ price: Decimal, _ basis: AutoCloseBasis) -> TicketIssue? {
        let set = side == .takeProfit ? AutoClose(takeProfit: price) : AutoClose(stopLoss: price)
        return AutoCloseForm.issues(set, basis).first
    }

    private static func allows(_ side: AutoCloseSide, _ step: Int, _ basis: AutoCloseBasis) -> Bool {
        let price = price(at: step, basis)
        // A short at low leverage reaches zero before its return runs out: there is no price past it.
        guard price > 0, issue(side, price, basis) == nil else { return false }
        // A stop that reads the same as the liquidation price beside it would look like one that is set on it.
        let liquidation = NumberFormat.liquidationPrice(basis.liquidationPrice, direction: basis.direction)
        return side == .takeProfit || NumberFormat.price(price) != liquidation
    }
}
