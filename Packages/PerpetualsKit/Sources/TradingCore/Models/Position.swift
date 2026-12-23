import Foundation

/// An open position with isolated margin.
public struct Position: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let marketSymbol: String
    public let direction: Direction
    /// Leverage chosen at open. After margin is added the effective leverage is `size ÷ margin`.
    public let leverage: Int
    public var margin: Decimal
    /// Entry notional in dollars. Fixed for the life of the position; a partial close scales it.
    public var size: Decimal
    public let entryPrice: Decimal
    public var autoClose: AutoClose

    public init(
        id: String,
        marketSymbol: String,
        direction: Direction,
        leverage: Int,
        margin: Decimal,
        size: Decimal,
        entryPrice: Decimal,
        autoClose: AutoClose = .none
    ) {
        self.id = id
        self.marketSymbol = marketSymbol
        self.direction = direction
        self.leverage = leverage
        self.margin = margin
        self.size = size
        self.entryPrice = entryPrice
        self.autoClose = autoClose
    }

    /// Quantity of the asset: `S ÷ P`.
    public var quantity: Decimal {
        TradingMath.quantity(size: size, price: entryPrice)
    }

    public func liquidationPrice(rules: TradingRules) -> Decimal {
        rules.liquidationPrice(direction: direction, entryPrice: entryPrice, margin: margin, size: size)
    }

    /// Everything the interface shows about this position at a given mark price.
    public func snapshot(markPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard) -> PositionSnapshot {
        PositionSnapshot(position: self, markPrice: markPrice, rules: rules, riskRule: riskRule)
    }
}

/// A position valued at one mark price. Values are exact; rounding happens at display.
public struct PositionSnapshot: Hashable, Sendable {
    public let position: Position
    public let markPrice: Decimal
    public let quantity: Decimal
    public let liquidationPrice: Decimal
    public let unrealisedPnL: Decimal
    /// Unrealised PnL divided by margin, as a fraction.
    public let returnOnMargin: Decimal
    public let risk: RiskReading
    /// The state read fresh. Price driven updates go through `RiskRule.nextState` for the band.
    public let assessment: RiskAssessment
    public let isLiquidated: Bool
    /// `size ÷ margin`: the leverage at open until margin is added.
    public let effectiveLeverage: Decimal
    /// What the position can lose before liquidation, in dollars: `M − mmr × S` in demo mode.
    public let largestLoss: Decimal
    /// Gap between entry and liquidation as a fraction of the mark: the entry tick on the full meter.
    public let entryGap: Decimal
    /// The rules of its market.
    public let rules: TradingRules

    public init(position: Position, markPrice: Decimal, rules: TradingRules, riskRule: RiskRule = .standard) {
        let direction = position.direction
        let liquidationPrice = position.liquidationPrice(rules: rules)
        let pnl = TradingMath.unrealisedPnL(
            direction: direction, size: position.size, entryPrice: position.entryPrice, markPrice: markPrice
        )
        let risk = RiskReading(
            distanceToLiquidation: TradingMath.distanceToLiquidation(
                direction: direction, markPrice: markPrice, liquidationPrice: liquidationPrice
            ),
            bufferLeft: TradingMath.bufferLeft(
                direction: direction,
                entryPrice: position.entryPrice,
                markPrice: markPrice,
                liquidationPrice: liquidationPrice
            )
        )
        self.position = position
        self.markPrice = markPrice
        self.rules = rules
        self.quantity = position.quantity
        self.liquidationPrice = liquidationPrice
        self.unrealisedPnL = pnl
        self.returnOnMargin = TradingMath.returnOnMargin(pnl: pnl, margin: position.margin)
        self.risk = risk
        self.assessment = riskRule.assess(risk)
        self.isLiquidated = TradingMath.isLiquidated(
            direction: direction, markPrice: markPrice, liquidationPrice: liquidationPrice
        )
        self.effectiveLeverage = TradingMath.effectiveLeverage(size: position.size, margin: position.margin)
        self.largestLoss = rules.largestLoss(
            direction: direction, entryPrice: position.entryPrice, margin: position.margin, size: position.size
        )
        self.entryGap = markPrice > 0 ? abs(position.entryPrice - liquidationPrice) / markPrice : 0
    }

