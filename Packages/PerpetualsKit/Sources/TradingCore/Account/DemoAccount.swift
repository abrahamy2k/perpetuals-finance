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
    /// What it would open at its price.
    public let preview: OrderPreview

    public init(preview: OrderPreview, id: String) {
        self.id = id
        self.preview = preview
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

    /// `At $180.00 · Margin $70.00`.
    public var detail: String {
        "At \(NumberFormat.price(limitPrice)) \u{00B7} Margin \(NumberFormat.dollars(margin))"
    }
}

/// The demo account as the session changes it: opens, limit orders, closes, added margin and sends.
/// Every balance moves in cents. Simulated funds: nothing leaves the device.
public struct DemoAccount: Hashable, Sendable {
    public internal(set) var available: Decimal
    public internal(set) var positions: [Position]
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
        cash: CashMove? = nil,
        at: Date = Date()
    ) {
        let entry = ActivityEntry(
            id: nextID("activity"), kind: kind, marketSymbol: symbol, amount: amount, at: at,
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

    /// Adds margin from available. Size is unchanged; the liquidation price moves away. False when nothing was added:
    /// the balance or the size no longer allows it, or the position is gone.
    @discardableResult
    public mutating func addMargin(positionID: String, amount: Decimal) -> Bool {
        guard amount > 0, amount <= available, let index = positions.firstIndex(where: { $0.id == positionID }),
            positions[index].margin + amount <= positions[index].size
        else { return false }
        available -= amount
        positions[index].margin += amount
        let position = positions[index]
        record(
            .marginAdded(direction: position.direction, leverage: position.leverage),
            symbol: position.marketSymbol, amount: amount, positionID: positionID,
            cash: CashMove(title: "Margin added", amount: -amount, note: "To position")
        )
        return true
    }

    /// A limit the price reached: the position it opened, or none when its fee did not fit and it was cancelled.
    public struct LimitResult: Hashable, Sendable {
        public let orderID: String
        public let preview: OrderPreview
        public let positionID: String?

        private var name: String {
            "\(DemoAccount.base(preview.marketSymbol)) limit \(preview.direction.rawValue)"
        }

        public var text: String {
            guard positionID == nil else { return "\(name) filled at \(NumberFormat.price(preview.entryPrice))." }
            return "\(name) cancelled. Not enough available for its \(NumberFormat.dollars(preview.fee.cents)) fee. "
                + "\(NumberFormat.dollars(preview.margin)) back to available."
        }
    }

    /// What happened on new marks: filled limit orders and triggered positions.
    public struct Events: Hashable, Sendable {
        /// The orders that opened a position.
        public var filled: [String] { limits.filter { $0.positionID != nil }.map(\.orderID) }

        public var triggered: [String] = []
        /// What became of each limit the price reached, in order.
        public var limits: [LimitResult] = []
        public var isEmpty: Bool { limits.isEmpty && triggered.isEmpty }
    }

    /// Applies new marks: a limit fills when the mark reaches its price (the fee is charged then,
    /// or it is cancelled when the fee does not fit), then
    /// each position checks liquidation first, then its stop loss and take profit.
    @discardableResult
    public mutating func process(
        marks: [String: Decimal], rules: TradingRules = DemoData.rules, fillIDs: [String] = []
    ) -> Events {
        process(marks: marks, fillIDs: fillIDs) { _ in rules }
    }

    /// The same, each market under its own rules.
    @discardableResult
    public mutating func process(
        marks: [String: Decimal], fillIDs: [String] = [], rulesFor: (String) -> TradingRules
    ) -> Events {
        var events = Events()
        var fillIDs = fillIDs
        for order in orders {
            guard let mark = marks[order.marketSymbol] else { continue }
            let reached = order.direction == .long ? mark <= order.limitPrice : mark >= order.limitPrice
            guard reached else { continue }
            let preview = OrderPreview(order: order, rules: rulesFor(order.marketSymbol))
            // One by one, each against its fee: the margin of one that is cancelled can pay the next.
            guard preview.fee.cents <= available else {
                cancel(orderID: order.id)
                pending.removeAll { if case .cancel(let asked) = $0.kind { asked.id == order.id } else { false } }
                events.limits.append(LimitResult(orderID: order.id, preview: preview, positionID: nil))
                continue
            }
            orders.removeAll { $0.id == order.id }
            available += order.margin
            let id = fillIDs.isEmpty ? nil : fillIDs.removeFirst()
            let position = open(preview, id: id, fromLimit: true)
            events.limits.append(LimitResult(orderID: order.id, preview: preview, positionID: position.id))
        }
        for position in positions {
            let rules = rulesFor(position.marketSymbol)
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

    /// Ends a send against the balance as it is now, never as it was when the sheet opened: fills, triggers and late
    /// writes keep moving it meanwhile. A send the balance no longer covers is not sent and charges nothing. Returns
    /// how it ended; an unknown one is left for the account to hold (`beginPending`).
    public mutating func settle(_ outcome: SendOutcome, _ quote: SendQuote) -> SendOutcome {
        switch outcome {
        case .notSent, .rejected:
            return outcome
        case .sent, .unknown:
            guard quote.total.cents <= available else { return .rejected }
            if outcome == .sent { apply(quote) }
            return outcome
        }
    }

    /// A confirmed send: amount and fee leave available now, whatever moved since the quote.
    public mutating func apply(_ quote: SendQuote) {
        available -= quote.total.cents
        record(.sent(to: quote.address.text), symbol: nil, amount: -quote.total)
    }
}
