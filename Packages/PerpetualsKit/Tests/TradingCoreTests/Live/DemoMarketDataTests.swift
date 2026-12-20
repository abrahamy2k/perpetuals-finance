import Foundation
import XCTest

@testable import TradingCore

/// Demo mode: the deterministic walk over the demo markets, never Stale, never mixed with live prices.
final class DemoMarketDataTests: XCTestCase {
    func testDemoMarketsUseTheDemoRulesAndAreAlwaysWritable() async throws {
        let data = DemoMarketData(seed: 7, now: { 0 }, sleep: { _ in try await WaitLog.forever() })
        XCTAssertEqual(data.source, .demo)
        let markets = await data.markets()
        XCTAssertEqual(markets.map(\.id), DemoData.specMarkets.map(\.symbol))
        XCTAssertEqual(markets.first?.rules, TradingRules.demo)
        let state = await data.state("SOL-USD")
        let writable = await data.canWrite("SOL-USD")
        let unknown = await data.state("HYPE-USD")
        XCTAssertEqual(state, .live)
        XCTAssertTrue(writable)
        XCTAssertEqual(unknown, .stale)
    }

    /// The demo session walks all 22 markets of the demo dataset (SUI, RAY, NEAR up; RENDER, HIVE, TIA down), so a demo Home has its gainers and losers.
    func testTheDemoSessionWalksAllTwentyTwoSpecMarkets() async {
        let data = DemoMarketData(seed: 7, now: { 0 }, sleep: { _ in try await WaitLog.forever() })
        let markets = await data.markets()
        XCTAssertEqual(markets.map(\.listing.baseAsset), LiveMarkets.catalogue.map(\.baseAsset))
        let ranked = LiveMarkets.gainersAndLosers(markets)
        XCTAssertEqual(ranked.gainers.map(\.listing.baseAsset), ["SUI", "RAY", "NEAR"])
        XCTAssertEqual(ranked.losers.map(\.listing.baseAsset), ["RENDER", "HIVE", "TIA"])
        let tia = await data.market("TIA-USD")
        XCTAssertEqual(tia.map { NumberFormat.price($0.markPrice) }, "$1.62")
    }

    func testEveryDemoMarketCanBeLookedUp() {
        XCTAssertEqual(DemoData.specMarkets.compactMap { DemoData.market($0.symbol) }.count, 22)
        XCTAssertEqual(DemoData.market("SUI-USD")?.price, .exact("3.86"))
        XCTAssertNil(DemoData.market("POLS-USD"))
        XCTAssertNil(DemoData.market("HYPE-USD"))
    }

    func testTheWalkIsTheSeededDemoWalk() async throws {
        let data = DemoMarketData(seed: 7, now: { 42 }, sleep: { _ in try await WaitLog.forever() })
        var reference = DemoPriceWalk(markets: DemoData.specMarkets, seed: 7)
        for _ in 0..<3 {
            let events = await data.step()
            let expected = reference.next().map { "\($0.symbol) \($0.price)" }
            let prices = events.compactMap { event -> String? in
                guard case .price(let market, 42) = event else { return nil }
                return "\(market.id) \(market.markPrice)"
            }
            XCTAssertEqual(prices, expected)
        }
    }

    func testAListenerGetsTheMarketsThenWalkedPrices() async throws {
        let steps = WaitLog()
        let data = DemoMarketData(
            seed: 7, now: { 0 },
            sleep: { _ in
                if steps.record(.refresh) > 1 { try await WaitLog.forever() }
            }
        )
        let collected = collectMarketEvents(data.events()) { events in events.count >= 1 + DemoData.specMarkets.count }
        let events = await collected.value
        guard case .markets(let markets) = events.first else { return XCTFail("Expected the markets first") }
        XCTAssertEqual(markets.count, DemoData.specMarkets.count)
        XCTAssertEqual(events.dropFirst().filter { $0.isPrice(of: nil) }.count, DemoData.specMarkets.count)
    }

    func testTheFactoryNeverMixesSources() {
        let client = HyperliquidClient(
            http: URLSessionVenueHTTP(), sockets: URLSessionVenueSockets(), wait: { _ in throw Stop() }
        )
        XCTAssertEqual(MarketDataSessions.make(.demo, client: client).source, .demo)
        XCTAssertEqual(MarketDataSessions.make(.live, client: client).source, .live)
    }
}
