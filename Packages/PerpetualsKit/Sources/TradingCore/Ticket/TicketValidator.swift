import Foundation

/// A reason a ticket or an auto close edit cannot go ahead. Each carries the figure its message needs.
public enum TicketIssue: Hashable, Sendable {
    case aboveAvailable(available: Decimal)
    /// The margin fits, but not with its open fee; `needed` is both.
    case aboveAvailableWithFee(available: Decimal, needed: Decimal)
    case belowMinimum(minimumMargin: Decimal)
    case leverageOutOfRange(maximum: Int)
    case limitPriceMissing
    /// The market is already past the limit price: the order would open at once, and at the worse price.
    case limitWrongSide(limitPrice: Decimal, direction: Direction, ticker: String)
    /// The take profit is not beyond the reference price on the profitable side.
    case takeProfitWrongSide(referencePrice: Decimal)
    /// The stop loss is not between the reference price and the liquidation price: it would close at once.
    case stopLossWrongSide(referencePrice: Decimal)
    /// The position would be liquidated before the stop loss is reached.
    case stopLossBeyondLiquidation(liquidationPrice: Decimal)

    /// Missing, or on the wrong side of the current price.
    public var isAboutTheLimitPrice: Bool {
        switch self {
        case .limitPriceMissing, .limitWrongSide: true
        default: false
        }
    }

    /// Solved by adding funds: the margin, or the margin with its fee, is above available.
    public var needsFunds: Bool {
        switch self {
        case .aboveAvailable, .aboveAvailableWithFee: true
        default: false
        }
    }
}

/// Allowed, with a notice: what an auto close order does to the money, before fees.
public enum AutoCloseNotice: Hashable, Sendable {
    /// A stop loss past the entry on the profitable side keeps about this much.
    case stopLossKeepsProfit(amount: Decimal)
    /// A take profit short of the entry closes at about this loss (negative).
    case takeProfitAtLoss(amount: Decimal)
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

/// Take profit and stop loss to check, with the prices they are checked against.
public struct AutoCloseCheck: Hashable, Sendable {
    public let direction: Direction
    /// Mark for an open position or a market ticket, limit price for a limit ticket. Never the entry.
    public let referencePrice: Decimal
    public let liquidationPrice: Decimal
    public let autoClose: AutoClose
    /// Entry and size, for the notices on an open position.
    public let entryPrice: Decimal?
    public let size: Decimal?

    public init(
        direction: Direction,
        referencePrice: Decimal,
        liquidationPrice: Decimal,
        autoClose: AutoClose,
        entryPrice: Decimal? = nil,
        size: Decimal? = nil
    ) {
        self.direction = direction
        self.referencePrice = referencePrice
        self.liquidationPrice = liquidationPrice
        self.autoClose = autoClose
        self.entryPrice = entryPrice
        self.size = size
    }
}

public enum TicketValidator {
    public static func evaluate(_ ticket: OrderTicket, available: Decimal, rules: TradingRules) -> TicketState {
        guard let amount = ticket.amount, amount > 0 else { return .empty }

        if case .limit(let price) = ticket.kind, price <= 0 {
            return .invalid(preview: nil, issues: [.limitPriceMissing])
        }
        guard ticket.leverage >= 1, ticket.leverage <= ticket.market.maxLeverage else {
            return .invalid(preview: nil, issues: [.leverageOutOfRange(maximum: ticket.market.maxLeverage)])
        }

        let preview = OrderPreview(ticket: ticket, amount: amount, rules: rules)
        var issues: [TicketIssue] = []
        if let issue = limitIssue(preview, marketPrice: ticket.market.price, ticker: ticket.market.baseAsset) {
            issues.append(issue)
        }
        if preview.margin > available {
            issues.append(.aboveAvailable(available: available))
        } else if !covers(preview, available: available) {
            issues.append(.aboveAvailableWithFee(available: available, needed: preview.margin + preview.fee.cents))
        }
        if preview.margin < rules.minimumMargin {
            issues.append(.belowMinimum(minimumMargin: rules.minimumMargin))
        }
        let check = AutoCloseCheck(
            direction: preview.direction,
            referencePrice: preview.entryPrice,
            liquidationPrice: preview.liquidationPrice,
            autoClose: preview.autoClose
        )
        issues.append(contentsOf: autoCloseIssues(check))

        return issues.isEmpty ? .valid(preview) : .invalid(preview: preview, issues: issues)
    }

