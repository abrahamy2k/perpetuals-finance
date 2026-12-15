import Foundation

/// A repeatable random walk over a set of markets. Demo data, not real prices.
///
/// Each step moves every price by a whole number of basis points drawn from the seed,
/// so a given seed replays the same session in tests, previews and recordings.
public struct DemoPriceWalk: Sendable {
    public let maxStepBasisPoints: Int
    private var prices: [(symbol: String, price: Decimal)]
    private var generator: SeededGenerator
    private var sequence = 0

    public init(markets: [Market], seed: UInt64, maxStepBasisPoints: Int = 15) {
        precondition(maxStepBasisPoints > 0, "The step must be at least one basis point")
        self.maxStepBasisPoints = maxStepBasisPoints
        self.prices = markets.map { ($0.symbol, $0.price) }
        self.generator = SeededGenerator(seed: seed)
    }

    /// Advances every market by one step and returns the new prices.
    public mutating func next() -> [PriceTick] {
        sequence += 1
        let span = UInt64(2 * maxStepBasisPoints + 1)
        return prices.indices.map { index in
            let basisPoints = Int(generator.next() % span) - maxStepBasisPoints
            let exact = prices[index].price * (1 + Decimal(basisPoints) / 10_000)
            // Decimals follow the new price, so a price can cross a magnitude band.
            let scale = NumberFormat.priceScale(for: exact)
            let smallestPrice = Decimal(sign: .plus, exponent: -scale, significand: 1)
            let price = max(exact.rounded(scale: scale), smallestPrice)
            prices[index].price = price
            return PriceTick(symbol: prices[index].symbol, price: price, sequence: sequence)
        }
    }
}

/// The price feed used while the app has no venue behind it. Demo data, not real prices.
public struct DemoPriceFeed: PriceFeed {
    public let markets: [Market]
    public let seed: UInt64
    /// Time between steps in nanoseconds. Zero emits as fast as the consumer reads.
    public let intervalNanoseconds: UInt64
    /// Number of steps to emit before the stream finishes. `nil` runs until cancelled.
    public let stepLimit: Int?

    public init(
        markets: [Market],
        seed: UInt64,
        intervalNanoseconds: UInt64 = 1_000_000_000,
        stepLimit: Int? = nil
    ) {
        self.markets = markets
        self.seed = seed
        self.intervalNanoseconds = intervalNanoseconds
        self.stepLimit = stepLimit
    }

    public func ticks(for symbols: [String]) -> AsyncStream<PriceTick> {
        let selected = markets.filter { symbols.contains($0.symbol) }
        let seed = seed
        let interval = intervalNanoseconds
        let limit = stepLimit

        return AsyncStream { continuation in
            let task = Task {
                var walk = DemoPriceWalk(markets: selected, seed: seed)
                var steps = 0
                while !Task.isCancelled {
                    if let limit, steps >= limit { break }
                    for tick in walk.next() {
                        continuation.yield(tick)
                    }
                    steps += 1
                    if interval > 0 {
                        try? await Task.sleep(nanoseconds: interval)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
