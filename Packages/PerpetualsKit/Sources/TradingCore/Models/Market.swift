import Foundation

public enum Direction: String, CaseIterable, Codable, Sendable {
    case long
    case short
}

/// A perpetual market, quoted in dollars.
public struct Market: Identifiable, Hashable, Codable, Sendable {
    /// Market name as shown to the user, for example `SOL-USD`.
    public let symbol: String
    /// Ticker of the underlying asset, for example `SOL`.
    public let baseAsset: String
    public let name: String
    public var price: Decimal
    /// Change over the last 24 hours as a fraction: `-0.0075` is minus 0.75 percent.
    public var change24h: Decimal
    public let maxLeverage: Int
    /// What its orders and positions are worked out with.
    public var rules = TradingRules.demo

    public var id: String { symbol }

    public init(
        symbol: String,
        baseAsset: String,
        name: String,
        price: Decimal,
        change24h: Decimal,
        maxLeverage: Int,
        rules: TradingRules = .demo
    ) {
        self.symbol = symbol
        self.baseAsset = baseAsset
        self.name = name
        self.price = price
        self.change24h = change24h
        self.maxLeverage = maxLeverage
        self.rules = rules
    }
}

public struct MarketStats: Hashable, Codable, Sendable {
    public let volume24h: Decimal
    public let high24h: Decimal
    public let openInterest: Decimal
    /// Funding rate per hour as a fraction. Longs pay shorts when it is positive.
    public let fundingRatePerHour: Decimal

    public init(volume24h: Decimal, high24h: Decimal, openInterest: Decimal, fundingRatePerHour: Decimal) {
        self.volume24h = volume24h
        self.high24h = high24h
        self.openInterest = openInterest
        self.fundingRatePerHour = fundingRatePerHour
    }
}
