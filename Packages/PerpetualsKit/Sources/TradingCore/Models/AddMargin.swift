import Foundation

/// A reason margin cannot be added.
public enum AddMarginIssue: Hashable, Sendable {
    case aboveAvailable(available: Decimal)
    /// The margin would exceed the size (effective leverage under 1X). Carries the most that can be added.
    case aboveSize(maximum: Decimal)
}

/// The add margin sheet: `M' = M + A`; size and quantity unchanged; the liquidation price moves away.
public enum AddMarginState: Hashable, Sendable {
    /// Nothing typed yet.
    case empty
    case valid(AddMarginResult)
    case invalid(AddMarginResult, issues: [AddMarginIssue])

    public var result: AddMarginResult? {
        switch self {
        case .empty: nil
        case .valid(let result), .invalid(let result, _): result
        }
    }

    public var issues: [AddMarginIssue] {
        if case .invalid(_, let issues) = self { return issues }
        return []
    }

    /// `You can add up to $280.00.`
    public static func aboveSizeText(maximum: Decimal) -> String {
        "You can add up to \(NumberFormat.dollars(maximum))."
    }

    /// What to say of an amount that cannot be added. The most the position takes comes first: adding funds would not
    /// solve that one.
    public var message: String? {
        for case .aboveSize(let maximum) in issues { return Self.aboveSizeText(maximum: maximum) }
        return issues.isEmpty ? nil : Self.aboveAvailableText
    }

    public static let aboveAvailableText = "More than you have available."

    /// Solved by adding funds: the amount fits the position and is above available.
    public var needsFunds: Bool {
        let above = issues.map { if case .aboveAvailable = $0 { true } else { false } }
        return !above.isEmpty && !above.contains(false)
    }

    /// Evaluates adding `amount` to a position at the current mark price.
    public static func evaluate(
        _ position: Position,
        amount: Decimal,
        available: Decimal,
        markPrice: Decimal,
        rules: TradingRules
    ) -> AddMarginState {
        guard amount > 0 else { return .empty }
        var issues: [AddMarginIssue] = []
        if amount > available {
            issues.append(.aboveAvailable(available: available))
        }
        var updated = position
        updated.margin = position.margin + amount
        if updated.margin > position.size {
            issues.append(.aboveSize(maximum: position.size - position.margin))
        }
        let result = AddMarginResult(
            position: updated,
            before: position.snapshot(markPrice: markPrice, rules: rules),
            after: updated.snapshot(markPrice: markPrice, rules: rules)
        )
        return issues.isEmpty ? .valid(result) : .invalid(result, issues: issues)
    }
}

/// The position and its readings before and after margin is added.
public struct AddMarginResult: Hashable, Sendable {
    public let position: Position
    public let before: PositionSnapshot
    /// Read fresh: a user action does not go through the hysteresis band.
    public let after: PositionSnapshot

    public init(position: Position, before: PositionSnapshot, after: PositionSnapshot) {
        self.position = position
        self.before = before
        self.after = after
    }
}
