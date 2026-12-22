import Foundation

/// What a new mark does to an open position (flows.md §3 and §6): liquidation first, then the stop loss
/// and the take profit, which trigger on the mark. A triggered auto close fills at its own price.
public enum Trigger: Hashable, Sendable {
    case liquidated(price: Decimal)
    case stopLoss(price: Decimal, estimate: CloseEstimate)
    case takeProfit(price: Decimal, estimate: CloseEstimate)

    public static func check(_ position: Position, mark: Decimal, rules: TradingRules) -> Trigger? {
        let now = position.snapshot(markPrice: mark, rules: rules)
        if now.isLiquidated { return .liquidated(price: now.liquidationPrice) }
        let long = position.direction == .long
        func estimate(at price: Decimal) -> CloseEstimate {
            position.snapshot(markPrice: price, rules: rules).closeEstimate(share: 1, rules: rules)
        }
        if let stop = position.autoClose.stopLoss, long ? mark <= stop : mark >= stop {
            return .stopLoss(price: stop, estimate: estimate(at: stop))
        }
        if let target = position.autoClose.takeProfit, long ? mark >= target : mark <= target {
            return .takeProfit(price: target, estimate: estimate(at: target))
        }
        return nil
    }
}

/// How a position ended, for P2's summary after it is gone.
public struct ClosedSummary: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case closed
        case liquidated
        case takeProfit
        case stopLoss
    }

    public let kind: Kind
    public let marketSymbol: String
    public let direction: Direction
    /// Result after fees; minus the margin when liquidated.
    public let result: Decimal
    public let returned: Decimal
    public let price: Decimal
    public let margin: Decimal
    /// Liquidated while prices were delayed, found when they came back.
    public var whileDelayed = false

    /// `Closed by take profit`, `Closed by stop loss`, `Liquidated` or `Closed`.
    public var title: String {
        switch kind {
        case .closed: "Closed"
        case .liquidated: "Liquidated"
        case .takeProfit: "Closed by take profit"
        case .stopLoss: "Closed by stop loss"
        }
    }

    /// The summary line under the title (flows.md §8).
    public var body: String {
        let side = direction == .long ? "long" : "short"
        let base = marketSymbol.replacingOccurrences(of: "-USD", with: "")
        switch kind {
        case .liquidated:
            let at = NumberFormat.liquidationPrice(price, direction: direction)
            return "\(base) \(side) was liquidated at \(at)\(whileDelayed ? " while prices were delayed" : ""). "
                + "You lost the \(NumberFormat.dollars(margin)) margin on this position. "
                + "Your other funds were not affected."
        default:
            let back = NumberFormat.dollars(returned)
            return "Result \(NumberFormat.signedDollars(result)) after fees. \(back) back to available."
        }
    }
}

/// Relative times for history rows, compact (flows.md v2.3): `Just now`, `12 min ago`, `2h ago`, `1d ago`, `3d ago`.
public enum RelativeTime {
    public static func text(_ at: Date, now: Date) -> String {
        let elapsed = max(0, now.timeIntervalSince(at))
        let hour: TimeInterval = 3_600
        let day = 24 * hour
        if elapsed < 60 { return "Just now" }
        if elapsed < hour { return "\(Int(elapsed / 60)) min ago" }
        if elapsed < day { return "\(Int(elapsed / hour))h ago" }
        return "\(Int(elapsed / day))d ago"
    }

    /// `Last updated 6 min ago.`: seconds under a minute, minutes after.
    public static func lastUpdated(_ at: Date, now: Date) -> String {
        let seconds = Int(max(0, now.timeIntervalSince(at)))
        return seconds < 60 ? "Last updated \(seconds) s ago." : "Last updated \(seconds / 60) min ago."
    }
}
