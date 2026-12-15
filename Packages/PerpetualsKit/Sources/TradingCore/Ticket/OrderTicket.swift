import Foundation

/// The order being built on the trade screen, before it is valid or confirmed.
public struct OrderTicket: Hashable, Sendable {
    public var market: Market
    public var direction: Direction
    public var kind: OrderKind
    /// What the user puts in. `nil` while nothing is typed.
    public var margin: Decimal?
    public var leverage: Int
    public var autoClose: AutoClose

    public init(
        market: Market,
        direction: Direction,
        kind: OrderKind = .market,
        margin: Decimal? = nil,
        leverage: Int,
        autoClose: AutoClose = .none
    ) {
        self.market = market
        self.direction = direction
        self.kind = kind
        self.margin = margin
        self.leverage = leverage
        self.autoClose = autoClose
    }

    /// Price the position would open at: the market price, or the limit price.
    public var entryPrice: Decimal {
        switch kind {
        case .market: market.price
        case .limit(let price): price
        }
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
    /// Gap between the entry price and the liquidation price, as a fraction of the entry price.
    public let distanceToLiquidation: Decimal
    public let fee: Decimal
    public let autoClose: AutoClose
    /// Dollar result if the take profit is reached, before fees.
    public let takeProfitResult: Decimal?
    /// Dollar result if the stop loss is reached, before fees. Negative.
    public let stopLossResult: Decimal?

    public init(ticket: OrderTicket, margin: Decimal, rules: TradingRules) {
        let entryPrice = ticket.entryPrice
        let size = TradingMath.size(margin: margin, leverage: ticket.leverage)
        let quantity = TradingMath.quantity(size: size, price: entryPrice)
        let liquidationPrice = TradingMath.liquidationPrice(
            direction: ticket.direction,
            entryPrice: entryPrice,
            leverage: ticket.leverage,
            maintenanceMarginRate: rules.maintenanceMarginRate
        )
        func result(at price: Decimal?) -> Decimal? {
            price.map {
                TradingMath.unrealisedPnL(
                    direction: ticket.direction,
                    quantity: quantity,
                    entryPrice: entryPrice,
                    markPrice: $0
                )
            }
        }

        self.marketSymbol = ticket.market.symbol
        self.direction = ticket.direction
        self.kind = ticket.kind
        self.margin = margin
        self.leverage = ticket.leverage
        self.size = size
        self.quantity = quantity
        self.entryPrice = entryPrice
        self.liquidationPrice = liquidationPrice
        self.distanceToLiquidation = TradingMath.distanceToLiquidation(
            direction: ticket.direction,
            markPrice: entryPrice,
            liquidationPrice: liquidationPrice
        )
        self.fee = TradingMath.fee(size: size, rate: rules.takerFeeRate)
        self.autoClose = ticket.autoClose
        self.takeProfitResult = result(at: ticket.autoClose.takeProfit)
        self.stopLossResult = result(at: ticket.autoClose.stopLoss)
    }

    public var order: Order {
        Order(
            marketSymbol: marketSymbol,
            direction: direction,
            kind: kind,
            margin: margin,
            leverage: leverage,
            autoClose: autoClose
        )
    }
}