    /// A limit long waits at or below the current price and a limit short at or above it, both as they are shown. The
    /// ticket asks it, and Review asks it again when the order is sent, because the price moves meanwhile.
    public static func limitIssue(_ preview: OrderPreview, marketPrice: Decimal, ticker: String) -> TicketIssue? {
        guard case .limit(let price) = preview.kind else { return nil }
        let limit = price.rounded(scale: NumberFormat.priceScale(for: price))
        let current = marketPrice.rounded(scale: NumberFormat.priceScale(for: marketPrice))
        let waits = preview.direction == .long ? limit <= current : limit >= current
        return waits ? nil : .limitWrongSide(limitPrice: price, direction: preview.direction, ticker: ticker)
    }

    /// Why a reviewed order may not be sent now, or nothing. Review asks it with every price and again when the answer
    /// comes: the price can pass the limit or an auto close price meanwhile, and the balance can fall.
    public static func reviewIssue(
        _ preview: OrderPreview, marketPrice: Decimal, available: Decimal, ticker: String
    ) -> TicketIssue? {
        if let issue = limitIssue(preview, marketPrice: marketPrice, ticker: ticker) { return issue }
        if preview.margin > available { return .aboveAvailable(available: available) }
        if !covers(preview, available: available) {
            return .aboveAvailableWithFee(available: available, needed: preview.margin + preview.fee.cents)
        }
        // A market order opens at the price that was read, and is closed by the price of now.
        if case .market = preview.kind, let issue = autoCloseIssue(preview, reference: marketPrice) { return issue }
        return autoCloseIssue(preview, reference: preview.entryPrice)
    }

    private static func autoCloseIssue(_ preview: OrderPreview, reference: Decimal) -> TicketIssue? {
        let check = AutoCloseCheck(
            direction: preview.direction, referencePrice: reference, liquidationPrice: preview.liquidationPrice,
            autoClose: preview.autoClose)
        return autoCloseIssues(check).first
    }

    /// Whether available covers the margin and its open fee. The ticket asks it, and Review asks it again when the
    /// answer comes, because a resting limit can fill meanwhile and take its fee.
    public static func covers(_ preview: OrderPreview, available: Decimal) -> Bool {
        preview.margin + preview.fee.cents <= available
    }

    /// Take profit and stop loss rules. Long: Liq < SL < reference, TP > reference.
    /// Short: reference < SL < Liq, TP < reference.
    public static func autoCloseIssues(_ check: AutoCloseCheck) -> [TicketIssue] {
        let isLong = check.direction == .long
        let reference = check.referencePrice
        let liquidation = check.liquidationPrice
        var issues: [TicketIssue] = []

        if let takeProfit = check.autoClose.takeProfit {
            let isBeyond = isLong ? takeProfit > reference : takeProfit < reference
            if !isBeyond {
                issues.append(.takeProfitWrongSide(referencePrice: reference))
            }
        }
        if let stopLoss = check.autoClose.stopLoss {
            let isLosingSide = isLong ? stopLoss < reference : stopLoss > reference
            let isBeforeLiquidation = isLong ? stopLoss > liquidation : stopLoss < liquidation
            if !isLosingSide {
                issues.append(.stopLossWrongSide(referencePrice: reference))
            } else if !isBeforeLiquidation {
                issues.append(.stopLossBeyondLiquidation(liquidationPrice: liquidation))
            }
        }
        return issues
    }

    /// Notices for a valid auto close past the entry. Needs the entry and size of the check.
    public static func autoCloseNotices(_ check: AutoCloseCheck) -> [AutoCloseNotice] {
        guard let entry = check.entryPrice, let size = check.size else { return [] }
        let isLong = check.direction == .long
        func result(at price: Decimal) -> Decimal {
            TradingMath.unrealisedPnL(direction: check.direction, size: size, entryPrice: entry, markPrice: price)
        }
        var notices: [AutoCloseNotice] = []
        if let stopLoss = check.autoClose.stopLoss, isLong ? stopLoss > entry : stopLoss < entry {
            notices.append(.stopLossKeepsProfit(amount: result(at: stopLoss)))
        }
        if let takeProfit = check.autoClose.takeProfit, isLong ? takeProfit < entry : takeProfit > entry {
            notices.append(.takeProfitAtLoss(amount: result(at: takeProfit)))
        }
        return notices
    }

    /// Auto close on an open position: validated against the mark and the position's
    /// liquidation price, with notices when it is valid.
    public static func checkPositionAutoClose(
        _ snapshot: PositionSnapshot,
        autoClose: AutoClose
    ) -> (issues: [TicketIssue], notices: [AutoCloseNotice]) {
        let check = AutoCloseCheck(
            direction: snapshot.position.direction,
            referencePrice: snapshot.markPrice,
            liquidationPrice: snapshot.liquidationPrice,
            autoClose: autoClose,
            entryPrice: snapshot.position.entryPrice,
            size: snapshot.position.size
        )
        let issues = autoCloseIssues(check)
        return (issues, issues.isEmpty ? autoCloseNotices(check) : [])
    }
}
