import Foundation

/// A limit order resting until the mark reaches its price. Its margin is reserved from available.
public struct LimitOrder: Identifiable, Hashable, Sendable {
    public let id: String
    public let marketSymbol: String
    public let direction: Direction
    public let leverage: Int
    public let margin: Decimal
    public let size: Decimal
    public let limitPrice: Decimal
    public let autoClose: AutoClose

    public init(preview: OrderPreview, id: String) {
        self.id = id
        marketSymbol = preview.marketSymbol
        direction = preview.direction
        leverage = preview.leverage
        margin = preview.margin
        size = preview.size
        limitPrice = preview.entryPrice
        autoClose = preview.autoClose
    }

    /// `Limit long · SOL-USD 5X`.
    public var title: String {
        "Limit \(direction.rawValue) \u{00B7} \(marketSymbol) \(leverage)X"
    }

    /// `Opens at $180.00 · Margin $70.00`.
    public var detail: String {
        "Opens at \(NumberFormat.price(limitPrice)) \u{00B7} Margin \(NumberFormat.dollars(margin))"
    }
}

/// The demo account as the session changes it: opens, limit orders, closes, added margin and sends.
/// Every balance moves in cents. Simulated funds: nothing leaves the device.
public struct DemoAccount: Hashable, Sendable {
    public private(set) var available: Decimal
    public private(set) var positions: [Position]
    public private(set) var orders: [LimitOrder]
    /// Newest first.
    public private(set) var history: [ActivityEntry]
    private var sequence = 0

    public init(
        available: Decimal = DemoData.account.available,
        positions: [Position] = DemoData.positions,
        orders: [LimitOrder] = [],
        history: [ActivityEntry] = DemoData.history
    ) {
        self.available = available
        self.positions = positions
        self.orders = orders
        self.history = history
    }

    public var account: Account { Account(available: available) }

    private mutating func nextID(_ prefix: String) -> String {
        sequence += 1
        return "\(prefix)-\(sequence)"
    }

    /// An opened position: margin and fee (in cents) leave available.
    @discardableResult
    public mutating func open(_ preview: OrderPreview) -> Position {
        let position = Position(
            id: nextID("position"),
            marketSymbol: preview.marketSymbol,
            direction: preview.direction,
            leverage: preview.leverage,
            margin: preview.margin,
            size: preview.size,
            entryPrice: preview.entryPrice,
            autoClose: preview.autoClose
        )
        available -= preview.margin + preview.fee.cents
        positions.append(position)
        history.insert(
            ActivityEntry(
                id: nextID("activity"),
                kind: .opened(
                    direction: preview.direction, leverage: preview.leverage, size: preview.size,
                    entryPrice: preview.entryPrice
                ),
                marketSymbol: preview.marketSymbol,
                amount: preview.margin
            ),
            at: 0
        )
        return position
    }

    /// A placed limit reserves its margin; the fee is charged at the fill.
    @discardableResult
    public mutating func place(_ preview: OrderPreview) -> LimitOrder {
        let order = LimitOrder(preview: preview, id: nextID("order"))
        available -= order.margin
        orders.append(order)
        return order
    }

    /// Cancelling returns the reserved margin.
    public mutating func cancel(orderID: String) {
        guard let index = orders.firstIndex(where: { $0.id == orderID }) else { return }
        available += orders[index].margin
        orders.remove(at: index)
    }

    /// Closes a share at the mark. Margin share plus the net result (in cents) return to available;
    /// the rest stays open with the same liquidation price. Returns the estimate that was applied.
    @discardableResult
    public mutating func close(
        positionID: String, share: Decimal, markPrice: Decimal, rules: TradingRules = DemoData.rules
    ) -> CloseEstimate? {
        guard let index = positions.firstIndex(where: { $0.id == positionID }) else { return nil }
        let position = positions[index]
        let estimate = position.snapshot(markPrice: markPrice, rules: rules).closeEstimate(share: share, rules: rules)
        guard CloseEstimate.canClose(margin: position.margin, share: estimate.share, rules: rules) else { return nil }
        available += position.margin * estimate.share + estimate.netPnL.cents
        if estimate.share >= 1 {
            positions.remove(at: index)
        } else {
            positions[index].margin = estimate.remaining.margin
            positions[index].size = estimate.remaining.size
        }
        history.insert(
            ActivityEntry(
                id: nextID("activity"),
                kind: .closed(
                    direction: position.direction, leverage: position.leverage,
                    margin: position.margin * estimate.share,
                    entryPrice: position.entryPrice, exitPrice: markPrice
                ),
                marketSymbol: position.marketSymbol,
                amount: estimate.netPnL.cents
            ),
            at: 0
        )
        return estimate
    }

    /// Adds margin from available. Size is unchanged; the liquidation price moves away.
    public mutating func addMargin(positionID: String, amount: Decimal) {
        guard amount > 0, amount <= available, let index = positions.firstIndex(where: { $0.id == positionID }),
            positions[index].margin + amount <= positions[index].size
        else { return }
        available -= amount
        positions[index].margin += amount
        let position = positions[index]
        history.insert(
            ActivityEntry(
                id: nextID("activity"),
                kind: .marginAdded(direction: position.direction, leverage: position.leverage),
                marketSymbol: position.marketSymbol,
                amount: amount
            ),
            at: 0
        )
    }

    public mutating func setAutoClose(_ autoClose: AutoClose, positionID: String) {
        guard let index = positions.firstIndex(where: { $0.id == positionID }) else { return }
        positions[index].autoClose = autoClose
    }

    /// Simulated USDC in: available rises and history gains an Add funds row.
    mutating func credit(_ amount: Decimal) {
        available += amount
        history.insert(ActivityEntry(id: nextID("activity"), kind: .deposit, marketSymbol: nil, amount: amount), at: 0)
    }

    /// A confirmed send: amount and fee leave available.
    public mutating func apply(_ quote: SendQuote) {
        available = quote.availableAfter
        history.insert(quote.activity, at: 0)
    }
}

/// The Positions list (P1): open positions riskiest first, as calm text rows.
public struct PositionRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let ticker: String
    public let symbol: String
    /// `Long 10X`.
    public let sideText: String
    public let pnlText: String
    public let returnText: String
    public let isGain: Bool?
    public let distanceText: String
    public let liquidationText: String
    public let state: RiskState

    public init(snapshot: PositionSnapshot, baseAsset: String) {
        let position = snapshot.position
        id = position.id
        ticker = baseAsset
        symbol = position.marketSymbol
        sideText = (position.direction == .long ? "Long" : "Short") + " \(position.leverage)X"
        let pnl = snapshot.unrealisedPnL.cents
        pnlText = NumberFormat.signedDollars(pnl)
        returnText = NumberFormat.signedPercent(snapshot.returnOnMargin)
        isGain = pnl == 0 ? nil : pnl > 0
        distanceText = NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)
        liquidationText =
            "Liquidation at " + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction)
        state = snapshot.assessment.state
    }

    /// `Caution` or `Danger`; nothing at Safe.
    public var stateWord: String? {
        switch state {
        case .safe: nil
        case .caution: "Caution"
        case .danger: "Danger"
        }
    }

    /// The list's summary line: `3 open · Unrealised −$78.39, before fees`.
    public static func summary(_ snapshots: [PositionSnapshot]) -> String {
        let pnl = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL.cents }
        return "\(snapshots.count) open \u{00B7} Unrealised \(NumberFormat.signedDollars(pnl)), before fees"
    }
}
