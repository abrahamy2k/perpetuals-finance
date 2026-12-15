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
    }

    func testSignedPercent() {
        XCTAssertEqual(NumberFormat.signedPercent(.exact("0.1264")), "+12.64%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("-0.0075")), "\(minus)0.75%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("0.009")), "+0.90%")
        XCTAssertEqual(NumberFormat.signedPercent(.exact("-0.5385")), "\(minus)53.85%")
        XCTAssertEqual(NumberFormat.signedPercent(0), "0.00%")
    }

    func testDistanceAndFundingPercent() {
        XCTAssertEqual(NumberFormat.distancePercent(.exact("0.195")), "19.5%")
        XCTAssertEqual(NumberFormat.distancePercent(.exact("0.0434")), "4.3%")
        XCTAssertEqual(NumberFormat.distancePercent(1), "100.0%")
        XCTAssertEqual(NumberFormat.fundingPercent(.exact("0.000041")), "0.0041%")
        XCTAssertEqual(NumberFormat.fundingPercent(.exact("-0.000041")), "\(minus)0.0041%")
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
        XCTAssertEqual(NumberFormat.price(doge.liquidationPrice), "$0.2118")
        XCTAssertEqual(NumberFormat.distancePercent(doge.risk.distanceToLiquidation), "4.3%")
        XCTAssertEqual(NumberFormat.distancePercent(doge.risk.bufferLeft), "43.3%")
        XCTAssertEqual(NumberFormat.dollars(DemoData.accountSummary.equity), "$2,291.75")
        XCTAssertEqual(NumberFormat.compactDollars(DemoData.solStats.volume24h), "$5.93B")
        XCTAssertEqual(NumberFormat.fundingPercent(DemoData.solStats.fundingRatePerHour), "0.0041%")
    }
}
