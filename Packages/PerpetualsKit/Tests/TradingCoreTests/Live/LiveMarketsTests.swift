import Foundation
import XCTest

@testable import TradingCore

/// Our markets in live mode: only those the venue lists, never a demo price in their place.
final class LiveMarketsTests: XCTestCase {
    private func snapshot() throws -> VenueSnapshot {
        try JSONDecoder().decode(VenueSnapshot.self, from: Fixtures.response("meta-and-asset-ctxs"))
    }

    func testOnlyListedMarketsInOurOrderWithVenueFigures() throws {
        let listed = LiveMarkets.listed(in: try snapshot())
        XCTAssertEqual(listed.map(\.id), ["BTC-USD", "ETH-USD", "SOL-USD", "DOGE-USD", "ARB-USD"])
        XCTAssertEqual(LiveMarkets.catalogue.count, 22)
        let sol = try XCTUnwrap(listed.first { $0.id == "SOL-USD" })
        XCTAssertEqual(sol.markPrice, .exact("187.01"))
        XCTAssertEqual(sol.maxLeverage, 20)
        XCTAssertEqual(sol.rules.maintenanceMarginRate, .exact("0.025"))
        XCTAssertEqual(sol.volume24h, 5_930_000_000)
        XCTAssertEqual(sol.market.price, .exact("187.01"))
        XCTAssertEqual(sol.market.maxLeverage, 20)
        XCTAssertEqual(sol.openInterest, Decimal(5_720_000) * .exact("187.01"))
        XCTAssertEqual(NumberFormat.signedPercent(try XCTUnwrap(sol.change24h)), "\(NumberFormat.minusSign)0.75%")
        let btc = try XCTUnwrap(listed.first)
        XCTAssertEqual(btc.margin.tiers.count, 2)
    }

    func testDelistedPrefixedAndUnknownNamesAreHidden() throws {
        let ours = [
            MarketListing(baseAsset: "LOOM", name: "Loom"),
            MarketListing(baseAsset: "PENGU", name: "Pudgy Penguins"),
            MarketListing(baseAsset: "XRP", name: "XRP"),
        ]
        XCTAssertEqual(LiveMarkets.listed(in: try snapshot(), catalogue: ours), [])
        XCTAssertFalse(LiveMarkets.isMatchable("kPENGU"))
        XCTAssertFalse(LiveMarkets.isMatchable("xyz:XYZ100"))
        XCTAssertTrue(LiveMarkets.isMatchable("BTC"))
    }

    func testChangeIsUnknownWithoutAPreviousDayPrice() {
        XCTAssertNil(LiveMarkets.change24h(mark: 10, previousDay: nil))
        XCTAssertNil(LiveMarkets.change24h(mark: 10, previousDay: 0))
        XCTAssertEqual(LiveMarkets.change24h(mark: 11, previousDay: 10), .exact("0.1"))
    }

    func testGainersRiseLosersFallAndTiesKeepOurOrder() {
        func live(_ ticker: String, _ change: Decimal?) -> LiveMarket {
            LiveMarket(
                listing: MarketListing(baseAsset: ticker, name: ticker),
                markPrice: 1, change24h: change, maxLeverage: 10, margin: VenueMarginRule(maxLeverage: 10),
                fundingRatePerHour: nil, openInterest: nil, volume24h: nil
            )
        }
        let markets = [
            live("A", .exact("0.02")), live("B", nil), live("C", .exact("0.05")), live("D", .exact("0.02")),
            live("E", .exact("-0.01")), live("F", .exact("-0.03")), live("G", 0),
        ]
        let ranked = LiveMarkets.gainersAndLosers(markets)
        XCTAssertEqual(ranked.gainers.map(\.listing.baseAsset), ["C", "A", "D"])
        XCTAssertEqual(ranked.losers.map(\.listing.baseAsset), ["F", "E"])
    }
}
