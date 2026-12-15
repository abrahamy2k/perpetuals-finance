import Foundation

public struct PriceTick: Hashable, Sendable {
    public let symbol: String
    public let price: Decimal
    /// Position of this tick in the feed, starting at 1.
    public let sequence: Int

    public init(symbol: String, price: Decimal, sequence: Int) {
        self.symbol = symbol
        self.price = price
        self.sequence = sequence
    }
}

/// A source of live prices. The demo feed and any real feed sit behind this protocol.
public protocol PriceFeed: Sendable {
    func ticks(for symbols: [String]) -> AsyncStream<PriceTick>
}
