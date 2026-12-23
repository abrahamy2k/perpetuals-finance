import Foundation
import XCTest

@testable import TradingCore

final class NumberFormatTests: XCTestCase {
    private let minus = "\u{2212}"

    func testDollars() {
        XCTAssertEqual(NumberFormat.dollars(.exact("1950.14")), "$1,950.14")
        XCTAssertEqual(NumberFormat.dollars(350), "$350.00")
        XCTAssertEqual(NumberFormat.dollars(.exact("2291.75")), "$2,291.75")
        XCTAssertEqual(NumberFormat.dollars(.exact("0.175")), "$0.18")
        XCTAssertEqual(NumberFormat.dollars(.exact("-107.69")), "\(minus)$107.69")
        XCTAssertEqual(NumberFormat.dollars(1_234_567), "$1,234,567.00")
    }

    func testSignedDollars() {
        XCTAssertEqual(NumberFormat.signedDollars(.exact("8.85")), "+$8.85")
        XCTAssertEqual(NumberFormat.signedDollars(.exact("248.11")), "+$248.11")
        XCTAssertEqual(NumberFormat.signedDollars(.exact("-107.69")), "\(minus)$107.69")
        XCTAssertEqual(NumberFormat.signedDollars(0), "$0.00")
    }

    func testZeroNeverCarriesASign() {
        XCTAssertEqual(NumberFormat.signedDollars(.exact("-0.004")), "$0.00")
        XCTAssertEqual(NumberFormat.signedDollars(.exact("0.004")), "$0.00")
        XCTAssertEqual(NumberFormat.dollars(.exact("-0.004")), "$0.00")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("-0.00004")), "0.00%")
    }

    func testPriceDecimalsFollowMagnitude() {
        XCTAssertEqual(NumberFormat.price(.exact("118142.72")), "$118,142.72")
        XCTAssertEqual(NumberFormat.price(.exact("187.01")), "$187.01")
        XCTAssertEqual(NumberFormat.price(.exact("189.98")), "$189.98")
        XCTAssertEqual(NumberFormat.price(1), "$1.00")
        XCTAssertEqual(NumberFormat.price(.exact("0.8204")), "$0.8204")
        XCTAssertEqual(NumberFormat.price(.exact("0.2214")), "$0.2214")
        XCTAssertEqual(NumberFormat.price(.exact("0.1")), "$0.1000")
        XCTAssertEqual(NumberFormat.price(.exact("0.036704")), "$0.036704")
        XCTAssertEqual(NumberFormat.price(.exact("0.21177")), "$0.2118")
    }

    func testPriceThatRoundsIntoTheNextBandUsesThatBand() {
        XCTAssertEqual(NumberFormat.price(.exact("0.99999")), "$1.00")
        XCTAssertEqual(NumberFormat.price(.exact("0.0999999")), "$0.1000")
        XCTAssertEqual(NumberFormat.price(.exact("0.09999")), "$0.099990")
    }

    func testCompactDollarsForMarketStats() {
        XCTAssertEqual(NumberFormat.compactDollars(5_930_000_000), "$5.93B")
        XCTAssertEqual(NumberFormat.compactDollars(1_070_000_000), "$1.07B")
        XCTAssertEqual(NumberFormat.compactDollars(42_500_000), "$42.50M")
        XCTAssertEqual(NumberFormat.compactDollars(12_340), "$12.34K")
        XCTAssertEqual(NumberFormat.compactDollars(.exact("812.52")), "$812.52")
    }

    func testCompactDollarsRollOverToTheNextUnitAndKeepTheSign() {
        XCTAssertEqual(NumberFormat.compactDollars(999_999), "$1.00M")
        XCTAssertEqual(NumberFormat.compactDollars(999_994), "$999.99K")
        XCTAssertEqual(NumberFormat.compactDollars(-42_500_000), "\(minus)$42.50M")
        XCTAssertEqual(NumberFormat.compactDollars(-999_999), "\(minus)$1.00M")
    }

    /// The unit comes from the value after rounding, from $1,000 up to T.
    func testCompactDollarsChooseTheUnitAfterRounding() {
        XCTAssertEqual(NumberFormat.compactDollars(.exact("999.995")), "$1.00K")
        XCTAssertEqual(NumberFormat.compactDollars(.exact("999.994")), "$999.99")
        XCTAssertEqual(NumberFormat.compactDollars(999_999_999_999), "$1.00T")
        XCTAssertEqual(NumberFormat.compactDollars(5_930_000_000_000), "$5.93T")
    }

    func testSignedPercent() {
        XCTAssertEqual(NumberFormat.signedPercent(.exact("0.1264")), "+12.64%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("-0.0075")), "\(minus)0.75%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("0.009")), "+0.90%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("-0.5385")), "\(minus)53.85%")
        XCTAssertEqual(NumberFormat.signedPercent(0), "0.00%")
    }

    /// Distance and buffer round down, so a rounded figure never reads safer than the exact one.
    func testRiskPercentRoundsDown() {
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.195")), "19.5%")
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.21482")), "21.4%")
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.0434")), "4.3%")
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.0075")), "0.75%")
        XCTAssertEqual(NumberFormat.riskPercent(0), "0.00%")
        XCTAssertEqual(NumberFormat.bufferPercent(1), "100%")
        XCTAssertEqual(NumberFormat.bufferPercent(.exact("0.11156")), "11.1%")
        XCTAssertEqual(NumberFormat.percent(.exact("0.0017645")), "0.18%")
        XCTAssertEqual(NumberFormat.meterMarker(.exact("0.975")), "97.5%")
    }

    /// The liquidation price rounds toward the mark: up for a long, down for a short.
    func testLiquidationPriceRoundsTowardTheMark() {
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("150.54305"), direction: .long), "$150.55")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("223.47695"), direction: .short), "$223.47")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("146.832"), direction: .long), "$146.84")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("4207.5375"), direction: .short), "$4,207.53")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.20592"), direction: .long), "$0.2060")
    }

    /// The band of a liquidation price comes from the value rounded toward the mark, never from the raw value.
    func testLiquidationPriceBandFollowsTheRoundedValue() {
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.99994"), direction: .long), "$1.00")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.99994"), direction: .short), "$0.9999")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.99996"), direction: .short), "$0.9999")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.0999991"), direction: .long), "$0.1000")
        XCTAssertEqual(NumberFormat.liquidationPrice(.exact("0.0999999"), direction: .short), "$0.099999")
    }

    func testFundingAndEffectiveLeverage() {
        XCTAssertEqual(NumberFormat.fundingPercent(.exact("0.000041")), "0.0041%")
        XCTAssertEqual(NumberFormat.fundingPercent(.exact("-0.000041")), "\(minus)0.0041%")
        XCTAssertEqual(NumberFormat.effectiveLeverage(8), "8X")
        XCTAssertEqual(NumberFormat.effectiveLeverage(.exact("7.5")), "7.5X")
    }

    func testRegionSeparators() {
        let commaDecimal = Separators(decimal: ",", grouping: ".")
        XCTAssertEqual(NumberFormat.dollars(.exact("1950.14"), separators: commaDecimal), "$1.950,14")
        XCTAssertEqual(NumberFormat.riskPercent(.exact("0.195"), separators: commaDecimal), "19,5%")
        XCTAssertEqual(NumberFormat.quantity(.exact("1.87156"), asset: "SOL", separators: commaDecimal), "1,8716 SOL")
        XCTAssertEqual(Separators(locale: Locale(identifier: "en_US_POSIX")), .us)
    }

    func testLeverageAndQuantity() {
        XCTAssertEqual(NumberFormat.leverage(5), "5X")
        XCTAssertEqual(NumberFormat.leverage(80), "80X")
        XCTAssertEqual(NumberFormat.quantity(.exact("1.87156"), asset: "SOL"), "1.8716 SOL")
        XCTAssertEqual(NumberFormat.quantity(.exact("8547.0085"), asset: "DOGE"), "8,547.0085 DOGE")
        XCTAssertEqual(NumberFormat.quantity(.exact("2.5"), asset: "ETH"), "2.5 ETH")
        XCTAssertEqual(NumberFormat.quantity(100, asset: "XRP"), "100 XRP")
    }

    /// The original design shipped "+$.248.11", "$5,93B" and "$189,98".
    func testBrokenFormatsFromTheOriginalDesignCannotBeProduced() {
        let outputs = [
            NumberFormat.signedDollars(.exact("248.11")),
            NumberFormat.compactDollars(5_930_000_000),
            NumberFormat.price(.exact("189.98")),
        ]
        XCTAssertEqual(outputs, ["+$248.11", "$5.93B", "$189.98"])
        for output in outputs {
            XCTAssertFalse(output.contains("$."))
            XCTAssertFalse(output.hasSuffix(","))
        }
    }

    func testDemoPositionsAsDisplayed() throws {
        let doge = try XCTUnwrap(DemoData.snapshots.first { $0.position.id == "demo-doge-long" })
        XCTAssertEqual(NumberFormat.signedDollars(doge.unrealisedPnL), "\(minus)$107.69")
        XCTAssertEqual(NumberFormat.signedPercent(doge.returnOnMargin), "\(minus)53.85%")
        XCTAssertEqual(NumberFormat.liquidationPrice(doge.liquidationPrice, direction: .long), "$0.2118")
        XCTAssertEqual(NumberFormat.riskPercent(doge.risk.distanceToLiquidation), "4.3%")
        XCTAssertEqual(NumberFormat.bufferPercent(doge.risk.bufferLeft), "43.3%")
        XCTAssertEqual(NumberFormat.dollars(DemoData.accountSummary.equity), "$2,291.75")
        XCTAssertEqual(NumberFormat.compactDollars(DemoData.solStats.volume24h), "$5.93B")
        XCTAssertEqual(NumberFormat.fundingPercent(DemoData.solStats.fundingRatePerHour), "0.0041%")
    }

    /// The whole way is written plainly only when there is no liquidation price.
    func testTheDistanceOfAPositionThatCannotBeLiquidated() {
        XCTAssertEqual(NumberFormat.distancePercent(1, liquidation: 0), "100%")
        XCTAssertEqual(NumberFormat.distancePercent(1, liquidation: 374), "100.0%")
        XCTAssertEqual(NumberFormat.distancePercent(.exact("0.1950"), liquidation: 150), "19.5%")
    }
}