    /// Estimated result of closing part or all of the position at the current mark price.
    ///
    /// - Parameter share: fraction of the position to close, from 0 to 1. Values outside are clamped.
    public func closeEstimate(share: Decimal, rules: TradingRules) -> CloseEstimate {
        // The margin moves in whole cents, so everything else is of the share those cents really are.
        let closed = CloseEstimate.marginClosed(position.margin, share: share)
        let share = position.margin > 0 ? closed / position.margin : 1
        let keep = 1 - share
        let gross = unrealisedPnL * share
        // The closed notional from the size, multiplying before dividing so exact results stay exact:
        // S × c × K ÷ P equals Q × c × K without the repeating quantity (an open and a close at one price pay
        // equal fees).
        let notional = position.entryPrice > 0 ? position.size * share * markPrice / position.entryPrice : 0
        let fee = TradingMath.fee(notional: notional, rate: rules.feeRate)
        let net = gross - fee
        return CloseEstimate(
            share: share,
            grossPnL: gross,
            fee: fee,
            netPnL: net,
            returnedToAvailable: closed + net,
            remaining: CloseEstimate.Remaining(
                margin: position.margin - closed, size: position.size * keep, quantity: quantity * keep
            ),
            liquidationPrice: liquidationPrice,
            openFee: TradingMath.fee(notional: position.size * share, rate: rules.feeRate)
        )
    }
}

/// What closing a share of a position is expected to return, before it is sent. Values are exact.
public struct CloseEstimate: Hashable, Sendable {
    /// Margin, size and quantity left open. Liquidation price, distance and state do not change.
    public struct Remaining: Hashable, Sendable {
        public let margin: Decimal
        public let size: Decimal
        public let quantity: Decimal

        public init(margin: Decimal, size: Decimal, quantity: Decimal) {
            self.margin = margin
            self.size = size
            self.quantity = quantity
        }
    }

    /// The margin that a share takes out: whole cents, half up, and one at least.
    static func marginClosed(_ margin: Decimal, share: Decimal) -> Decimal {
        if share >= 1 { return margin }
        return share <= 0 ? 0 : max(.exact("0.01"), (margin * share).cents)
    }

    /// The share that the closed margin really is: size, result and fee are of this one.
    public let share: Decimal
    /// What a close puts back in available, each leg in cents (flows.md §7 v2.6 cash ledger): the closed margin,
    /// plus the gross result, minus the close fee. `+$134.77` for XRP ($100.00 + $35.29 − $0.52).
    public var cashBack: Decimal {
        (returnedToAvailable - netPnL).cents + grossPnL.cents - fee.cents
    }

    /// The one result after fees of a close (flows.md §7 v2.6): gross − close fee − the open fee of the closed
    /// share, each in cents, so it is the sum of the position's cash rows. SOL 50% at $187.01: +$4.24; in full +$8.49.
    /// The Close sheet row and button, the history row and the closed summary all read this.
    public var resultAfterFees: Decimal {
        grossPnL.cents - fee.cents - openFee.cents
    }

    /// The Close sheet's fees row, so the sheet adds up (gross − fees = result after fees): the close fee now plus
    /// the closed share of the open fee, each in cents. SOL 50%: $0.09 + $0.09 = $0.18.
    public var feesOpenAndClose: Decimal { fee.cents + openFee.cents }
    public static let feesLabel = "Fees, open and close"

    /// The action and its share, nothing else: `Close 50%`. The result is in the rows above it.
    public var closeTitle: String { "Close \(PendingCopy.percent(share))" }

    /// The close fee in cents, as the Wallet row names it: `After $0.52 fee`.
    public var feeCents: Decimal { fee.cents }

    /// `c × PnL`, before the closing fee.
    public let grossPnL: Decimal
    /// `f × c × Q × K`: the fee on the closed quantity at the exit price.
    public let fee: Decimal
    /// Gross minus the close fee, exact. Not the result after fees: that also carries the open fee.
    public let netPnL: Decimal
    /// The open fee paid on the closed share when the position opened, `f × c × S`.
    public let openFee: Decimal
    /// The closed share of the margin plus the net result.
    public let returnedToAvailable: Decimal
    public let remaining: Remaining
    public let liquidationPrice: Decimal

    public init(
        share: Decimal,
        grossPnL: Decimal,
        fee: Decimal,
        netPnL: Decimal,
        returnedToAvailable: Decimal,
        remaining: Remaining,
        liquidationPrice: Decimal,
        openFee: Decimal = 0
    ) {
        self.openFee = openFee
        self.share = share
        self.grossPnL = grossPnL
        self.fee = fee
        self.netPnL = netPnL
        self.returnedToAvailable = returnedToAvailable
        self.remaining = remaining
        self.liquidationPrice = liquidationPrice
    }

    /// Shares the close sheet offers.
    public static let shares: [Decimal] = [.exact("0.25"), .exact("0.5"), .exact("0.75"), 1]

    /// A partial close must leave at least the minimum margin; closing everything is always allowed.
    public static func canClose(margin: Decimal, share: Decimal, rules: TradingRules) -> Bool {
        share >= 1 || margin - marginClosed(margin, share: share) >= rules.minimumMargin
    }
}
