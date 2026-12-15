import Foundation

/// A reason the ticket cannot be reviewed yet. Each carries the figure its message needs.
public enum TicketIssue: Hashable, Sendable {
    case aboveAvailable(available: Decimal)
    case belowMinimum(minimumPositionSize: Decimal)
    case leverageOutOfRange(maximum: Int)
    case limitPriceMissing
    /// The take profit is not on the profitable side of the entry price.
    case takeProfitWrongSide(entryPrice: Decimal)
    /// The stop loss is not on the losing side of the entry price.
    case stopLossWrongSide(entryPrice: Decimal)
    /// The position would be liquidated before the stop loss is reached.
    case stopLossBeyondLiquidation(liquidationPrice: Decimal)
}

public enum TicketState: Hashable, Sendable {
    /// Nothing typed yet.
    case empty
    case valid(OrderPreview)
    /// The preview is still provided when it can be computed, so the screen keeps showing figures.
    case invalid(preview: OrderPreview?, issues: [TicketIssue])

    public var preview: OrderPreview? {
        switch self {
        case .empty: nil
        case .valid(let preview): preview
        case .invalid(let preview, _): preview
        }
    }

    public var issues: [TicketIssue] {
        if case .invalid(_, let issues) = self { return issues }
        return []
    }
}

public enum TicketValidator {
    public static func evaluate(_ ticket: OrderTicket, available: Decimal, rules: TradingRules) -> TicketState {
        guard let margin = ticket.margin, margin > 0 else { return .empty }

        var issues: [TicketIssue] = []

        if case .limit(let price) = ticket.kind, price <= 0 {
            return .invalid(preview: nil, issues: [.limitPriceMissing])
        }
        if !(1...ticket.market.maxLeverage).contains(ticket.leverage) {
            return .invalid(preview: nil, issues: [.leverageOutOfRange(maximum: ticket.market.maxLeverage)])
        }

        let preview = OrderPreview(ticket: ticket, margin: margin, rules: rules)

        if margin > available {
            issues.append(.aboveAvailable(available: available))
        }
        if preview.size < rules.minimumPositionSize {
            issues.append(.belowMinimum(minimumPositionSize: rules.minimumPositionSize))
        }
        issues.append(contentsOf: autoCloseIssues(for: preview))

        return issues.isEmpty ? .valid(preview) : .invalid(preview: preview, issues: issues)
    }

    /// Checks take profit and stop loss against the entry and liquidation prices.
    /// A stop loss is valid only between the entry price and the liquidation price.
    public static func autoCloseIssues(for preview: OrderPreview) -> [TicketIssue] {
        var issues: [TicketIssue] = []
        let entry = preview.entryPrice
        let liquidation = preview.liquidationPrice

        if let takeProfit = preview.autoClose.takeProfit {
            let isProfitable = preview.direction == .long ? takeProfit > entry : takeProfit < entry
            if !isProfitable {
                issues.append(.takeProfitWrongSide(entryPrice: entry))
            }
        }
        if let stopLoss = preview.autoClose.stopLoss {
            let isLosingSide = preview.direction == .long ? stopLoss < entry : stopLoss > entry
            let isBeforeLiquidation = preview.direction == .long ? stopLoss > liquidation : stopLoss < liquidation
            if !isLosingSide {
                issues.append(.stopLossWrongSide(entryPrice: entry))
            } else if !isBeforeLiquidation {
                issues.append(.stopLossBeyondLiquidation(liquidationPrice: liquidation))
            }
        }
        return issues
    }
}
