import Foundation
import XCTest

@testable import TradingCore

/// Every row of the demo dataset must agree with the formulas.
final class DemoDataTests: XCTestCase {
    private let rules = DemoData.rules

    private func snapshot(_ id: String) throws -> PositionSnapshot {
        try XCTUnwrap(DemoData.snapshots.first { $0.position.id == id })
    }

    private func percent(_ fraction: Decimal, scale: Int) -> Decimal {
        (fraction * 100).rounded(scale: scale)
    }

    func testMarkets() throws {
        XCTAssertEqual(DemoData.markets.count, 10)
        XCTAssertEqual(Set(DemoData.markets.map(\.symbol)).count, 10)
        XCTAssertEqual(try XCTUnwrap(DemoData.market("SOL-USD")).price, .exact("187.01"))
        XCTAssertEqual(try XCTUnwrap(DemoData.market("BTC-USD")).maxLeverage, 80)
        XCTAssertEqual(try XCTUnwrap(DemoData.market("PENGU-USD")).maxLeverage, 5)
        for position in DemoData.positions {
            let market = try XCTUnwrap(DemoData.market(position.marketSymbol))
            XCTAssertLessThanOrEqual(position.leverage, market.maxLeverage)
        }
    }

    func testSolLong() throws {
        let sol = try snapshot("demo-sol-long")
        XCTAssertEqual(sol.position.size, 350)
        XCTAssertEqual(sol.markPrice, .exact("187.01"))
        XCTAssertEqual(sol.unrealisedPnL.cents, .exact("8.85"))
        XCTAssertEqual(percent(sol.returnOnMargin, scale: 2), .exact("12.64"))
        XCTAssertEqual(sol.liquidationPrice.cents, .exact("146.83"))
        XCTAssertEqual(percent(sol.risk.distanceToLiquidation, scale: 1), .exact("21.5"))
        XCTAssertEqual(sol.risk.bufferLeft, 1)
        XCTAssertFalse(sol.isLiquidated)
    }

    func testSolAutoClose() throws {
        let position = try snapshot("demo-sol-long").position
        let takeProfit = TradingMath.price(
            forReturnOnMargin: .exact("0.5"), direction: .long, entryPrice: position.entryPrice, leverage: 5
        )
        let stopLoss = TradingMath.price(
            forReturnOnMargin: .exact("-0.25"), direction: .long, entryPrice: position.entryPrice, leverage: 5
        )
        XCTAssertEqual(takeProfit.cents, .exact("200.64"))
        XCTAssertEqual(stopLoss.cents, .exact("173.28"))
        XCTAssertEqual(position.autoClose.takeProfit, takeProfit.cents)
        XCTAssertEqual(position.autoClose.stopLoss, stopLoss.cents)
    }

    func testEthShort() throws {
        let eth = try snapshot("demo-eth-short")
        XCTAssertEqual(eth.position.size, 1500)
        XCTAssertEqual(eth.unrealisedPnL.cents, .exact("20.45"))
        XCTAssertEqual(percent(eth.returnOnMargin, scale: 2), .exact("13.63"))
        XCTAssertEqual(eth.liquidationPrice.cents, .exact("4207.54"))
        XCTAssertGreaterThan(eth.liquidationPrice, eth.markPrice)
        XCTAssertEqual(percent(eth.risk.distanceToLiquidation, scale: 1), .exact("11.0"))
        XCTAssertEqual(eth.risk.bufferLeft, 1)
    }

    func testDogeLong() throws {
        let doge = try snapshot("demo-doge-long")
        XCTAssertEqual(doge.position.size, 2000)
        XCTAssertEqual(doge.unrealisedPnL.cents, .exact("-107.69"))
        XCTAssertEqual(percent(doge.returnOnMargin, scale: 2), .exact("-53.85"))
        XCTAssertEqual(doge.liquidationPrice.rounded(scale: 4), .exact("0.2118"))
        XCTAssertEqual(percent(doge.risk.distanceToLiquidation, scale: 1), .exact("4.3"))
        XCTAssertEqual(percent(doge.risk.bufferLeft, scale: 1), .exact("43.3"))
    }

