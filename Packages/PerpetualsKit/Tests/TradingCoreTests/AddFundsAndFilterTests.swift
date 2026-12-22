import XCTest

@testable import TradingCore

final class AddFundsTests: XCTestCase {
    func testCapAndPresets() {
        let available = DemoData.account.available
        XCTAssertEqual(AddFunds.evaluate(500, available: available), .valid(availableAfter: .exact("2450.14")))
        XCTAssertEqual(AddFunds.evaluate(9000, available: available), .limitReached(maximum: .exact("8049.86")))
        XCTAssertEqual(
            AddFunds.limitMessage(maximum: .exact("8049.86")),
            "Available can be at most $10,000.00. You can add up to $8,049.86."
        )
        XCTAssertEqual(AddFunds.evaluate(nil, available: available), .empty)
    }

    func testAccountCredit() {
        var account = DemoAccount()
        XCTAssertTrue(account.addFunds(1000))
        XCTAssertEqual(NumberFormat.dollars(account.available), "$2,950.14")
        XCTAssertEqual(account.history.first?.kind, .deposit)
        XCTAssertFalse(account.addFunds(9000))
        XCTAssertEqual(NumberFormat.dollars(account.available), "$2,950.14")
    }
}

final class MarketFilterTests: XCTestCase {
    private let markets = DemoData.specMarkets.map(LiveMarket.init(demo:))

    func testGainersLosersAnd80X() {
        XCTAssertEqual(
            MarketFilter(gainers: true).apply(markets).prefix(3).map(\.listing.baseAsset), ["SUI", "AVAX", "NEAR"])
        XCTAssertEqual(
            MarketFilter(losers: true).apply(markets).prefix(3).map(\.listing.baseAsset), ["RENDER", "LDO", "TIA"])
        XCTAssertEqual(MarketFilter(highLeverage: true).apply(markets).map(\.listing.baseAsset), ["BTC", "ARB"])
        let empty = MarketFilter(losers: true, highLeverage: true)
        XCTAssertTrue(empty.apply(markets).isEmpty)
        XCTAssertEqual(empty.emptyMessage(in: markets), "No markets match Losers and 80X.")
        XCTAssertEqual(MarketFilter(query: "sol").apply(markets).map(\.listing.baseAsset), ["SOL"])
        XCTAssertEqual(MarketFilter().apply(markets).count, 22)
    }
}
