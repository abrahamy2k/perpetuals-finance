import Foundation

extension RiskAssessment {
    /// The state label with its threshold: `Caution · under 5% to liquidation`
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

    /// The short label for position rows, which already say "to liquidation" on the same line:
    /// `Caution · under 5%` or `Caution · over half lost`. VoiceOver keeps the full `label`.
    public var rowLabel: String? {
        switch state {
        case .safe: nil
        case .caution: reason == .bufferUnder50 ? "Caution \u{00B7} over half lost" : "Caution \u{00B7} under 5%"
        case .danger: "Danger"
        }
    }
}

extension RiskAssessment {
    /// The state under the meter. Its cause is there only when the figure beside it does not say it.
    public var meterLabel: String {
        if state == .danger, reason == .bufferUnder20 { return "Danger \u{00B7} over 80% lost" }
        return rowLabel ?? "Safe"
    }

    /// The state in full, as VoiceOver hears it: `Caution, under 5% to liquidation`.
    public var spokenState: String {
        let words = state == .danger ? meterLabel : label ?? "Safe"
        return words.replacingOccurrences(of: " \u{00B7}", with: ",")
    }

    /// The whole reading as one sentence: `4.3% to liquidation. Liquidation price $0.2118. Caution, under 5% to
    /// liquidation.` In Add margin the hollow marker cannot be heard, so it adds `Before, 4.3%.`
    public func sentence(
        distance: Decimal, liquidation: Decimal, direction: Direction, before: String? = nil
    ) -> String {
        let price = NumberFormat.liquidationPrice(liquidation, direction: direction)
        return NumberFormat.distancePercent(distance, liquidation: liquidation) + " to liquidation. "
            + (liquidation > 0 ? "Liquidation price \(price). " : "No liquidation price. ") + spokenState + "."
            + (before.map { " Before, \($0)." } ?? "")
    }
}

/// Add margin chips: the smallest whole dollar amount whose fresh recompute clears the band of
/// the target state. Leave Danger: buffer ≥ 25% and distance ≥ 2.5%. Reach Safe: buffer > 55% and distance ≥ 5.5%.
public enum AddMarginChips {
    public static let reachSafe = "Reach Safe"

    public struct Chip: Hashable, Sendable {
        public let title: String
        public let amount: Decimal
    }

    public static func chips(
        _ position: Position, markPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard
    ) -> [Chip] {
        let state = position.snapshot(markPrice: markPrice, rules: rules, riskRule: riskRule).assessment.state
        // Shown Reach Safe first, Leave Danger second; order is the only emphasis.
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

    /// The chips on screen: those of the price of now, and the chosen one at the amount it stands for, even when the
    /// price alone has changed the state meanwhile.
    public static func shown(_ chips: [Chip], chosen: Chip?) -> [Chip] {
        guard let chosen else { return chips }
        guard let index = chips.firstIndex(where: { $0.title == chosen.title }) else {
            return chosen.title == reachSafe ? [chosen] + chips : chips + [chosen]
        }
        var shown = chips
        shown[index] = chosen
        return shown
    }

    /// A chosen chip keeps its promise: when the price moves and its amount no longer gets there, it goes up to the
    /// next one that does. It never goes down.
    public static func following(_ chosen: Chip, _ chips: [Chip]) -> Chip {
        chips.first { $0.title == chosen.title && $0.amount > chosen.amount } ?? chosen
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
    /// The second position notice, count aware: `This opens a second SOL long.` with one open, and
    /// `You have 2 SOL longs. This opens another.` with two or more.
    public static func secondPosition(base: String, direction: Direction, count: Int = 1) -> String {
        count >= 2
            ? "You have \(count) \(base) \(direction.rawValue)s. This opens another."
            : "This opens a second \(base) \(direction.rawValue)."
    }

    /// Safe's rule, shown only under the Add margin preview when Reach Safe is chosen.
    public static let safeRule = "Safe needs at least 5.5% to liquidation and under 45% lost"

    /// `$27.00 added. Liquidation now $0.2087. PnL in dollars stays the same.`
    public static func marginAdded(amount: Decimal, liquidation: Decimal, direction: Direction) -> String {
        added(amount, liquidation: liquidation, direction: direction) + " PnL in dollars stays the same."
    }

    /// `$27.00 added. Liquidation now $0.2087.`, or `$27.00 added.` when there is no such price any more.
    static func added(_ amount: Decimal, liquidation: Decimal, direction: Direction) -> String {
        let text = "\(NumberFormat.dollars(amount)) added."
        guard liquidation > 0 else { return text }
        return text + " Liquidation now \(NumberFormat.liquidationPrice(liquidation, direction: direction))."
    }
}

/// Confirmation banners after a write that closes its sheet.
public enum ConfirmationBanner: Hashable, Sendable {
    case closedPart(share: Decimal, returned: Decimal)
    case fundsAdded(amount: Decimal)
    case orderCancelled(amount: Decimal)
    case autoCloseSet
    case autoCloseRemoved
    case marginAdded(String)
    /// A pending write resolved: filled confirms; rejected and not sent are outcomes.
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
            return "Closed \(CloseEstimate.shareText(share)). \(NumberFormat.dollars(returned)) back to available."
        case .fundsAdded(let amount): return "\(NumberFormat.dollars(amount)) added."
        case .orderCancelled(let amount): return "Order cancelled. \(NumberFormat.dollars(amount)) back to available."
        case .autoCloseSet: return "Auto close set."
        case .autoCloseRemoved: return "Auto close removed."
        case .marginAdded(let text): return text
        case .pendingResolved(let text, _): return text
        }
    }
}

