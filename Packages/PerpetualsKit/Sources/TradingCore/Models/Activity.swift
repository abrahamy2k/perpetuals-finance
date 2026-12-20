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
        /// USDC sent on Arbitrum to an address. The amount includes the network fee.
        case sent(to: String)
    }

    public let id: String
    public let kind: Kind
    public let marketSymbol: String?
    /// Dollar effect on the account. For an opened position this is the margin committed;
    /// for a closed position it is the result after fees.
    public let amount: Decimal

    public init(id: String, kind: Kind, marketSymbol: String?, amount: Decimal) {
        self.id = id
        self.kind = kind
        self.marketSymbol = marketSymbol
        self.amount = amount
    }
}
