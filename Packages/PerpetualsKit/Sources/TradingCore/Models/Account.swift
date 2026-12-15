import Foundation

public struct Account: Hashable, Codable, Sendable {
    /// Dollars free to trade or withdraw.
    public var available: Decimal

    public init(available: Decimal) {
        self.available = available
    }

    public func summary(of snapshots: [PositionSnapshot]) -> AccountSummary {
        AccountSummary(available: available, snapshots: snapshots)
    }
}

public struct AccountSummary: Hashable, Sendable {
    public let available: Decimal
    public let marginInPositions: Decimal
    public let unrealisedPnL: Decimal
    public let equity: Decimal

    /// Each position's PnL is settled to the cent before it is added, so the total
    /// always equals the sum of the rows the user can see.
    public init(available: Decimal, snapshots: [PositionSnapshot]) {
        let margin = snapshots.reduce(Decimal(0)) { $0 + $1.position.margin }
        let pnl = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL.cents }
        self.available = available
        self.marginInPositions = margin
        self.unrealisedPnL = pnl
        self.equity = available + margin + pnl
    }
}
