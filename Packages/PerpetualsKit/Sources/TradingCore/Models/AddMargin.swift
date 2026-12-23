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

    /// What to say of an amount that cannot be added: the smaller of its two limits, so it never offers what the person
    /// does not have.
    public var message: String? {
        if let most = sizeLimit { return Self.aboveSizeText(maximum: most) }
        return issues.isEmpty ? nil : Self.aboveAvailableText
    }

    /// The most the position takes, when the amount is above it and available is not the smaller limit.
    private var sizeLimit: Decimal? {
        var most: Decimal?
        var available: Decimal?
        for issue in issues {
            switch issue {
            case .aboveSize(let maximum): most = maximum
            case .aboveAvailable(let amount): available = amount
            }
        }
        guard let most else { return nil }
        if let available, available < most { return nil }
        return most
    }

    public static let aboveAvailableText = "More than you have available."

    /// Available is what stops it, so the button is Add funds.
    public var needsFunds: Bool { !issues.isEmpty && sizeLimit == nil }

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
