import Foundation
import XCTest

@testable import TradingCore

/// The worked examples from the product specification: SOL at $187.01, $70 margin, 5X.
final class TradingMathTests: XCTestCase {
    private let rules = TradingRules.demo
    private let price = Decimal.exact("187.01")

    func testSizeIsMarginTimesLeverage() {
        XCTAssertEqual(TradingMath.size(margin: 70, leverage: 5), 350)
        XCTAssertEqual(TradingMath.size(margin: 15, leverage: 5), 75)
    }

    func testQuantityIsSizeDividedByPrice() {
        let quantity = TradingMath.quantity(size: 350, price: price)
        XCTAssertEqual(quantity.rounded(scale: 4), .exact("1.8716"))
        XCTAssertEqual(TradingMath.quantity(size: 350, price: 0), 0)
    }

    func testLiquidationPriceLong() {
        let liquidation = TradingMath.liquidationPrice(
            direction: .long, entryPrice: price, leverage: 5, maintenanceMarginRate: rules.maintenanceMarginRate
        )
        XCTAssertEqual(liquidation.cents, .exact("150.54"))
        let distance = TradingMath.distanceToLiquidation(
            direction: .long, markPrice: price, liquidationPrice: liquidation
        )
        XCTAssertEqual((distance * 100).rounded(scale: 1), .exact("19.5"))
    }

    func testLiquidationPriceShort() {
        let liquidation = TradingMath.liquidationPrice(
            direction: .short, entryPrice: price, leverage: 5, maintenanceMarginRate: rules.maintenanceMarginRate
        )
        XCTAssertEqual(liquidation.cents, .exact("223.48"))
        let distance = TradingMath.distanceToLiquidation(
            direction: .short, markPrice: price, liquidationPrice: liquidation
        )
        XCTAssertEqual((distance * 100).rounded(scale: 1), .exact("19.5"))
    }

    /// Past the liquidation price the distance is zero, never a growing positive number.
    func testDistanceIsZeroOnceLiquidationIsCrossed() {
        let liquidation = Decimal.exact("150.54")
        XCTAssertEqual(
            TradingMath.distanceToLiquidation(direction: .long, markPrice: 120, liquidationPrice: liquidation), 0
        )
        XCTAssertEqual(
            TradingMath.distanceToLiquidation(
                direction: .long, markPrice: liquidation, liquidationPrice: liquidation
            ),
            0
        )
        XCTAssertEqual(
            TradingMath.distanceToLiquidation(direction: .short, markPrice: 250, liquidationPrice: .exact("223.48")), 0
        )
        XCTAssertEqual(TradingMath.distanceToLiquidation(direction: .long, markPrice: 0, liquidationPrice: 1), 0)
    }

    func testHighLeverageExample() {
        XCTAssertEqual(TradingMath.size(margin: 70, leverage: 25), 1750)
        let liquidation = TradingMath.liquidationPrice(
            direction: .long, entryPrice: price, leverage: 25, maintenanceMarginRate: rules.maintenanceMarginRate
        )
        XCTAssertEqual(liquidation.cents, .exact("180.46"))
        let move = TradingMath.moveToLiquidation(leverage: 25, maintenanceMarginRate: rules.maintenanceMarginRate)
        XCTAssertEqual(move, .exact("0.035"))
        let distance = TradingMath.distanceToLiquidation(
            direction: .long, markPrice: price, liquidationPrice: liquidation
        )
        XCTAssertEqual(NumberFormat.distancePercent(distance), "3.5%")
    }

    func testUnrealisedPnLAndReturnOnMargin() {
        let entry = Decimal.exact("182.40")
        let quantity = TradingMath.quantity(size: 350, price: entry)
        XCTAssertEqual(quantity.rounded(scale: 4), .exact("1.9189"))

        let pnl = TradingMath.unrealisedPnL(direction: .long, quantity: quantity, entryPrice: entry, markPrice: price)
        XCTAssertEqual(pnl.cents, .exact("8.85"))
        XCTAssertEqual((TradingMath.returnOnMargin(pnl: pnl, margin: 70) * 100).rounded(scale: 2), .exact("12.64"))

        let short = TradingMath.unrealisedPnL(
            direction: .short, quantity: quantity, entryPrice: entry, markPrice: price
        )
        XCTAssertEqual(short, -pnl)
    }

