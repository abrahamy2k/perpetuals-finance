import Foundation
import XCTest

@testable import TradingCore

final class PriceFeedTests: XCTestCase {
    private let markets = DemoData.markets

    private func series(seed: UInt64, steps: Int) -> [[PriceTick]] {
        var walk = DemoPriceWalk(markets: markets, seed: seed)
        return (0..<steps).map { _ in walk.next() }
    }

    func testGeneratorIsDeterministic() {
        var first = SeededGenerator(seed: 42)
        var second = SeededGenerator(seed: 42)
        var other = SeededGenerator(seed: 43)
        let a = (0..<5).map { _ in first.next() }
        let b = (0..<5).map { _ in second.next() }
        let c = (0..<5).map { _ in other.next() }
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testSameSeedReplaysTheSameSession() {
        XCTAssertEqual(series(seed: 7, steps: 50), series(seed: 7, steps: 50))
        XCTAssertNotEqual(series(seed: 7, steps: 50), series(seed: 8, steps: 50))
    }

    func testEveryStepCoversEveryMarketInOrder() {
        let steps = series(seed: 1, steps: 3)
        for (index, step) in steps.enumerated() {
            XCTAssertEqual(step.map(\.symbol), markets.map(\.symbol))
            XCTAssertTrue(step.allSatisfy { $0.sequence == index + 1 })
        }
    }

    func testStepsStayWithinTheLimitAndKeepPriceDecimals() {
        var previous = Dictionary(uniqueKeysWithValues: markets.map { ($0.symbol, $0.price) })
        for step in series(seed: 2026, steps: 200) {
            for tick in step {
                guard let before = previous[tick.symbol] else {
                    return XCTFail("Unexpected market \(tick.symbol)")
                }
                XCTAssertGreaterThan(tick.price, 0)
                let scale = NumberFormat.priceScale(for: tick.price)
                XCTAssertEqual(tick.price, tick.price.rounded(scale: scale), "\(tick.symbol) keeps \(scale) decimals")
                let shown = Decimal.exact(String(NumberFormat.price(tick.price).filter { $0 != "$" && $0 != "," }))
                XCTAssertEqual(shown, tick.price, "\(tick.symbol) stores the price it shows")
                let smallest = Decimal(sign: .plus, exponent: -scale, significand: 1)
                let move = abs(tick.price - before)
                XCTAssertLessThanOrEqual(move, before * .exact("0.0015") + smallest)
                previous[tick.symbol] = tick.price
            }
        }
    }

    func testAPriceCanCrossIntoASmallerBand() {
        let market = Market(
            symbol: "TEST-USD", baseAsset: "TEST", name: "Test", price: 1, change24h: 0, maxLeverage: 5
        )
        var walk = DemoPriceWalk(markets: [market], seed: 5)
        let prices = (0..<400).map { _ in walk.next()[0].price }
        XCTAssertTrue(prices.contains { $0 < 1 }, "A price at $1.00 must be able to fall below it")
    }

    func testFeedEmitsTheRequestedMarketsAndFinishes() async {
        let feed = DemoPriceFeed(markets: markets, seed: 7, intervalNanoseconds: 0, stepLimit: 4)
        var ticks: [PriceTick] = []
        for await tick in feed.ticks(for: ["SOL-USD", "ETH-USD"]) {
            ticks.append(tick)
        }
        XCTAssertEqual(ticks.count, 8)
        XCTAssertEqual(Set(ticks.map(\.symbol)), ["SOL-USD", "ETH-USD"])
        XCTAssertEqual(ticks.last?.sequence, 4)
    }

    func testFeedMatchesTheWalkForTheSameSeed() async {
        let selected = markets.filter { $0.symbol == "SOL-USD" }
        var walk = DemoPriceWalk(markets: selected, seed: 11)
        let expected = (0..<5).flatMap { _ in walk.next() }

        let feed = DemoPriceFeed(markets: markets, seed: 11, intervalNanoseconds: 0, stepLimit: 5)
        var received: [PriceTick] = []
        for await tick in feed.ticks(for: ["SOL-USD"]) {
            received.append(tick)
        }
        XCTAssertEqual(received, expected)
    }

    func testCancellingTheConsumerStopsAnEndlessFeed() async {
        let feed = DemoPriceFeed(markets: markets, seed: 3, intervalNanoseconds: 0)
        var count = 0
        for await _ in feed.ticks(for: ["BTC-USD"]) {
            count += 1
            if count == 25 { break }
        }
        XCTAssertEqual(count, 25)
    }
}
