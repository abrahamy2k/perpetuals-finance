import Foundation

/// One line of the account history.
public struct ActivityEntry: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case opened(direction: Direction, leverage: Int, size: Decimal, entryPrice: Decimal)
        case closed(direction: Direction, leverage: Int, margin: Decimal, entryPrice: Decimal, exitPrice: Decimal)
        case stopLoss(direction: Direction, leverage: Int, margin: Decimal, entryPrice: Decimal, exitPrice: Decimal)
        case funding
        case deposit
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
    }

    public let id: String
    public let kind: Kind
    public let marketSymbol: String?
    /// Dollar effect on the account. For an opened position this is the margin committed;
    /// for a closed position it is the result after fees.
    public let amount: Decimal
    /// When it happened. Shown as relative time ("2h ago", "Yesterday"), never as a date.
    public var at: Date?

    public init(id: String, kind: Kind, marketSymbol: String?, amount: Decimal, at: Date? = nil) {
        self.id = id
        self.kind = kind
        self.marketSymbol = marketSymbol
        self.amount = amount
        self.at = at
    }
}
