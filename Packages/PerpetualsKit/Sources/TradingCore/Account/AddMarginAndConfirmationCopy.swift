import Foundation

extension RiskAssessment {
    /// The state label with its threshold (flows.md §3): `Caution · under 5% to liquidation`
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
/// the target state. Leave Danger: buffer ≥ 25% and distance ≥ 2.5%. Clear warning: buffer > 55% and
/// distance ≥ 5.5%.
public enum AddMarginChips {
    public struct Chip: Hashable, Sendable {
        public let title: String
        public let amount: Decimal
    }

    /// A chosen chip follows the price up and never takes the amount back down.
    public static func following(_ chips: [Chip], chosen: Chip?) -> [Chip] {
        guard let chosen else { return chips }
        var chips = chips
        guard let index = chips.firstIndex(where: { $0.title == chosen.title }) else {
            chips.insert(chosen, at: chosen.title == reachSafe ? 0 : chips.count)
            return chips
        }
        if chips[index].amount < chosen.amount { chips[index] = chosen }
        return chips
    }

    public static let reachSafe = "Clear warning"

    public static func chips(
        _ position: Position, markPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard
    ) -> [Chip] {
        let state = position.snapshot(markPrice: markPrice, rules: rules, riskRule: riskRule).assessment.state
        // Shown Clear warning first, Leave Danger second (flows.md §7, v2.4); order is the only emphasis.
        var chips: [Chip] = []
        if state != .safe,
            let amount = smallest(
                position, markPrice, rules,
                clears: { buffer, distance in
                    buffer > riskRule.bufferSafeAbove + riskRule.bufferBand
                        && distance >= riskRule.distanceCautionBelow + riskRule.distanceBand
                })
        {
            chips.append(Chip(title: reachSafe, amount: amount))
        }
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
        return chips
    }

    private static func smallest(
        _ position: Position, _ mark: Decimal, _ rules: TradingRules, clears: (Decimal, Decimal) -> Bool
    ) -> Decimal? {
        let limit = NSDecimalNumber(decimal: position.size - position.margin).intValue
        func isEnough(_ dollars: Int) -> Bool {
            var moved = position
            moved.margin += Decimal(dollars)
            let risk = moved.snapshot(markPrice: mark, rules: rules).risk
            return clears(risk.bufferLeft, risk.distanceToLiquidation)
        }
        guard limit >= 1, isEnough(limit) else { return nil }
        // More margin never leaves less room, so the first amount that is enough is found by halves.
        var (short, enough) = (0, limit)
        while enough - short > 1 {
            let middle = (short + enough) / 2
            if isEnough(middle) { enough = middle } else { short = middle }
        }
        return Decimal(enough)
    }
}

extension TicketCopy {
    /// The second position notice (T1 and T4), count aware (v2.4): one open reads "This opens a second SOL
    /// long."; two or more read "You have 2 SOL longs. This opens another."
    public static func secondPosition(base: String, direction: Direction, count: Int = 1) -> String {
        count >= 2
            ? "You have \(count) \(base) \(direction.rawValue)s. This opens another."
            : "This opens a second \(base) \(direction.rawValue)."
    }

    /// What clears every warning, shown only under the Add margin preview when Clear warning is chosen.
    public static let safeRule = "To clear the warning: at least 5.5% to liquidation and under 45% lost"

    /// `$27.00 added. Liquidation now $0.2087. PnL in dollars stays the same.`
    public static func marginAdded(amount: Decimal, liquidation: Decimal, direction: Direction) -> String {
        "\(NumberFormat.dollars(amount)) added. "
            + (NumberFormat.hasLiquidationPrice(liquidation)
                ? "Liquidation now \(NumberFormat.liquidationPrice(liquidation, direction: direction)). "
                : "No liquidation price now. ")
            + "PnL in dollars stays the same."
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
    /// A pending write resolved (flows.md §6 v2.5): filled confirms; rejected and not sent are outcomes.
    case pendingResolved(String, isConfirmation: Bool)

    /// Outcome banners (rejected, not sent) take the info glyph and hold 6 s; confirmations hold 4 s.
    public var isOutcome: Bool {
        if case .pendingResolved(_, let isConfirmation) = self { return !isConfirmation }
        return false
    }

    /// Longer lines hold longer: 6 s for any pending resolution, 4 s otherwise.
    public var holdSeconds: Int {
        if case .pendingResolved = self { return 6 }
        return 4
    }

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
        case .pendingResolved(let text, _): return text
        }
    }
}

