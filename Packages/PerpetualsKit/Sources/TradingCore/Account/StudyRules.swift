import Foundation

extension RiskAssessment {
    /// The state label with its threshold (flows.md §3, Abraham, 21 Dec 2026): `Caution · under 5% to liquidation`
    /// or `Caution · lost over half of what it can lose`. Danger reads `Danger`; Safe has no label (`nil`).
    public var label: String? {
        switch state {
        case .safe: nil
        case .caution:
            reason == .bufferUnder50
                ? "Caution \u{00B7} lost over half of what it can lose" : "Caution \u{00B7} under 5% to liquidation"
        case .danger: "Danger"
        }
    }

    /// The short label for position rows (flows.md v2.3), which already say "to liquidation" on the same line:
    /// `Caution · under 5%` or `Caution · over half lost`. VoiceOver keeps the full `label`.
    public var rowLabel: String? {
        switch state {
        case .safe: nil
        case .caution: reason == .bufferUnder50 ? "Caution \u{00B7} over half lost" : "Caution \u{00B7} under 5%"
        case .danger: "Danger"
        }
    }
}

/// Add margin chips (flows.md §7): the smallest whole dollar amount whose fresh recompute clears the band of
/// the target state. Leave Danger: buffer ≥ 25% and distance ≥ 2.5%. Reach Safe: buffer > 55% and distance ≥ 5.5%.
public enum AddMarginChips {
    public struct Chip: Hashable, Sendable {
        public let title: String
        public let amount: Decimal
    }

    public static func chips(
        _ position: Position, markPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard
    ) -> [Chip] {
        let state = position.snapshot(markPrice: markPrice, rules: rules, riskRule: riskRule).assessment.state
        var chips: [Chip] = []
        if state == .danger,
            let amount = smallest(
                position, markPrice, rules,
                clears: { buffer, distance in
                    buffer >= riskRule.bufferDangerBelow + riskRule.bufferBand
                        && distance >= riskRule.distanceDangerBelow + riskRule.distanceBand
                })
        {
            chips.append(Chip(title: "Leave Danger", amount: amount))
        }
        if state != .safe,
            let amount = smallest(
                position, markPrice, rules,
                clears: { buffer, distance in
                    buffer > riskRule.bufferSafeAbove + riskRule.bufferBand
                        && distance >= riskRule.distanceCautionBelow + riskRule.distanceBand
                })
        {
            chips.append(Chip(title: "Reach Safe", amount: amount))
        }
        return chips
    }

    private static func smallest(
        _ position: Position, _ mark: Decimal, _ rules: TradingRules, clears: (Decimal, Decimal) -> Bool
    ) -> Decimal? {
        let limit = NSDecimalNumber(decimal: position.size - position.margin).intValue
        guard limit >= 1 else { return nil }
        for dollars in 1...limit {
            var moved = position
            moved.margin += Decimal(dollars)
            let risk = moved.snapshot(markPrice: mark, rules: rules).risk
            if clears(risk.bufferLeft, risk.distanceToLiquidation) { return Decimal(dollars) }
        }
        return nil
    }
}

extension TicketCopy {
    /// The second position notice (T1 and T4).
    public static func secondPosition(base: String, direction: Direction) -> String {
        "You already have a \(base) \(direction.rawValue). This opens a second position."
    }

    /// `$50.00 added. Liquidation now $0.2060. Return is now measured on $250.00 of margin.`
    public static func marginAdded(
        amount: Decimal, liquidation: Decimal, direction: Direction, margin: Decimal
    ) -> String {
        "\(NumberFormat.dollars(amount)) added. Liquidation now "
            + "\(NumberFormat.liquidationPrice(liquidation, direction: direction)). "
            + "Return is now measured on \(NumberFormat.dollars(margin)) of margin."
    }
}

/// Confirmation banners after a write that closes its sheet (flows.md §6 and §8).
public enum ConfirmationBanner: Hashable, Sendable {
    case closedPart(share: Decimal, returned: Decimal)
    case fundsAdded(amount: Decimal)
    case orderCancelled(amount: Decimal)
    case autoCloseSet
    case autoCloseRemoved
    case marginAdded(String)

    public var text: String {
        switch self {
        case .closedPart(let share, let returned):
            let percent = NumberFormat.fixedPlain((share * 100).rounded(scale: 0), scale: 0)
            return "Closed \(percent)%. \(NumberFormat.dollars(returned)) back to available."
        case .fundsAdded(let amount): return "\(NumberFormat.dollars(amount)) added."
        case .orderCancelled(let amount): return "Order cancelled. \(NumberFormat.dollars(amount)) back to available."
        case .autoCloseSet: return "Auto close set."
        case .autoCloseRemoved: return "Auto close removed."
        case .marginAdded(let text): return text
        }
    }
}
