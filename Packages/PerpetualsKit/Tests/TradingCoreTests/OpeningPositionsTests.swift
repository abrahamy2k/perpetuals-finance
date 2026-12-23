import Foundation
import XCTest

@testable import TradingCore

final class OpeningPositionsTests: XCTestCase {
    /// Home warns of the position closest to liquidation, so a visit opens with none to warn of, whatever the prices.
    func testAVisitOpensWithEveryPositionSafe() throws {
        let saved = SavedMarkets.load()
        for share in ["0.31", "0.5", "1", "1.7", "4.3"] {
            let markets = saved.map { market in
                LiveMarket(
                    listing: market.listing, markPrice: market.markPrice * Decimal.exact(share),
                    change24h: market.change24h, maxLeverage: market.maxLeverage, margin: market.margin,
                    rules: market.rules)
            }
            let account = try XCTUnwrap(DemoAccount.opening { id in markets.first { $0.id == id } })
            XCTAssertEqual(account.positions.count, 3)
            for position in account.positions {
                let market = try XCTUnwrap(markets.first { $0.id == position.marketSymbol })
                let snapshot = position.snapshot(markPrice: market.markPrice, rules: market.rules)
                XCTAssertEqual(snapshot.assessment.state, .safe, "\(position.id) at \(share)")
                XCTAssertGreaterThan(
                    snapshot.risk.distanceToLiquidation, Decimal.exact("0.08"), "\(position.id) at \(share)")
            }
        }
    }
}