/// The Add margin preview text (flows.md §5 F and §7, v2.4): the card's two lines, then the Leverage and State
/// rows, then the rule under the card when Clear warning is chosen.
public struct AddMarginPreviewCopy: Hashable, Sendable {
    /// Line 1, `2.9% to liquidation`, never broken inside the phrase.
    public let distanceLine: String
    /// Line 2, the short after label on its own line, since line 1 says to liquidation; `nil` at Safe.
    public let stateLine: String?
    /// `Liquidation at $0.2087`.
    public let liquidationLine: String
    /// `10X → 8.8X`.
    public let leverageRow: String
    /// `Danger → Caution · under 5%`: row labels, so Caution keeps its threshold; with none it reads `No warning`.
    public let stateRow: String
    /// The two halves of the State row, each drawn in its own state's style (Danger keeps triangle and colour).
    public let stateBefore: String
    public let stateAfter: String
    /// What clears every warning, only with Clear warning chosen.
    public let safeRule: String?

    public init(_ result: AddMarginResult, reachSafeChosen: Bool) {
        let after = result.after
        distanceLine =
            NumberFormat.distance(after.risk.distanceToLiquidation, liquidation: after.liquidationPrice)
            + " to liquidation"
        stateLine = after.assessment.rowLabel
        liquidationLine =
            NumberFormat.liquidationSentence(after.liquidationPrice, direction: result.position.direction)
        leverageRow =
            NumberFormat.effectiveLeverage(result.before.effectiveLeverage) + " \u{2192} "
            + NumberFormat.effectiveLeverage(after.effectiveLeverage)
        stateBefore = result.before.assessment.rowLabel ?? TicketCopy.noWarning
        stateAfter = after.assessment.rowLabel ?? TicketCopy.noWarning
        stateRow = stateBefore + " \u{2192} " + stateAfter
        safeRule = reachSafeChosen ? TicketCopy.safeRule : nil
    }
}

/// The Add margin result (flows.md §5 F): the room coming back on one line,
/// "4.3% → 6.9% to liquidation", each figure in its state's style, then the headline, the rows and the note.
public struct AddMarginResultCopy: Hashable, Sendable {
    public let beforeFigure: String
    public let afterFigure: String
    /// `4.3% → 6.9% to liquidation`.
    public let changeLine: String
    /// `$50.00 added. Liquidation now $0.2060.`
    public let headline: String
    /// `PnL in dollars stays the same.`
    public let note: String
    public let marginRow: String
    public let leverageRow: String
    public let liquidationRow: String
    public let stateRow: String

    public init(amount: Decimal, before: PositionSnapshot, after: PositionSnapshot) {
        beforeFigure = NumberFormat.distance(
            before.risk.distanceToLiquidation, liquidation: before.liquidationPrice)
        afterFigure = NumberFormat.distance(
            after.risk.distanceToLiquidation, liquidation: after.liquidationPrice)
        changeLine = "\(beforeFigure) \u{2192} \(afterFigure) to liquidation"
        headline =
            "\(NumberFormat.dollars(amount)) added. "
            + (NumberFormat.hasLiquidationPrice(after.liquidationPrice)
                ? "Liquidation now "
                    + "\(NumberFormat.liquidationPrice(after.liquidationPrice, direction: after.position.direction))."
                : "No liquidation price now.")
        note =
            "PnL in dollars stays the same."
        marginRow =
            NumberFormat.dollars(before.position.margin) + " \u{2192} " + NumberFormat.dollars(after.position.margin)
        leverageRow =
            NumberFormat.effectiveLeverage(before.effectiveLeverage) + " \u{2192} "
            + NumberFormat.effectiveLeverage(after.effectiveLeverage)
        liquidationRow =
            NumberFormat.liquidationRow(before.liquidationPrice, direction: before.position.direction) + " \u{2192} "
            + NumberFormat.liquidationRow(after.liquidationPrice, direction: after.position.direction)
        stateRow =
            (before.assessment.rowLabel ?? TicketCopy.noWarning) + " \u{2192} "
            + (after.assessment.rowLabel ?? TicketCopy.noWarning)
    }
}
