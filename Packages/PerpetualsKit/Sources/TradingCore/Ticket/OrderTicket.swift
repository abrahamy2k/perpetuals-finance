import Foundation

/// Which field was typed last. It holds when leverage changes; the other is derived.
public enum AmountMode: String, Hashable, Codable, Sendable {
    case margin
    case size
}

/// The order being built on the trade screen, before it is valid or confirmed.
public struct OrderTicket: Hashable, Sendable {
    /// Leverage a ticket opens at when the remembered one would not open Safe.
    public static let defaultLeverage = 3

    public var market: Market
    public var direction: Direction
    public var kind: OrderKind
    /// What the user typed, read as margin or size by `amountMode`. `nil` while nothing is typed.
    public var amount: Decimal?
    public var amountMode: AmountMode
    public var leverage: Int
    public var autoClose: AutoClose

    /// How far from the current price a limit starts, on its own side: 0.5%.
    static let limitStart = Decimal.exact("0.005")

    /// Where the limit price starts, from the price that is shown: a long below it, a short above it. It is rounded
    /// away from the price, so an ordinary move does not put the order on the wrong side.
    public static func startingLimit(price: Decimal, direction: Direction) -> Decimal {
        let shown = price.rounded(scale: NumberFormat.priceScale(for: price))
        let start = shown * (direction == .long ? 1 - limitStart : 1 + limitStart)
        let away: Decimal.RoundingDirection = direction == .long ? .down : .up
        let scale = NumberFormat.priceScale(for: start) { $0.rounded(scale: $1, toward: away) }
        return start.rounded(scale: scale, toward: away)
    }

    public init(
        market: Market,
        direction: Direction,
        kind: OrderKind = .market,
        amount: Decimal? = nil,
        amountMode: AmountMode = .margin,
        leverage: Int,
        autoClose: AutoClose = .none
    ) {
        self.market = market
        self.direction = direction
        self.kind = kind
        self.amount = amount
        self.amountMode = amountMode
        self.leverage = leverage
        self.autoClose = autoClose
    }

    /// Reference price: the mark for a market order, the limit price for a limit order.
    /// The position opens at it, and take profit and stop loss are validated against it.
    public var referencePrice: Decimal {
        switch kind {
        case .market: market.price
        case .limit(let price): price
        }
    }

    /// Margin and size for a typed amount: `S = M × L` in margin mode, `M = S ÷ L` in size mode.
    public func marginAndSize(for amount: Decimal) -> (margin: Decimal, size: Decimal) {
        switch amountMode {
        case .margin: (amount, TradingMath.size(margin: amount, leverage: leverage))
        case .size:
            // Money in the account is whole cents. The size stays as typed, so the margin is rounded up to cover it.
            (TradingMath.marginForSize(amount, leverage: leverage).rounded(scale: 2, toward: .up), amount)
        }
    }

    /// Leverage a new ticket opens at: the last leverage used on the market if it opens Safe
    /// (18X or below under the demo rules), otherwise 3X.
    ///
    /// - Parameter maximum: the market's maximum leverage. A remembered leverage above it is clamped
    ///   to it first, then follows the same rule (live mode, where the venue sets the maximum).
    public static func rememberedLeverage(
        last: Int?,
        rules: TradingRules,
        maximum: Int? = nil,
        riskRule: RiskRule = .standard
    ) -> Int {
        let fallback = min(defaultLeverage, max(maximum ?? defaultLeverage, 1))
        guard var last, last >= 1 else { return fallback }
        if let maximum, maximum >= 1 { last = min(last, maximum) }
        let distance = rules.moveToLiquidation(leverage: last)
        let state = riskRule.assess(RiskReading(distanceToLiquidation: distance, bufferLeft: 1)).state
        return state == .safe ? last : fallback
    }
}