/// The Add margin preview text: the card's two lines, then the Leverage and State
/// rows, then Safe's rule under the card when Reach Safe is chosen.
public struct AddMarginPreviewCopy: Hashable, Sendable {
    /// Line 1, `2.9% to liquidation`, never broken inside the phrase.
    public let distanceLine: String
    /// Line 2, the after label on its own line, short because line 1 says "to liquidation"; `nil` at Safe.
    public let stateLine: String?
    /// `Liquidation at $0.2087`.
    public let liquidationLine: String?
    /// `10X → 8.8X`.
    public let leverageRow: String
    /// `Danger → Caution · under 5%`: row labels, so Caution keeps its threshold; Safe is the plain word.
    public let stateRow: String
    /// The two halves of the State row, each drawn in its own state's style (Danger keeps triangle and colour).
    public let stateBefore: String
    public let stateAfter: String
    /// Safe's rule, only with Reach Safe chosen.
    public let safeRule: String?

    public init(_ result: AddMarginResult, reachSafeChosen: Bool) {
        let after = result.after
        distanceLine =
            NumberFormat.distancePercent(
                after.risk.distanceToLiquidation, liquidation: after.liquidationPrice) + " to liquidation"
        stateLine = after.assessment.rowLabel
        liquidationLine = NumberFormat.liquidationLine(after.liquidationPrice, direction: result.position.direction)
        leverageRow =
            NumberFormat.effectiveLeverage(result.before.effectiveLeverage) + " \u{2192} "
            + NumberFormat.effectiveLeverage(after.effectiveLeverage)
        stateBefore = result.before.assessment.rowLabel ?? "Safe"
        stateAfter = after.assessment.rowLabel ?? "Safe"
        stateRow = stateBefore + " \u{2192} " + stateAfter
        safeRule = reachSafeChosen ? TicketCopy.safeRule : nil
    }
}

/// A figure of a position before and after it changed.
public struct FigureChange: Hashable, Sendable, Identifiable {
    public let name: String
    public let before: String
    public let after: String
    public var id: String { name }
}

/// The Add margin result: the room coming back on one line,
/// "4.3% → 6.9% to liquidation", each figure in its state's style, then the headline, the rows and the note.
public struct AddMarginResultCopy: Hashable, Sendable {
    public let beforeFigure: String
    public let afterFigure: String
    /// `4.3% → 6.9% to liquidation`.
    public let changeLine: String
    /// `$50.00 added. Liquidation now $0.2060.`
    public let headline: String
    /// `PnL in dollars stays the same. Return % now uses $250.00 of margin.`
    public let note: String
    public let marginRow: String
    public let leverageRow: String
    public let stateRow: String
    /// Margin, leverage and liquidation price, as the screen lists them.
    public let changes: [FigureChange]
    /// What the screen does not write and VoiceOver says.
    public let spoken: String

    public init(amount: Decimal, before: PositionSnapshot, after: PositionSnapshot) {
        beforeFigure = NumberFormat.distancePercent(
            before.risk.distanceToLiquidation, liquidation: before.liquidationPrice)
        afterFigure = NumberFormat.distancePercent(
            after.risk.distanceToLiquidation, liquidation: after.liquidationPrice)
        changeLine = "\(beforeFigure) \u{2192} \(afterFigure) to liquidation"
        headline = TicketCopy.added(
            amount, liquidation: after.liquidationPrice, direction: after.position.direction)
        let direction = after.position.direction
        spoken = TicketCopy.marginAdded(amount: amount, liquidation: after.liquidationPrice, direction: direction)
        changes = [
            FigureChange(
                name: "Margin", before: NumberFormat.dollars(before.position.margin),
                after: NumberFormat.dollars(after.position.margin)),
            FigureChange(
                name: "Leverage", before: NumberFormat.effectiveLeverage(before.effectiveLeverage),
                after: NumberFormat.effectiveLeverage(after.effectiveLeverage)),
            FigureChange(
                name: "Liquidation price",
                before: NumberFormat.liquidationPrice(before.liquidationPrice, direction: direction),
                after: NumberFormat.liquidationPrice(after.liquidationPrice, direction: direction)),
        ]
        note =
            "PnL in dollars stays the same. Return % now uses \(NumberFormat.dollars(after.position.margin)) of margin."
        marginRow =
            NumberFormat.dollars(before.position.margin) + " \u{2192} " + NumberFormat.dollars(after.position.margin)
        leverageRow =
            NumberFormat.effectiveLeverage(before.effectiveLeverage) + " \u{2192} "
            + NumberFormat.effectiveLeverage(after.effectiveLeverage)
        stateRow = (before.assessment.rowLabel ?? "Safe") + " \u{2192} " + (after.assessment.rowLabel ?? "Safe")
    }
}
