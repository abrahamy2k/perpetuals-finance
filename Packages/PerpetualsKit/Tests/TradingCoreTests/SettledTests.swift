import Foundation
import XCTest

@testable import TradingCore

/// A value that is exactly on a step shows that step, at any price: the fault these hold off depends on the price.
final class SettledTests: XCTestCase {
    /// Prices of every size, and their neighbours a tick away.
    private var prices: [Decimal] {
        var generator = SeededGenerator(seed: 3)
        let ends = ["0.12433", "0.1719", "0.17", "1", "3", "57.332", "118142.72", "0.000007", "45284"]
        return ends.map { Decimal.exact($0) }
            + (0..<3_000).map { index in
                Decimal(Int(generator.next() % 9_999_999) + 1)
                    * Decimal(sign: .plus, exponent: -(index % 9), significand: 1)
            }
    }

    private func reading(_ direction: Direction, _ price: Decimal, _ leverage: Int, _ maximum: Int) -> LeverageReading {
        let market = Market(
            symbol: "X-USD", baseAsset: "X", name: "X", price: price, change24h: 0, maxLeverage: maximum)
        return LeverageReading(
            market: market, direction: direction, leverage: leverage, margin: 100,
            rules: .live(margin: VenueMarginRule(maxLeverage: maximum)))
    }

    /// Long at leverage L under a maximum of M: (1/L − 1/2M) ÷ (1 − 1/2M). These are exact: 3X of 3 is 20%, 2X of 3 is
    /// 40%, 5X of 5 is a ninth. The short of 3X of 3 is a seventh.
    func testAnExactDistanceReadsAsItselfAtEveryPrice() {
        for price in prices {
            XCTAssertEqual(reading(.long, price, 3, 3).distanceText, "20.0%", "\(price)")
            XCTAssertEqual(reading(.long, price, 2, 3).distanceText, "40.0%", "\(price)")
            XCTAssertEqual(reading(.long, price, 1, 3).distanceText, "100.0%", "\(price)")
            XCTAssertEqual(reading(.long, price, 5, 5).distanceText, "11.1%", "\(price)")
            XCTAssertEqual(reading(.short, price, 3, 3).distanceText, "14.2%", "\(price)")
        }
    }

    /// The same figure decides the state: exactly 5% is not under 5%, and exactly 2% is not under 2%.
    func testAnExactThresholdIsNotCrossed() {
        for price in prices {
            for (share, state) in [("0.95", RiskState.safe), ("0.98", .caution)] {
                // The liquidation price as a third of three times it, cut at its last digit as a division leaves it.
                let cut = price * .exact(share) / 3 * 3
                let distance = TradingMath.distanceToLiquidation(
                    direction: .long, markPrice: price, liquidationPrice: cut)
                XCTAssertEqual(RiskRule.standard.state(byDistance: distance), state, "\(price)")
            }
        }
    }

    func testRoundingSettlesFirst() {
        let almost = Decimal.exact("0.19999999999999999999999999999999999999")
        XCTAssertEqual(almost.rounded(scale: 3, toward: .down), .exact("0.2"))
        XCTAssertEqual(
            Decimal.exact("0.2000000000000000000000000000000001").rounded(scale: 3, toward: .up), .exact("0.2"))
        XCTAssertEqual(NumberFormat.riskPercent(almost), "20.0%")
        // What is really under the step stays under it.
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.1999999999")), "19.9%")
        XCTAssertEqual(Decimal.exact("-0.199").rounded(scale: 2, toward: .down), .exact("-0.2"))
        XCTAssertEqual(Decimal.settled(.exact("0.000000000000000000005")), .exact("0.00000000000000000001"))
    }
}
