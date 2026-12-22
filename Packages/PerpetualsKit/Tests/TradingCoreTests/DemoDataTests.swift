import Foundation
import XCTest

@testable import TradingCore

/// Every row of the demo dataset must agree with the formulas.
final class DemoDataTests: XCTestCase {
    private let rules = DemoData.rules
    private let minus = "\u{2212}"

    private func snapshot(_ id: String) throws -> PositionSnapshot {
        try XCTUnwrap(DemoData.snapshots.first { $0.position.id == id })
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
            XCTAssertEqual(position.size, TradingMath.size(margin: position.margin, leverage: position.leverage))
        }
    }

    func testSolLong() throws {
        let sol = try snapshot("demo-sol-long")
        XCTAssertEqual(NumberFormat.signedDollars(sol.unrealisedPnL), "+$8.85")
        XCTAssertEqual(NumberFormat.signedPercent(sol.returnOnMargin), "+12.64%")
        XCTAssertEqual(NumberFormat.liquidationPrice(sol.liquidationPrice, direction: .long), "$146.84")
        XCTAssertEqual(NumberFormat.riskPercent(sol.risk.distanceToLiquidation), "21.4%")
        XCTAssertEqual(NumberFormat.bufferPercent(sol.risk.bufferLeft), "100%")
        XCTAssertEqual(sol.assessment.state, .safe)
        XCTAssertTrue(MeterPosition(gap: sol.risk.distanceToLiquidation).isPinned)
    }

    func testSolAutoClose() throws {
        let position = try snapshot("demo-sol-long").position
        let takeProfit = TradingMath.price(
            forReturnOnMargin: .exact("0.5"), direction: .long, entryPrice: position.entryPrice, leverage: 5
        )
        let stopLoss = TradingMath.price(
            forReturnOnMargin: .exact("-0.25"), direction: .long, entryPrice: position.entryPrice, leverage: 5
        )
        XCTAssertEqual(position.autoClose.takeProfit, takeProfit.cents)
        XCTAssertEqual(position.autoClose.stopLoss, stopLoss.cents)
    }

    func testEthShort() throws {
        let eth = try snapshot("demo-eth-short")
        XCTAssertEqual(NumberFormat.signedDollars(eth.unrealisedPnL), "+$20.45")
        XCTAssertEqual(NumberFormat.signedPercent(eth.returnOnMargin), "+13.63%")
        XCTAssertEqual(NumberFormat.liquidationPrice(eth.liquidationPrice, direction: .short), "$4,207.53")
        XCTAssertEqual(NumberFormat.riskPercent(eth.risk.distanceToLiquidation), "11.0%")
        XCTAssertEqual(eth.assessment.state, .safe)
    }

    func testDogeLong() throws {
        let doge = try snapshot("demo-doge-long")
        XCTAssertEqual(NumberFormat.signedDollars(doge.unrealisedPnL), "\(minus)$107.69")
        XCTAssertEqual(NumberFormat.signedPercent(doge.returnOnMargin), "\(minus)53.85%")
        XCTAssertEqual(NumberFormat.liquidationPrice(doge.liquidationPrice, direction: .long), "$0.2118")
        XCTAssertEqual(NumberFormat.riskPercent(doge.risk.distanceToLiquidation), "4.3%")
        XCTAssertEqual(NumberFormat.bufferPercent(doge.risk.bufferLeft), "43.3%")
        XCTAssertEqual(doge.assessment.state, .caution)
        XCTAssertEqual(doge.assessment.reason, .distanceUnder5)
        XCTAssertEqual(NumberFormat.dollars(doge.largestLoss), "$190.00")
    }

    func testRiskiestFirst() {
        let order = DemoData.snapshots.sortedByRisk().map(\.position.id)
        XCTAssertEqual(order, ["demo-doge-long", "demo-eth-short", "demo-sol-long"])
    }

    /// The same SOL position with the mark at $150.80.
    func testDangerScenario() throws {
        let position = try snapshot("demo-sol-long").position
        let danger = position.snapshot(markPrice: .exact("150.80"), rules: rules)
        XCTAssertEqual(NumberFormat.signedDollars(danger.unrealisedPnL), "\(minus)$60.64")
        XCTAssertEqual(NumberFormat.signedPercent(danger.returnOnMargin), "\(minus)86.62%")
        XCTAssertEqual(NumberFormat.riskPercent(danger.risk.distanceToLiquidation), "2.6%")
        XCTAssertEqual(NumberFormat.bufferPercent(danger.risk.bufferLeft), "11.1%")
        XCTAssertEqual(danger.assessment.state, .danger)
        XCTAssertEqual(danger.assessment.reason, .bufferUnder20)
        XCTAssertFalse(danger.isLiquidated)

        let crossed = position.snapshot(markPrice: 120, rules: rules)
        XCTAssertTrue(crossed.isLiquidated)
        XCTAssertEqual(crossed.risk.distanceToLiquidation, 0)
        XCTAssertEqual(crossed.assessment.state, .danger)
    }

    func testAccountSummary() {
        let summary = DemoData.accountSummary
        XCTAssertEqual(summary.available, .exact("1950.14"))
        XCTAssertEqual(summary.marginInPositions, 420)
        XCTAssertEqual(summary.unrealisedPnL, .exact("-78.39"))
        XCTAssertEqual(summary.equity, .exact("2291.75"))
    }

    /// Totals add the displayed rows. Summing exact values first would give −$78.40.
    func testAccountTotalEqualsTheSumOfDisplayedRows() {
        let exact = DemoData.snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL }
        XCTAssertEqual(exact.cents, .exact("-78.40"))
        XCTAssertEqual(DemoData.accountSummary.unrealisedPnL, .exact("-78.39"))
    }

    func testHistory() {
        let history = DemoData.history
        XCTAssertEqual(history.count, 6)
        XCTAssertEqual(history[0].amount, DemoData.positions[0].margin)
        XCTAssertEqual(history[1].amount, DemoData.positions[1].margin)
        XCTAssertEqual(NumberFormat.signedDollars(history[2].amount), "+$34.27")
        XCTAssertEqual(NumberFormat.signedDollars(history[3].amount), "\(minus)$5.65")
        XCTAssertEqual(NumberFormat.signedDollars(history[4].amount), "\(minus)$0.06")
        XCTAssertEqual(NumberFormat.signedDollars(history[5].amount), "+$500.00")
    }

    func testCloseHalfOfTheSolPosition() throws {
        let sol = try snapshot("demo-sol-long")
        let half = sol.closeEstimate(share: .exact("0.5"), rules: rules)
        XCTAssertEqual(NumberFormat.signedDollars(half.grossPnL), "+$4.42")
        XCTAssertEqual(NumberFormat.dollars(half.fee), "$0.09")
        XCTAssertEqual(NumberFormat.signedDollars(half.netPnL), "+$4.33")
        XCTAssertEqual(NumberFormat.signedDollars(half.resultAfterFees), "+$4.24")
        XCTAssertEqual(NumberFormat.dollars(half.returnedToAvailable), "$39.33")
        XCTAssertEqual(half.remaining.margin, 35)
        XCTAssertEqual(half.remaining.size, 175)
        XCTAssertEqual(sol.closeEstimate(share: 2, rules: rules).share, 1)
        XCTAssertFalse(CloseEstimate.canClose(margin: 12, share: .exact("0.25"), rules: rules))
        XCTAssertTrue(CloseEstimate.canClose(margin: 12, share: 1, rules: rules))
    }

    /// DOGE plus $50: liquidation $0.2060, 6.9% below, 8X, Caution to Safe.
    func testAddMarginToDoge() throws {
        let doge = try snapshot("demo-doge-long").position
        let mark = Decimal.exact("0.2214")
        let state = AddMarginState.evaluate(
            doge, amount: 50, available: .exact("1950.14"), markPrice: mark, rules: rules
        )
        let result = try XCTUnwrap(state.result)
        XCTAssertTrue(state.issues.isEmpty)
        XCTAssertEqual(result.position.margin, 250)
        XCTAssertEqual(result.position.size, 2000)
        XCTAssertEqual(NumberFormat.liquidationPrice(result.after.liquidationPrice, direction: .long), "$0.2060")
        XCTAssertEqual(NumberFormat.riskPercent(result.after.risk.distanceToLiquidation), "6.9%")
        XCTAssertEqual(NumberFormat.effectiveLeverage(result.after.effectiveLeverage), "8X")
        XCTAssertEqual(result.before.assessment.state, .caution)
        XCTAssertEqual(result.after.assessment.state, .safe)

        let tooMuch = AddMarginState.evaluate(doge, amount: 1900, available: 5000, markPrice: mark, rules: rules)
        XCTAssertEqual(tooMuch.issues, [.aboveSize(maximum: 1800)])
        XCTAssertEqual(AddMarginState.evaluate(doge, amount: 0, available: 1, markPrice: 1, rules: rules), .empty)
    }

    func testDemoDataIsLabelled() {
        XCTAssertEqual(DemoData.label, "Demo data")
    }
}
