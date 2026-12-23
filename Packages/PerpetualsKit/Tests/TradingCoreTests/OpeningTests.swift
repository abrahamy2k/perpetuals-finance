import XCTest

@testable import TradingCore

/// How a visit opens: nothing at risk, so Home has no warning until the person takes a risk.
final class OpeningTests: XCTestCase {
    private let saved = Dictionary(uniqueKeysWithValues: SavedMarkets.load().map { ($0.id, $0) })

    private func states(_ doge: OpeningPositions.Doge) throws -> [String: RiskState] {
        let positions = try XCTUnwrap(OpeningPositions.placed(on: { saved[$0] }, doge: doge))
        return Dictionary(
            uniqueKeysWithValues: positions.compactMap { position in
                saved[position.marketSymbol].map {
                    (position.id, position.snapshot(markPrice: $0.markPrice, rules: $0.rules).assessment.state)
                }
            })
    }

    func testAVisitOpensWithNothingAtRisk() throws {
        XCTAssertEqual(try states(.calm), ["demo-sol-long": .safe, "demo-eth-short": .safe, "demo-doge-long": .safe])
        let account = try XCTUnwrap(DemoAccount.opening(on: { saved[$0] }, doge: .calm))
        let overview = HomeOverview(
            account: account.account, positions: account.positions, markets: Array(saved.values))
        XCTAssertNil(overview.safetyLine)
    }

    func testDogeCanStillOpenInCaution() throws {
        XCTAssertEqual(try states(.caution)["demo-doge-long"], .caution)
    }

    func testTheCalmDogeIsFarFromLiquidationAndAtASmallLoss() throws {
        let doge = try XCTUnwrap(saved["DOGE-USD"])
        let positions = try XCTUnwrap(OpeningPositions.placed(on: { saved[$0] }, doge: .calm))
        let position = try XCTUnwrap(positions.first { $0.marketSymbol == "DOGE-USD" })
        let snapshot = position.snapshot(markPrice: doge.markPrice, rules: doge.rules)
        XCTAssertGreaterThan(snapshot.risk.distanceToLiquidation, Decimal.exact("0.13"))
        XCTAssertLessThan(snapshot.unrealisedPnL, 0)
        XCTAssertGreaterThan(snapshot.unrealisedPnL, -30)
    }
}
