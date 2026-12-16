import Foundation
import XCTest

@testable import TradingCore

/// The worked examples from the product specification: SOL at $187.01, $70 margin, 5X.
final class TradingMathTests: XCTestCase {
    private let rules = TradingRules.demo
    private let price = Decimal.exact("187.01")

    private func liquidation(_ direction: Direction, margin: Decimal = 70, size: Decimal = 350) -> Decimal {
        TradingMath.liquidationPrice(
            direction: direction,
            entryPrice: price,
            margin: margin,
            size: size,
            maintenanceMarginRate: rules.maintenanceMarginRate
        )
    }

    private func priceAt(return target: Decimal, _ direction: Direction) -> Decimal {
        TradingMath.price(forReturnOnMargin: target, direction: direction, entryPrice: price, leverage: 5)
    }

    func testSizeAndMarginFromEachOther() {
        XCTAssertEqual(TradingMath.size(margin: 70, leverage: 5), 350)
        XCTAssertEqual(TradingMath.size(margin: 15, leverage: 5), 75)
        XCTAssertEqual(TradingMath.marginForSize(350, leverage: 25), 14)
        XCTAssertEqual(TradingMath.marginForSize(350, leverage: 0), 0)
    }

    func testQuantityIsSizeDividedByPrice() {
        XCTAssertEqual(TradingMath.quantity(size: 350, price: price).rounded(scale: 4), .exact("1.8716"))
        XCTAssertEqual(TradingMath.quantity(size: 350, price: 0), 0)
    }

    func testLiquidationPriceFromMarginAndSize() {
        XCTAssertEqual(liquidation(.long), .exact("150.54305"))
        XCTAssertEqual(liquidation(.short), .exact("223.47695"))
        XCTAssertEqual(liquidation(.long, margin: 70, size: 1750), .exact("180.46465"))
        let distance = TradingMath.distanceToLiquidation(
            direction: .long, markPrice: price, liquidationPrice: liquidation(.long)
        )
        XCTAssertEqual(distance, .exact("0.195"))
    }

    func testMoveToLiquidationOfAFreshTicket() {
        let rate = rules.maintenanceMarginRate
        XCTAssertEqual(TradingMath.moveToLiquidation(leverage: 5, maintenanceMarginRate: rate), .exact("0.195"))
        XCTAssertEqual(TradingMath.moveToLiquidation(leverage: 25, maintenanceMarginRate: rate), .exact("0.035"))
        XCTAssertEqual(TradingMath.moveToLiquidation(leverage: 40, maintenanceMarginRate: rate), .exact("0.02"))
        XCTAssertEqual(TradingMath.moveToLiquidation(leverage: 80, maintenanceMarginRate: rate), .exact("0.0075"))
    }

    /// Past the liquidation price the distance and the buffer are zero.
    func testReadingsAreZeroOnceLiquidationIsCrossed() {
        let line = liquidation(.long)
        XCTAssertEqual(TradingMath.distanceToLiquidation(direction: .long, markPrice: 120, liquidationPrice: line), 0)
        XCTAssertEqual(TradingMath.distanceToLiquidation(direction: .long, markPrice: line, liquidationPrice: line), 0)
        XCTAssertEqual(
            TradingMath.bufferLeft(direction: .long, entryPrice: price, markPrice: 120, liquidationPrice: line), 0
        )
        XCTAssertEqual(TradingMath.distanceToLiquidation(direction: .long, markPrice: 0, liquidationPrice: 1), 0)
    }

    func testBufferLeftFromPrices() {
        let doge = TradingMath.bufferLeft(
            direction: .long,
            entryPrice: .exact("0.2340"),
            markPrice: .exact("0.2214"),
            liquidationPrice: .exact("0.21177")
        )
        XCTAssertEqual(doge.rounded(scale: 4), .exact("0.4332"))
        let inProfit = TradingMath.bufferLeft(
            direction: .short, entryPrice: .exact("3842.50"), markPrice: .exact("3790.12"),
            liquidationPrice: .exact("4207.5375")
        )
        XCTAssertEqual(inProfit, 1)
    }

    /// Multiplying before dividing keeps an exact result exact: −78.125% must read −78.13%.
    func testPnLFromTheSizeStaysExact() {
        let pnl = TradingMath.unrealisedPnL(
            direction: .long, size: 350, entryPrice: .exact("182.40"), markPrice: .exact("153.90")
        )
        XCTAssertEqual(pnl, .exact("-54.6875"))
        XCTAssertEqual(TradingMath.returnOnMargin(pnl: pnl, margin: 70), .exact("-0.78125"))
        let short = TradingMath.unrealisedPnL(
            direction: .short, size: 350, entryPrice: .exact("182.40"), markPrice: .exact("153.90")
        )
        XCTAssertEqual(short, -pnl)
    }

