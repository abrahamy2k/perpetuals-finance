import Foundation
import XCTest

@testable import TradingCore

/// Every figure quoted in the product copy, produced by the core and its formatters.
final class CopyFiguresTests: XCTestCase {
    private struct MarketRow {
        let symbol: String
        let price: String
        let change: String
        let maxLeverage: String
    }

    private struct PositionRow {
        let pnl: String
        let returnOnMargin: String
        let liquidation: String
        let distance: String
    }

    private let rules = TradingRules.demo

    private func solPreview(
        _ direction: Direction = .long,
        margin: Decimal = 70,
        leverage: Int = 5,
        price: String = "187.01",
        kind: OrderKind = .market
    ) throws -> OrderPreview {
        var sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        sol.price = .exact(price)
        let ticket = OrderTicket(market: sol, direction: direction, kind: kind, amount: margin, leverage: leverage)
        return OrderPreview(ticket: ticket, amount: margin, rules: rules)
    }

    private func liquidation(_ preview: OrderPreview) -> String {
        NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction)
    }

    private func snapshot(_ id: String, mark: String? = nil) throws -> PositionSnapshot {
        let position = try XCTUnwrap(DemoData.positions.first { $0.id == id })
        let market = try XCTUnwrap(DemoData.market(position.marketSymbol))
        return position.snapshot(markPrice: mark.map(Decimal.exact) ?? market.price, rules: rules)
    }

    /// "Liquidation $150.55 · 19.5% below" and "Liquidation $223.47 · 19.5% above".
    func testTicketLiquidationLine() throws {
        let long = try solPreview()
        XCTAssertEqual(liquidation(long), "$150.55")
        XCTAssertEqual(NumberFormat.riskPercent(long.distanceToLiquidation), "19.5%")
        XCTAssertEqual(NumberFormat.dollars(long.margin), "$70.00")
        let short = try solPreview(.short)
        XCTAssertEqual(liquidation(short), "$223.47")
        XCTAssertEqual(NumberFormat.riskPercent(short.distanceToLiquidation), "19.5%")
    }

    /// "At 25X, a 3.5% drop closes this position." and "At 80X, a 0.75% drop ... It opens in Danger."
    func testHighLeverageNotices() throws {
        let caution = try solPreview(leverage: 25)
        XCTAssertEqual(NumberFormat.riskPercent(caution.distanceToLiquidation), "3.5%")
        XCTAssertEqual(liquidation(caution), "$180.47")
        XCTAssertEqual(caution.assessment.state, .caution)
        let danger = try solPreview(leverage: 80)
        XCTAssertEqual(NumberFormat.riskPercent(danger.distanceToLiquidation), "0.75%")
        XCTAssertEqual(danger.assessment.state, .danger)
    }

    /// "You have $1,950.14 available." and "The smallest margin is $10.00."
    func testTicketIssuesCarryTheirFigures() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let above = TicketValidator.evaluate(
            OrderTicket(market: sol, direction: .long, amount: 2000, leverage: 5),
            available: DemoData.account.available,
            rules: rules
        )
        XCTAssertEqual(above.issues, [.aboveAvailable(available: .exact("1950.14"))])
        XCTAssertEqual(NumberFormat.dollars(DemoData.account.available), "$1,950.14")
        let below = TicketValidator.evaluate(
            OrderTicket(market: sol, direction: .long, amount: 5, leverage: 5),
            available: DemoData.account.available,
            rules: rules
        )
        XCTAssertEqual(below.issues, [.belowMinimum(minimumMargin: 10)])
        XCTAssertEqual(NumberFormat.dollars(rules.minimumMargin), "$10.00")
    }

    /// "Set it above $150.55, where it is liquidated."
    func testStopLossTooFar() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let ticket = OrderTicket(
            market: sol, direction: .long, amount: 70, leverage: 5, autoClose: AutoClose(stopLoss: 150)
        )
        let state = TicketValidator.evaluate(ticket, available: DemoData.account.available, rules: rules)
        guard case .stopLossBeyondLiquidation(let line)? = state.issues.first else {
            return XCTFail("Expected the stop loss to be blocked, got \(state.issues)")
        }
        XCTAssertEqual(NumberFormat.liquidationPrice(line, direction: .long), "$150.55")
    }

    /// "Set it below the current price, $0.2214."
    func testStopLossWrongSide() throws {
        let doge = try snapshot("demo-doge-long")
        let result = TicketValidator.checkPositionAutoClose(doge, autoClose: AutoClose(stopLoss: .exact("0.2300")))
        XCTAssertEqual(result.issues, [.stopLossWrongSide(referencePrice: .exact("0.2214"))])
        XCTAssertEqual(NumberFormat.price(.exact("0.2214")), "$0.2214")
    }

    /// "Open long · $70": the button repeats the amount as typed.
    func testReviewButtonShowsTheAmountAsTyped() {
        var input = AmountInput()
        input.press(.digit(7))
        input.press(.digit(0))
        XCTAssertEqual(input.display, "$70")
    }

    /// "SOL moved to $187.34. Liquidation now at $150.81." Short: $223.87.
    func testPriceMovedDuringReview() throws {
        let moved = try solPreview(price: "187.34")
        XCTAssertEqual(NumberFormat.price(moved.entryPrice), "$187.34")
        XCTAssertEqual(
            TicketCopy.priceMoved(moved, ticker: "SOL"), "SOL moved to $187.34. Liquidation now at $150.81.")
        XCTAssertEqual(TicketCopy.riskLine(moved), "You can lose the full $70, quickly.")
        XCTAssertEqual(liquidation(try solPreview(.short, price: "187.34")), "$223.87")
    }

    /// "Long SOL opened. $350.00 at $187.01. Liquidation $150.55, 19.5% below."
    func testPositionOpened() throws {
        let preview = try solPreview()
        XCTAssertEqual(NumberFormat.dollars(preview.size), "$350.00")
        XCTAssertEqual(NumberFormat.price(preview.entryPrice), "$187.01")
        XCTAssertEqual(liquidation(preview), "$150.55")
        XCTAssertEqual(NumberFormat.quantity(preview.quantity, asset: "SOL"), "1.8716 SOL")
        XCTAssertEqual(NumberFormat.dollars(preview.fee), "$0.18")
    }

    /// "Opens if SOL reaches $180.00."
    func testLimitPlaced() throws {
        XCTAssertEqual(NumberFormat.price(try solPreview(kind: .limit(price: 180)).entryPrice), "$180.00")
    }

    /// "DOGE long is 4.3% above its liquidation price, $0.2118." and
    /// "SOL long is 2.6% above its liquidation price, $146.84."
    func testAlerts() throws {
        let doge = try snapshot("demo-doge-long")
        XCTAssertEqual(NumberFormat.riskPercent(doge.risk.distanceToLiquidation), "4.3%")
        XCTAssertEqual(NumberFormat.liquidationPrice(doge.liquidationPrice, direction: .long), "$0.2118")
        let danger = try snapshot("demo-sol-long", mark: "150.80")
        XCTAssertEqual(NumberFormat.riskPercent(danger.risk.distanceToLiquidation), "2.6%")
        XCTAssertEqual(NumberFormat.liquidationPrice(danger.liquidationPrice, direction: .long), "$146.84")
    }

    /// "While the app was closed, DOGE long reached Danger. It is 1.8% above its liquidation price. (Mark $0.2157.)"
    func testWhileYouWereAway() throws {
        let doge = try snapshot("demo-doge-long", mark: "0.2157")
        XCTAssertEqual(NumberFormat.riskPercent(doge.risk.distanceToLiquidation), "1.8%")
        XCTAssertEqual(doge.assessment.state, .danger)
    }

    /// "SOL long was liquidated at $146.84. You lost the $70.00 margin on this position."
    func testLiquidated() throws {
        let liquidated = try snapshot("demo-sol-long", mark: "146.83")
        XCTAssertTrue(liquidated.isLiquidated)
        XCTAssertEqual(NumberFormat.liquidationPrice(liquidated.liquidationPrice, direction: .long), "$146.84")
        XCTAssertEqual(NumberFormat.dollars(liquidated.position.margin), "$70.00")
    }

    /// "Close 50% · about +$4.24 after fees": the one result after fees, open fee of the closed share included.
    func testCloseButton() throws {
        let sol = try snapshot("demo-sol-long")
        XCTAssertEqual(
            NumberFormat.signedDollars(sol.closeEstimate(share: .exact("0.5"), rules: rules).resultAfterFees), "+$4.24")
        XCTAssertEqual(NumberFormat.signedDollars(sol.closeEstimate(share: 1, rules: rules).resultAfterFees), "+$8.49")
        // The sheet adds up: gross +$4.42 − fees, open and close $0.18 = +$4.24.
        let half = sol.closeEstimate(share: .exact("0.5"), rules: rules)
        XCTAssertEqual(NumberFormat.dollars(half.feesOpenAndClose), "$0.18")
        XCTAssertEqual(half.grossPnL.cents - half.feesOpenAndClose, half.resultAfterFees)
    }

    /// Account line: "available $1,950.14 · margin in positions $420.00 · unrealised PnL −$78.39 ·
    /// total equity $2,291.75".
    func testAccountLine() {
        let summary = DemoData.accountSummary
        XCTAssertEqual(NumberFormat.dollars(summary.available), "$1,950.14")
        XCTAssertEqual(NumberFormat.dollars(summary.marginInPositions), "$420.00")
        XCTAssertEqual(NumberFormat.signedDollars(summary.unrealisedPnL), "\u{2212}$78.39")
        XCTAssertEqual(NumberFormat.dollars(summary.equity), "$2,291.75")
    }

    /// Market list and SOL stats as the specification writes them.
    func testMarketRows() throws {
        let expected = [
            MarketRow(symbol: "BTC-USD", price: "$118,142.72", change: "+1.12%", maxLeverage: "80X"),
            MarketRow(symbol: "ETH-USD", price: "$3,790.12", change: "+0.90%", maxLeverage: "45X"),
            MarketRow(symbol: "XRP-USD", price: "$3.52", change: "+0.80%", maxLeverage: "40X"),
            MarketRow(symbol: "SOL-USD", price: "$187.01", change: "\u{2212}0.75%", maxLeverage: "25X"),
            MarketRow(symbol: "LTC-USD", price: "$108.52", change: "+0.80%", maxLeverage: "40X"),
            MarketRow(symbol: "UNI-USD", price: "$10.19", change: "+0.87%", maxLeverage: "40X"),
            MarketRow(symbol: "ADA-USD", price: "$0.8204", change: "+0.30%", maxLeverage: "20X"),
            MarketRow(symbol: "TRX-USD", price: "$0.3412", change: "\u{2212}0.11%", maxLeverage: "20X"),
            MarketRow(symbol: "DOGE-USD", price: "$0.2214", change: "\u{2212}0.31%", maxLeverage: "10X"),
            MarketRow(symbol: "PENGU-USD", price: "$0.036704", change: "+2.18%", maxLeverage: "5X"),
        ]
        XCTAssertEqual(DemoData.markets.map(\.symbol), expected.map(\.symbol))
        for (market, row) in zip(DemoData.markets, expected) {
            XCTAssertEqual(NumberFormat.price(market.price), row.price, market.symbol)
            XCTAssertEqual(NumberFormat.signedPercent(market.change24h), row.change, market.symbol)
            XCTAssertEqual(NumberFormat.leverage(market.maxLeverage), row.maxLeverage, market.symbol)
        }

        let stats = DemoData.solStats
        XCTAssertEqual(NumberFormat.compactDollars(stats.volume24h), "$5.93B")
        XCTAssertEqual(NumberFormat.price(stats.high24h), "$189.98")
        XCTAssertEqual(NumberFormat.compactDollars(stats.openInterest), "$1.07B")
        XCTAssertEqual(NumberFormat.fundingPercent(stats.fundingRatePerHour), "0.0041%")
    }

    /// Position table rows as displayed.
    func testPositionRows() throws {
        let rows: [String: PositionRow] = [
            "demo-sol-long": PositionRow(
                pnl: "+$8.85", returnOnMargin: "+12.64%", liquidation: "$146.84", distance: "21.4%"
            ),
            "demo-eth-short": PositionRow(
                pnl: "+$20.45", returnOnMargin: "+13.63%", liquidation: "$4,207.53", distance: "11.0%"
            ),
            "demo-doge-long": PositionRow(
                pnl: "\u{2212}$107.69", returnOnMargin: "\u{2212}53.85%", liquidation: "$0.2118", distance: "4.3%"
            ),
        ]
        for snapshot in DemoData.snapshots {
            let row = try XCTUnwrap(rows[snapshot.position.id])
            XCTAssertEqual(NumberFormat.signedDollars(snapshot.unrealisedPnL), row.pnl)
            XCTAssertEqual(NumberFormat.signedPercent(snapshot.returnOnMargin), row.returnOnMargin)
            let direction = snapshot.position.direction
            let line = NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: direction)
            XCTAssertEqual(line, row.liquidation)
            XCTAssertEqual(NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), row.distance)
        }
    }
}