    func testRiskLevelsUnderBothPolicies() throws {
        let sol = try snapshot("demo-sol-long")
        let eth = try snapshot("demo-eth-short")
        let doge = try snapshot("demo-doge-long")

        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: sol.risk), .safe)
        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: eth.risk), .safe)
        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: doge.risk), .caution)

        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: sol.risk), .safe)
        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: eth.risk), .safe)
        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: doge.risk), .caution)

        let first = DemoData.snapshots.sortedByRisk(using: .bufferLeft).first
        XCTAssertEqual(first?.position.id, "demo-doge-long")
        let firstByDistance = DemoData.snapshots.sortedByRisk(using: .distanceToLiquidation).first
        XCTAssertEqual(firstByDistance?.position.id, "demo-doge-long")
    }

    /// The same SOL position with the mark at $150.80.
    func testDangerScenario() throws {
        let position = try snapshot("demo-sol-long").position
        let danger = position.snapshot(markPrice: .exact("150.80"), rules: rules)
        XCTAssertEqual(danger.unrealisedPnL.cents, .exact("-60.64"))
        XCTAssertEqual(percent(danger.returnOnMargin, scale: 2), .exact("-86.62"))
        XCTAssertEqual(percent(danger.risk.distanceToLiquidation, scale: 1), .exact("2.6"))
        XCTAssertEqual(percent(danger.risk.bufferLeft, scale: 0), 11)
        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: danger.risk), .danger)
        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: danger.risk), .danger)
        XCTAssertFalse(danger.isLiquidated)

        let liquidated = position.snapshot(markPrice: .exact("146.83"), rules: rules)
        XCTAssertTrue(liquidated.isLiquidated)
        XCTAssertEqual(liquidated.risk.bufferLeft.rounded(scale: 2), 0)
    }

    func testAccountSummary() {
        let summary = DemoData.accountSummary
        XCTAssertEqual(summary.available, .exact("1950.14"))
        XCTAssertEqual(summary.marginInPositions, 420)
        XCTAssertEqual(summary.unrealisedPnL, .exact("-78.39"))
        XCTAssertEqual(summary.equity, .exact("2291.75"))
    }

    /// The total is the sum of the rows as displayed. Summing exact values first gives −78.40.
    func testAccountTotalEqualsTheSumOfDisplayedRows() {
        let exact = DemoData.snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL }
        XCTAssertEqual(exact.cents, .exact("-78.40"))
        XCTAssertEqual(DemoData.accountSummary.unrealisedPnL, .exact("-78.39"))
    }

    func testHistoryOpenedRowsMatchThePositions() {
        let history = DemoData.history
        XCTAssertEqual(history.count, 6)
        XCTAssertEqual(history[0].amount, DemoData.positions[0].margin)
        XCTAssertEqual(history[0].kind, .opened(direction: .long, leverage: 5, size: 350, entryPrice: .exact("182.40")))
        XCTAssertEqual(history[1].amount, DemoData.positions[1].margin)
        XCTAssertEqual(
            history[1].kind, .opened(direction: .short, leverage: 10, size: 1500, entryPrice: .exact("3842.50"))
        )
        XCTAssertEqual(history[5].kind, .deposit)
        XCTAssertEqual(NumberFormat.signedDollars(history[5].amount), "+$500.00")
    }

    /// Specification: "Closed long · XRP-USD 10X · $3.40 → $3.52 · +$34.28 after fees".
    ///
    /// Discrepancy, recorded and not bent: with the stated fee rule (0.05 percent of size on
    /// open and on close) and the $100 margin that the result implies, the formulas give
    /// +$34.29. The specification's +$34.28 only reproduces when the closing fee is charged
    /// on the exit value (quantity times exit price) instead of the position size.
    func testXrpClosedResultDiffersFromTheSpecificationByOneCent() {
        let specification = Decimal.exact("34.28")
        let xrp = DemoData.history[2].amount
        XCTAssertEqual(xrp, .exact("34.29"))
        XCTAssertNotEqual(xrp, specification)
        XCTAssertEqual(NumberFormat.signedDollars(xrp), "+$34.29")

        let units = TradingMath.quantity(size: 1000, price: .exact("3.40"))
        let gross = TradingMath.unrealisedPnL(
            direction: .long, quantity: units, entryPrice: .exact("3.40"), markPrice: .exact("3.52")
        )
        let feeOnExitValue =
            TradingMath.fee(size: 1000, rate: rules.takerFeeRate)
            + TradingMath.fee(size: units * .exact("3.52"), rate: rules.takerFeeRate)
        XCTAssertEqual((gross - feeOnExitValue).cents, specification)
    }

    /// Specification: "Stop loss · TRX-USD Short 5X · $0.3340 → $0.3412 · −$5.64 after fees".
    func testTrxStopLossResult() {
        XCTAssertEqual(DemoData.history[3].amount, .exact("-5.64"))
        XCTAssertEqual(NumberFormat.signedDollars(DemoData.history[3].amount), "\u{2212}$5.64")
    }

    /// Specification: "Funding · ETH-USD · Hourly · −$0.06". The ETH rate is an assumption.
    func testEthFundingPayment() {
        XCTAssertEqual(DemoData.history[4].amount, .exact("-0.06"))
        let atTheSolRate = TradingMath.fundingPerHour(
            direction: .short, size: 1500, ratePerHour: DemoData.solStats.fundingRatePerHour
        )
        XCTAssertEqual(atTheSolRate.cents, .exact("0.06"), "At the SOL rate the short would receive funding")
    }

    func testBufferDisplayUsesOneDecimal() throws {
        let doge = try snapshot("demo-doge-long")
        let danger = try snapshot("demo-sol-long").position.snapshot(markPrice: .exact("150.80"), rules: rules)
        // The specification's position table shows 43% and its danger scenario 11%;
        // its formatting rule (one decimal for buffer) gives these.
        XCTAssertEqual(NumberFormat.distancePercent(doge.risk.bufferLeft), "43.3%")
        XCTAssertEqual(NumberFormat.distancePercent(danger.risk.bufferLeft), "11.2%")
        XCTAssertEqual(NumberFormat.distancePercent(danger.risk.distanceToLiquidation), "2.6%")
    }

    func testRiskOrderIsStableWhenPositionsTie() {
        let byBuffer = DemoData.snapshots.sortedByRisk(using: .bufferLeft).map(\.position.id)
        XCTAssertEqual(byBuffer, ["demo-doge-long", "demo-eth-short", "demo-sol-long"])
        let byDistance = DemoData.snapshots.sortedByRisk(using: .distanceToLiquidation).map(\.position.id)
        XCTAssertEqual(byDistance, ["demo-doge-long", "demo-eth-short", "demo-sol-long"])
    }

    func testLiquidatedPositionReadsAsDangerUnderBothPolicies() throws {
        let position = try snapshot("demo-sol-long").position
        let crossed = position.snapshot(markPrice: 120, rules: rules)
        XCTAssertTrue(crossed.isLiquidated)
        XCTAssertEqual(crossed.risk.distanceToLiquidation, 0)
        XCTAssertEqual(crossed.risk.bufferLeft, 0)
        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: crossed.risk), .danger)
        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: crossed.risk), .danger)
    }

    /// Specification copy: "Close 50% · about +$4.42".
    func testCloseHalfOfTheSolPosition() throws {
        let sol = try snapshot("demo-sol-long")
        let half = sol.closeEstimate(share: .exact("0.5"), rules: rules)
        XCTAssertEqual(NumberFormat.signedDollars(half.pnl), "+$4.42")
        XCTAssertEqual(half.fee, .exact("0.0875"))
        XCTAssertEqual(NumberFormat.dollars(half.fee), "$0.09")
        XCTAssertEqual(sol.closeEstimate(share: 2, rules: rules).share, 1)
        XCTAssertEqual(sol.closeEstimate(share: 1, rules: rules).pnl, sol.unrealisedPnL)
    }

    func testDemoDataIsLabelled() {
        XCTAssertEqual(DemoData.label, "Demo data")
    }
}