    func testTakeProfitAndStopLossPriceFromReturn() {
        let takeProfit = priceAt(return: .exact("0.5"), .long)
        let stopLoss = priceAt(return: .exact("-0.25"), .long)
        XCTAssertEqual(takeProfit.cents, .exact("205.71"))
        XCTAssertEqual(stopLoss.cents, .exact("177.66"))
        let gain = TradingMath.unrealisedPnL(direction: .long, size: 350, entryPrice: price, markPrice: takeProfit)
        XCTAssertEqual(gain.cents, 35)
    }

    func testPriceAndReturnAreInverse() {
        for direction in Direction.allCases {
            let target = Decimal.exact("-0.25")
            let stop = priceAt(return: target, direction)
            let back = TradingMath.returnOnMargin(atPrice: stop, direction: direction, entryPrice: price, leverage: 5)
            XCTAssertEqual(back.rounded(scale: 10), target)
        }
    }

    /// The original design showed a stop loss at $157.45 as minus 48 percent. It is minus 79.03.
    func testStopLossFromTheOriginalDesign() {
        let result = TradingMath.returnOnMargin(
            atPrice: .exact("157.45"), direction: .long, entryPrice: price, leverage: 5
        )
        XCTAssertEqual((result * 100).rounded(scale: 2), .exact("-79.03"))
    }

    func testLargestLossInDollars() {
        let rate = rules.maintenanceMarginRate
        XCTAssertEqual(TradingMath.largestLoss(margin: 200, size: 2000, maintenanceMarginRate: rate), 190)
        XCTAssertEqual(TradingMath.largestLoss(margin: 70, size: 350, maintenanceMarginRate: rate), .exact("68.25"))
    }

    func testFeesAtEachFill() {
        XCTAssertEqual(TradingMath.fee(notional: 350, rate: rules.feeRate), .exact("0.175"))
        let xrp = ClosedTrade(
            direction: .long, margin: 100, leverage: 10, entryPrice: .exact("3.40"), exitPrice: .exact("3.52")
        )
        XCTAssertEqual(TradingMath.realisedPnL(xrp, feeRate: rules.feeRate).cents, .exact("34.28"))
        let trx = ClosedTrade(
            direction: .short, margin: 50, leverage: 5, entryPrice: .exact("0.3340"), exitPrice: .exact("0.3412")
        )
        XCTAssertEqual(TradingMath.realisedPnL(trx, feeRate: rules.feeRate).cents, .exact("-5.64"))
    }

    func testFundingDirection() {
        let rate = Decimal.exact("0.000041")
        let long = TradingMath.fundingPerHour(direction: .long, size: 350, ratePerHour: rate)
        XCTAssertEqual(long.cents, .exact("-0.01"))
        XCTAssertEqual(TradingMath.fundingPerHour(direction: .short, size: 350, ratePerHour: rate), -long)
    }

    func testEffectiveLeveragePriceMoveAndSlippage() {
        XCTAssertEqual(TradingMath.effectiveLeverage(size: 2000, margin: 250), 8)
        XCTAssertEqual(TradingMath.effectiveLeverage(size: 2000, margin: 0), 0)
        XCTAssertEqual(TradingMath.priceMove(from: price, to: .exact("187.19701")), .exact("0.001"))
        let tolerance = Decimal.exact("0.005")
        let long = TradingMath.slippageLimit(direction: .long, acceptedPrice: price, tolerance: tolerance)
        let short = TradingMath.slippageLimit(direction: .short, acceptedPrice: price, tolerance: tolerance)
        XCTAssertEqual(long, .exact("187.94505"))
        XCTAssertEqual(short, .exact("186.07495"))
    }

    func testRounding() {
        XCTAssertEqual(Decimal.exact("0.175").cents, .exact("0.18"))
        XCTAssertEqual(Decimal.exact("-0.175").cents, .exact("-0.18"))
        XCTAssertEqual(Decimal.exact("146.832").rounded(scale: 2, toward: .up), .exact("146.84"))
        XCTAssertEqual(Decimal.exact("4207.5375").rounded(scale: 2, toward: .down), .exact("4207.53"))
        XCTAssertEqual(Decimal.exact("-1.234").rounded(scale: 2, toward: .up), .exact("-1.23"))
        XCTAssertEqual(Decimal.exact("-1.234").rounded(scale: 2, toward: .down), .exact("-1.24"))
        XCTAssertEqual(Decimal.exact("1.23").rounded(scale: 2, toward: .up), .exact("1.23"))
    }
}
