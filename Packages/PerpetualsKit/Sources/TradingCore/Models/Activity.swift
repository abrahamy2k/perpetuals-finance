import Foundation

/// One line of the account history.
public struct ActivityEntry: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case opened(direction: Direction, leverage: Int, size: Decimal, entryPrice: Decimal)
        case closed(direction: Direction, leverage: Int, margin: Decimal, entryPrice: Decimal, exitPrice: Decimal)
        case stopLoss(direction: Direction, leverage: Int, margin: Decimal, entryPrice: Decimal, exitPrice: Decimal)
        case funding
        case deposit
        /// A Home reward credited to available, once per account and card. It carries its market and no position.
        case reward
        /// Margin added to an open position. The amount is the margin moved, negative for available.
        case marginAdded(direction: Direction, leverage: Int)
        /// The mark reached the liquidation price: the margin is lost.
        case liquidated(direction: Direction, leverage: Int)
        /// A take profit or stop loss filled at its own price.
        case autoClosed(takeProfit: Bool, direction: Direction, leverage: Int, margin: Decimal)
        /// A limit order placed; its margin moved to reserved.
        case limitPlaced(direction: Direction, leverage: Int)
        /// A resting limit order cancelled; its margin returned.
        case orderCancelled(direction: Direction, leverage: Int)
        /// USDC sent on Arbitrum to an address. The amount includes the network fee.
        case sent(to: String)
        /// A pending write that resolved as rejected or not sent: nothing moved (flows.md §6 v2.5).
        case notCompleted(title: String)
    }

    public let id: String
    public let kind: Kind
    public let marketSymbol: String?
    /// Dollar effect on the account. For an opened position this is the margin committed;
    /// for a closed position it is the result after fees.
    public let amount: Decimal
    /// When it happened. Shown as relative time ("2h ago", "1d ago"), never as a date.
    public var at: Date?
    /// The position the event belongs to, so a position's Recent activity lists only its own events
    /// (flows.md §5 J, v2.4). `nil` for cash and order events.
    public var positionID: String?
    /// The change in available this event caused, as Wallet shows it (flows.md §8 v2.6); nil when none.
    public var cashMove: CashMove?

    public init(
        id: String,
        kind: Kind,
        marketSymbol: String?,
        amount: Decimal,
        at: Date? = nil,
        positionID: String? = nil,
        cashMove: CashMove? = nil
    ) {
        self.cashMove = cashMove
        self.id = id
        self.kind = kind
        self.marketSymbol = marketSymbol
        self.amount = amount
        self.at = at
        self.positionID = positionID
    }
}

/// A Wallet ledger row (flows.md §8 v2.6): the amount is the change in available, the note names what is inside.
/// "Opened SOL long · −$70.18 · Incl. $0.18 fee".
public struct CashMove: Hashable, Sendable {
    public let title: String
    public let amount: Decimal
    public let note: String

    public init(title: String, amount: Decimal, note: String) {
        self.title = title
        self.amount = amount
        self.note = note
    }

    /// A reward credited to available: `Reward · +$5.00 · To available`.
    public static func reward(_ amount: Decimal) -> CashMove {
        CashMove(title: "Reward", amount: amount, note: "To available")
    }

    static func fee(_ fee: Decimal) -> String { "Incl. \(NumberFormat.dollars(fee)) fee" }
    static func after(_ fee: Decimal) -> String { "After \(NumberFormat.dollars(fee)) fee" }
}