    func testTakeProfitAndStopLossPriceFromReturn() {
        let takeProfit = TradingMath.price(
            forReturnOnMargin: .exact("0.5"), direction: .long, entryPrice: price, leverage: 5
        )
        XCTAssertEqual(takeProfit.cents, .exact("205.71"))

        let stopLoss = TradingMath.price(
            forReturnOnMargin: .exact("-0.25"), direction: .long, entryPrice: price, leverage: 5
        )
        XCTAssertEqual(stopLoss.cents, .exact("177.66"))

        let quantity = TradingMath.quantity(size: 350, price: price)
        let gain = TradingMath.unrealisedPnL(
            direction: .long, quantity: quantity, entryPrice: price, markPrice: takeProfit
        )
        let loss = TradingMath.unrealisedPnL(
            direction: .long, quantity: quantity, entryPrice: price, markPrice: stopLoss
        )
        XCTAssertEqual(gain.cents, 35)
        XCTAssertEqual(loss.cents, .exact("-17.50"))
    }

    func testPriceAndReturnAreInverse() {
        for direction in Direction.allCases {
            let target = Decimal.exact("-0.25")
            let stop = TradingMath.price(
                forReturnOnMargin: target, direction: direction, entryPrice: price, leverage: 5
            )
            let back = TradingMath.returnOnMargin(atPrice: stop, direction: direction, entryPrice: price, leverage: 5)
            XCTAssertEqual(back.rounded(scale: 10), target)
        }
        let shortStop = TradingMath.price(
            forReturnOnMargin: .exact("-0.25"), direction: .short, entryPrice: price, leverage: 5
        )
        XCTAssertGreaterThan(shortStop, price)
    }

    /// The original design showed a stop loss at $157.45 as minus 48 percent. It is minus 79.0.
    func testStopLossFromTheOriginalDesign() {
        let result = TradingMath.returnOnMargin(
            atPrice: .exact("157.45"), direction: .long, entryPrice: price, leverage: 5
        )
        XCTAssertEqual((result * 100).rounded(scale: 1), .exact("-79.0"))
    }

    func testLargestLossShare() {
        let rate = rules.maintenanceMarginRate
        XCTAssertEqual(TradingMath.largestLossShare(leverage: 5, maintenanceMarginRate: rate), .exact("0.975"))
        XCTAssertEqual(TradingMath.largestLossShare(leverage: 25, maintenanceMarginRate: rate), .exact("0.875"))
        XCTAssertEqual(TradingMath.largestLossShare(leverage: 80, maintenanceMarginRate: rate), .exact("0.6"))
    }

    func testBufferLeft() {
        let rate = rules.maintenanceMarginRate
        XCTAssertEqual(TradingMath.bufferLeft(pnl: 10, margin: 70, leverage: 5, maintenanceMarginRate: rate), 1)
        XCTAssertEqual(TradingMath.bufferLeft(pnl: 0, margin: 70, leverage: 5, maintenanceMarginRate: rate), 1)
        XCTAssertEqual(TradingMath.bufferLeft(pnl: -500, margin: 70, leverage: 5, maintenanceMarginRate: rate), 0)

        let doge = TradingMath.bufferLeft(
            pnl: .exact("-107.69"), margin: 200, leverage: 10, maintenanceMarginRate: rate
        )
        XCTAssertEqual((doge * 100).rounded(scale: 1), .exact("43.3"))
    }

    func testFee() {
        let fee = TradingMath.fee(size: 350, rate: rules.takerFeeRate)
        XCTAssertEqual(fee, .exact("0.175"))
        XCTAssertEqual(fee.cents, .exact("0.18"))
    }

    func testFundingDirection() {
        let rate = Decimal.exact("0.000041")
        let long = TradingMath.fundingPerHour(direction: .long, size: 350, ratePerHour: rate)
        let short = TradingMath.fundingPerHour(direction: .short, size: 350, ratePerHour: rate)
        XCTAssertEqual(long.cents, .exact("-0.01"))
        XCTAssertEqual(short, -long)
    }

    func testRealisedPnLChargesTheTakerFeeOnSizeTwice() {
        let trade = ClosedTrade(direction: .long, margin: 70, leverage: 5, entryPrice: price, exitPrice: price)
        let flat = TradingMath.realisedPnL(trade, feeRate: rules.takerFeeRate)
        XCTAssertEqual(flat, .exact("-0.35"))
    }

    func testRoundingHalvesAwayFromZero() {
        XCTAssertEqual(Decimal.exact("0.175").cents, .exact("0.18"))
        XCTAssertEqual(Decimal.exact("0.165").cents, .exact("0.17"))
        XCTAssertEqual(Decimal.exact("-0.175").cents, .exact("-0.18"))
        XCTAssertEqual(Decimal.exact("4207.5375").cents, .exact("4207.54"))
    }
}
