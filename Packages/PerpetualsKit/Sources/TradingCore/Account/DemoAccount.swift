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
    public internal(set) var available: Decimal
    public private(set) var positions: [Position]
    public private(set) var orders: [LimitOrder]
    /// Writes whose outcome is unknown, held until they resolve (flows.md §6 v2.5).
    public internal(set) var pending: [PendingWrite] = []
    /// Every event in recording order, oldest recorded first.
    private var log: [ActivityEntry]
    /// Newest first by event time; equal times put the later recorded event first (flows.md §7 v2.4).
    public var history: [ActivityEntry] { Self.newestFirst(log) }
    /// How each position that is gone ended, by its identifier.
    public internal(set) var closed: [String: ClosedSummary] = [:]
    /// When each position opened, for telling two positions in one market apart.
    public private(set) var openedAt: [String: Date] = [:]
    /// Markets whose Home reward has been paid, by symbol. Every card starts unpaid: the seeded ETH position and
    /// XRP history predate the cards.
    public private(set) var paidRewards: Set<String>
    private var sequence = 0

    /// Offsets of the seeded ledger from the visit (flows.md §7, v2.4): funding 1h, ETH open 26h, SOL open 48h,
    /// XRP close 54h, TRX stop loss 72h, Add funds 96h.
    static let seededAges: [String: TimeInterval] = [
        "demo-activity-5": 1 * 3_600, "demo-activity-2": 26 * 3_600, "demo-activity-1": 48 * 3_600,
        "demo-activity-3": 54 * 3_600, "demo-activity-4": 72 * 3_600, "demo-activity-6": 96 * 3_600,
    ]

    /// Ages of the seeded positions, matching their open rows: SOL 2d, ETH 1d, DOGE 2d.
    static let seededOpenAges: [String: TimeInterval] = [
        "demo-sol-long": 48 * 3_600, "demo-eth-short": 26 * 3_600, "demo-doge-long": 48 * 3_600,
    ]

    /// Every activity list is newest first, sorted by event time. `entries` is in recording order, so on equal
    /// times the later index, the later recorded event, comes first, as the shared vector and web do.
    static func newestFirst(_ entries: [ActivityEntry]) -> [ActivityEntry] {
        entries.enumerated()
            .sorted { lhs, rhs in
                let left = lhs.element.at ?? .distantPast
                let right = rhs.element.at ?? .distantPast
                return left == right ? lhs.offset > rhs.offset : left > right
            }
            .map(\.element)
    }

    /// A position's Recent activity: only its own events, by position id, newest first.
    public func activity(positionID: String) -> [ActivityEntry] {
        history.filter { $0.positionID == positionID }
    }

    /// How many open positions share a market and side, for the count aware second position notice.
    public func openCount(symbol: String, direction: Direction) -> Int {
        positions.filter { $0.marketSymbol == symbol && $0.direction == direction }.count
    }

    /// Margin of resting limit orders, moved out of available. Equity keeps it (flows.md §7).
    public var reserved: Decimal { orders.reduce(0) { $0 + $1.margin } }

    /// Equity = available + reserved for orders + held while checking + margin in positions + unrealised PnL.
    public func equity(_ snapshots: [PositionSnapshot]) -> Decimal {
        account.summary(of: snapshots).equity + reserved + held
    }

    public init(
        available: Decimal = DemoData.account.available,
        positions: [Position] = DemoData.positions,
        orders: [LimitOrder] = [],
        history: [ActivityEntry] = DemoData.history,
        paidRewards: Set<String> = [],
        now: Date = Date()
    ) {
        self.available = available
        self.paidRewards = paidRewards
        self.positions = positions
        self.orders = orders
        for position in positions {
            openedAt[position.id] = now.addingTimeInterval(-(Self.seededOpenAges[position.id] ?? 0))
        }
        log = history.map { entry in
            var dated = entry
            if dated.at == nil, let age = Self.seededAges[entry.id] { dated.at = now.addingTimeInterval(-age) }
            return dated
        }
    }

    mutating func record(
        _ kind: ActivityEntry.Kind,
        symbol: String?,
        amount: Decimal,
        positionID: String? = nil,
        cash: CashMove? = nil
    ) {
        let entry = ActivityEntry(
            id: nextID("activity"), kind: kind, marketSymbol: symbol, amount: amount, at: Date(),
            positionID: positionID,
            cashMove: cash
        )
        log.append(entry)
    }

    public var account: Account { Account(available: available) }

    mutating func nextPendingID() -> String { nextID("write") }

    /// What pending writes hold out of available. Equity keeps it.
    public var held: Decimal { pending.reduce(0) { $0 + $1.held } }

    private mutating func nextID(_ prefix: String) -> String {
        sequence += 1
        return "\(prefix)-\(sequence)"
    }

    /// An opened position: margin and fee (in cents) leave available. Every fill comes through here (a market order,
    /// a resting limit, an unknown order that resolves to filled), so the market's reward is paid here too.
    @discardableResult
    public mutating func open(_ preview: OrderPreview, id: String? = nil, fromLimit: Bool = false) -> Position {
        let position = Position(
            id: id ?? nextID("position"),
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
        openedAt[position.id] = Date()
        record(
            .opened(
                direction: preview.direction, leverage: preview.leverage, size: preview.size,
                entryPrice: preview.entryPrice
            ),
            symbol: preview.marketSymbol,
            amount: preview.margin,
            positionID: position.id,
            cash: fromLimit
                ? CashMove(
                    title: "Limit \(preview.direction.rawValue) filled", amount: -preview.fee.cents, note: "Fee at fill"
                )
                : CashMove(
                    title: "Opened \(Self.base(preview.marketSymbol)) \(preview.direction.rawValue)",
                    amount: -(preview.margin + preview.fee.cents), note: CashMove.fee(preview.fee.cents))
        )
        payReward(for: preview.marketSymbol)
        return position
    }

    /// The Home reward of a market, paid once on the first position opened in it while its card is unpaid: a step of
    /// its own after the open and its fee. Closing, losing or liquidation never takes it back.
    private mutating func payReward(for symbol: String) {
        guard let amount = HomeOverview.rewardAmount(for: symbol), paidRewards.insert(symbol).inserted else { return }
        available += amount
        record(.reward, symbol: symbol, amount: amount, cash: .reward(amount))
    }

    /// A placed limit reserves its margin; the fee is charged at the fill.
    @discardableResult
    public mutating func place(_ preview: OrderPreview, id: String? = nil) -> LimitOrder {
        let order = LimitOrder(preview: preview, id: id ?? nextID("order"))
        available -= order.margin
        orders.append(order)
        record(
            .limitPlaced(direction: order.direction, leverage: order.leverage), symbol: order.marketSymbol,
            amount: order.margin,
            cash: CashMove(title: "Limit \(order.direction.rawValue) placed", amount: -order.margin, note: "Reserved"))
        return order
    }

    /// Cancelling returns the reserved margin.
    public mutating func cancel(orderID: String) {
        guard let index = orders.firstIndex(where: { $0.id == orderID }) else { return }
        let order = orders[index]
        available += order.margin
        orders.remove(at: index)
        record(
            .orderCancelled(direction: order.direction, leverage: order.leverage), symbol: order.marketSymbol,
            amount: order.margin,
            cash: CashMove(
                title: "Limit \(order.direction.rawValue) cancelled", amount: order.margin, note: "To available"))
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
        // Each leg in cents (flows.md §7 v2.6): back = closed margin + gross − close fee; the result after fees also
        // takes the open fee of the closed share, so it is the sum of the position's cash rows.
        let returned = estimate.cashBack
        let result = Self.result(estimate, position: position, rules: rules)
        available += returned
        if estimate.share >= 1 {
            positions.remove(at: index)
            closed[positionID] = ClosedSummary(
                kind: .closed, marketSymbol: position.marketSymbol, direction: position.direction,
                result: result, returned: returned, price: markPrice, margin: position.margin
            )
        } else {
            positions[index].margin = estimate.remaining.margin
            positions[index].size = estimate.remaining.size
        }
        record(
            .closed(
                direction: position.direction, leverage: position.leverage, margin: position.margin * estimate.share,
                entryPrice: position.entryPrice, exitPrice: markPrice
            ),
            symbol: position.marketSymbol,
            amount: result,
            positionID: positionID,
            cash: CashMove(
                title: estimate.share >= 1 ? "Margin and result back" : "Closed \(PendingCopy.percent(estimate.share))",
                amount: returned, note: CashMove.after(estimate.feeCents))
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
        record(
            .marginAdded(direction: position.direction, leverage: position.leverage),
            symbol: position.marketSymbol, amount: amount, positionID: positionID,
            cash: CashMove(title: "Margin added", amount: -amount, note: "To position")
        )
    }

    /// What happened on new marks: filled limit orders and triggered positions.
    public struct Events: Hashable, Sendable {
        public var filled: [String] = []
        public var triggered: [String] = []
        public var isEmpty: Bool { filled.isEmpty && triggered.isEmpty }
    }

    /// Applies new marks: a limit fills when the mark reaches its price (the fee is charged then),
    /// then each position checks liquidation first, then its stop loss and take profit.
    @discardableResult
    public mutating func process(
        marks: [String: Decimal], rules: TradingRules = DemoData.rules, fillIDs: [String] = []
    ) -> Events {
        var events = Events()
        var fillIDs = fillIDs
        for order in orders {
            guard let mark = marks[order.marketSymbol] else { continue }
            let reached = order.direction == .long ? mark <= order.limitPrice : mark >= order.limitPrice
            guard reached else { continue }
            orders.removeAll { $0.id == order.id }
            available += order.margin
            let market = Market(
                symbol: order.marketSymbol, baseAsset: order.marketSymbol.replacingOccurrences(of: "-USD", with: ""),
                name: order.marketSymbol, price: order.limitPrice, change24h: 0, maxLeverage: order.leverage
            )
            let ticket = OrderTicket(
                market: market, direction: order.direction, kind: .limit(price: order.limitPrice),
                leverage: order.leverage, autoClose: order.autoClose
            )
            let id = fillIDs.isEmpty ? nil : fillIDs.removeFirst()
            open(OrderPreview(ticket: ticket, amount: order.margin, rules: rules), id: id, fromLimit: true)
            events.filled.append(order.id)
        }
        for position in positions {
            guard let mark = marks[position.marketSymbol],
                let trigger = Trigger.check(position, mark: mark, rules: rules)
            else { continue }
            positions.removeAll { $0.id == position.id }
            events.triggered.append(position.id)
            applyTrigger(trigger, to: position, rules: rules)
        }
        return events
    }

    public mutating func setAutoClose(_ autoClose: AutoClose, positionID: String) {
        guard let index = positions.firstIndex(where: { $0.id == positionID }) else { return }
        positions[index].autoClose = autoClose
    }

    /// Simulated USDC in: available rises and history gains an Add funds row.
    mutating func credit(_ amount: Decimal) {
        available += amount
        record(.deposit, symbol: nil, amount: amount)
    }

    /// Money out of available that is not a position (a send's amount and fee), in cents.
    public mutating func debit(_ amount: Decimal) {
        available -= amount.cents
    }

    /// A confirmed send: amount and fee leave available.
    public mutating func apply(_ quote: SendQuote) {
        available = quote.availableAfter
        var entry = quote.activity
        entry.at = Date()
        log.append(entry)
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
    /// `at $0.2118`, the price half of line two (flows.md v2.3).
    public let priceText: String
    public let state: RiskState

    public init(snapshot: PositionSnapshot, baseAsset: String) {
        let position = snapshot.position
        id = position.id
        ticker = baseAsset
        symbol = position.marketSymbol
        sideText =
            (position.direction == .long ? "Long" : "Short") + " "
            + NumberFormat.effectiveLeverage(snapshot.effectiveLeverage)
        let pnl = snapshot.unrealisedPnL.cents
        pnlText = NumberFormat.signedDollars(pnl)
        returnText = NumberFormat.signedPercent(snapshot.returnOnMargin)
        isGain = pnl == 0 ? nil : pnl > 0
        distanceText = NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)
        liquidationText =
            "Liquidation at " + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction)
        priceText = "at " + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction)
        state = snapshot.assessment.state
        stateWord = snapshot.assessment.label
        rowLabel = snapshot.assessment.rowLabel
    }

    /// The full label, `Caution · under 5% to liquidation` or `Danger`, nothing at Safe. VoiceOver reads this one.
    public let stateWord: String?
    /// The short label the row shows: `Caution · under 5%`, `Caution · over half lost` or `Danger`.
    public let rowLabel: String?

    /// Line two as one string: `4.3% to liquidation at $0.2118 · Caution · under 5%`.
    public var rowLine: String {
        "\(distanceText) to liquidation \(priceText)" + (rowLabel.map { " \u{00B7} \($0)" } ?? "")
    }

    /// The list's summary line: `3 open · Unrealised −$78.39, before fees`.
    public static func summary(_ snapshots: [PositionSnapshot]) -> String {
        let pnl = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL.cents }
        return "\(snapshots.count) open \u{00B7} Unrealised \(NumberFormat.signedDollars(pnl)), before fees"
    }
}
