import Foundation

public enum OrderKind: Hashable, Codable, Sendable {
    case market
    case limit(price: Decimal)
}

/// Take profit and stop loss prices. The product calls the pair "Auto close".
public struct AutoClose: Hashable, Codable, Sendable {
    public var takeProfit: Decimal?
    public var stopLoss: Decimal?

    public init(takeProfit: Decimal? = nil, stopLoss: Decimal? = nil) {
        self.takeProfit = takeProfit
        self.stopLoss = stopLoss
    }

    public static let none = AutoClose()

    public var isEmpty: Bool {
        takeProfit == nil && stopLoss == nil
    }
}

public struct Order: Hashable, Codable, Sendable {
    public let marketSymbol: String
    public let direction: Direction
    public let kind: OrderKind
    /// What the user puts in. Isolated margin: this is the most the position can lose.
    public let margin: Decimal
    /// Entry notional in dollars.
    public let size: Decimal
    public let leverage: Int
    public let autoClose: AutoClose

    public init(
        marketSymbol: String,
        direction: Direction,
        kind: OrderKind,
        margin: Decimal,
        size: Decimal,
        leverage: Int,
        autoClose: AutoClose = .none
    ) {
        self.marketSymbol = marketSymbol
        self.direction = direction
        self.kind = kind
        self.margin = margin
        self.size = size
        self.leverage = leverage
        self.autoClose = autoClose
    }
}