/// Every figure the ticket and the review sheet show for an order. Values are exact.
public struct OrderPreview: Hashable, Sendable {
    public let marketSymbol: String
    public let direction: Direction
    public let kind: OrderKind
    public let margin: Decimal
    public let leverage: Int
    public let size: Decimal
    public let quantity: Decimal
    public let entryPrice: Decimal
    public let liquidationPrice: Decimal
    /// Gap between the entry and the liquidation price, as a fraction of the entry: `1/L − mmr` in demo mode.
    public let distanceToLiquidation: Decimal
    /// A new position has a full buffer, so its state comes from the distance floor.
    public let assessment: RiskAssessment
    /// Shown on the ticket when the position would open in Caution or Danger. Never a modal.
    public let highLeverageNotice: Bool
    /// Fee on the size at the opening fill.
    public let fee: Decimal
    public let autoClose: AutoClose
    /// Dollar result if the take profit is reached, before fees.
    public let takeProfitResult: Decimal?
    /// Dollar result if the stop loss is reached, before fees. Negative.
    public let stopLossResult: Decimal?

    /// - Parameter amount: the typed amount, read as margin or size by the ticket's `amountMode`.
    public init(ticket: OrderTicket, amount: Decimal, rules: TradingRules, riskRule: RiskRule = .standard) {
        let (margin, size) = ticket.marginAndSize(for: amount)
        let order = Order(
            marketSymbol: ticket.market.symbol, direction: ticket.direction, kind: ticket.kind, margin: margin,
            size: size, leverage: ticket.leverage, autoClose: ticket.autoClose)
        self.init(order: order, entryPrice: ticket.referencePrice, rules: rules, riskRule: riskRule)
    }

    /// The same order opened at another price: margin and size hold, and what depends on the entry follows it.
    public func opened(at price: Decimal, rules: TradingRules) -> OrderPreview {
        OrderPreview(order: order, entryPrice: price, rules: rules)
    }

    /// A resting limit as it was placed, opened at its price.
    public init(_ limit: LimitOrder, rules: TradingRules) {
        let order = Order(
            marketSymbol: limit.marketSymbol, direction: limit.direction, kind: .limit(price: limit.limitPrice),
            margin: limit.margin, size: limit.size, leverage: limit.leverage, autoClose: limit.autoClose)
        self.init(order: order, entryPrice: limit.limitPrice, rules: rules)
    }

    private init(order: Order, entryPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard) {
        let (direction, margin, size) = (order.direction, order.margin, order.size)
        let liquidationPrice = rules.liquidationPrice(
            direction: direction, entryPrice: entryPrice, margin: margin, size: size
        )
        let distance = TradingMath.distanceToLiquidation(
            direction: direction, markPrice: entryPrice, liquidationPrice: liquidationPrice
        )
        let assessment = riskRule.assess(
            RiskReading(
                distanceToLiquidation: distance,
                bufferLeft: TradingMath.bufferLeft(
                    direction: direction,
                    entryPrice: entryPrice,
                    markPrice: entryPrice,
                    liquidationPrice: liquidationPrice
                )
            )
        )
        func result(at price: Decimal?) -> Decimal? {
            price.map {
                TradingMath.unrealisedPnL(direction: direction, size: size, entryPrice: entryPrice, markPrice: $0)
            }
        }

        self.marketSymbol = order.marketSymbol
        self.direction = direction
        self.kind = order.kind
        self.margin = margin
        self.leverage = order.leverage
        self.size = size
        self.quantity = TradingMath.quantity(size: size, price: entryPrice)
        self.entryPrice = entryPrice
        self.liquidationPrice = liquidationPrice
        self.distanceToLiquidation = distance
        self.assessment = assessment
        self.highLeverageNotice = assessment.state != .safe
        self.fee = TradingMath.fee(notional: size, rate: rules.feeRate)
        self.autoClose = order.autoClose
        self.takeProfitResult = result(at: order.autoClose.takeProfit)
        self.stopLossResult = result(at: order.autoClose.stopLoss)
    }

    public var order: Order {
        Order(
            marketSymbol: marketSymbol,
            direction: direction,
            kind: kind,
            margin: margin,
            size: size,
            leverage: leverage,
            autoClose: autoClose
        )
    }
}
