import XCTest

@testable import TradingCore

final class DemoAccountTests: XCTestCase {
    private func price(_ symbol: String) throws -> Decimal {
        try XCTUnwrap(DemoData.market(symbol)).price
    }

    func testPositionsListRiskiestFirst() throws {
        let snapshots = DemoData.snapshots.sortedByRisk()
        let rows = snapshots.map {
            PositionRow(snapshot: $0, baseAsset: String($0.position.marketSymbol.prefix { $0 != "-" }))
        }
        XCTAssertEqual(rows.map(\.symbol), ["DOGE-USD", "ETH-USD", "SOL-USD"])
        XCTAssertEqual(rows[0].pnlText, "\u{2212}$107.69")
        XCTAssertEqual(rows[0].distanceText, "4.3%")
        XCTAssertEqual(rows[0].liquidationText, "Liquidation at $0.2118")
        XCTAssertEqual(rows[0].stateWord, "Caution \u{00B7} under 5% to liquidation")
        XCTAssertEqual(rows[0].rowLabel, "Caution \u{00B7} under 5%")
        XCTAssertEqual(rows[0].priceText, "at $0.2118")
        XCTAssertEqual(rows[0].rowLine, "4.3% to liquidation at $0.2118 \u{00B7} Caution \u{00B7} under 5%")
        XCTAssertEqual(rows[2].pnlText, "+$8.85")
        XCTAssertEqual(rows[2].returnText, "+12.64%")
        XCTAssertEqual(rows[2].distanceText, "21.4%")
        XCTAssertNil(rows[2].stateWord)
        XCTAssertEqual(PositionRow.summary(snapshots), "3 open \u{00B7} Unrealised \u{2212}$78.39, before fees")
        XCTAssertEqual(
            PositionRow.summaryLines(snapshots),
            ["3 open \u{00B7} Unrealised", "\u{2212}$78.39, before fees"])
    }

    func testCloseHalfOfSOL() throws {
        var account = DemoAccount()
        let estimate = try XCTUnwrap(
            account.close(positionID: "demo-sol-long", share: .exact("0.5"), markPrice: try price("SOL-USD")))
        // The sheet, the history row and the summary read one result after fees.
        XCTAssertEqual(NumberFormat.signedDollars(estimate.resultAfterFees), "+$4.24")
        XCTAssertEqual(account.history.first?.amount, estimate.resultAfterFees)
        XCTAssertEqual(NumberFormat.dollars(estimate.fee), "$0.09")
        XCTAssertEqual(NumberFormat.dollars((70 * estimate.share + estimate.netPnL).cents), "$39.33")
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,989.47")
        let sol = try XCTUnwrap(account.positions.first { $0.id == "demo-sol-long" })
        XCTAssertEqual(sol.margin, 35)
        XCTAssertEqual(sol.size, 175)
    }

    func testCloseUnderTheMinimumIsRefused() throws {
        var account = DemoAccount()
        XCTAssertNil(account.close(positionID: "demo-sol-long", share: .exact("0.9"), markPrice: try price("SOL-USD")))
        XCTAssertNotNil(account.close(positionID: "demo-sol-long", share: 1, markPrice: try price("SOL-USD")))
        XCTAssertFalse(account.positions.contains { $0.id == "demo-sol-long" })
    }

    func testAddMarginToDOGE() throws {
        var account = DemoAccount()
        account.addMargin(positionID: "demo-doge-long", amount: 50)
        let doge = try XCTUnwrap(account.positions.first { $0.id == "demo-doge-long" })
        let snapshot = doge.snapshot(markPrice: try price("DOGE-USD"), rules: DemoData.rules)
        XCTAssertEqual(NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: .long), "$0.2060")
        XCTAssertEqual(NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), "6.9%")
        XCTAssertEqual(snapshot.assessment.state, .safe)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,900.14")
        account.addMargin(positionID: "demo-doge-long", amount: 5000)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,900.14")
    }

    func testLimitReservesItsMargin() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let preview = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5),
            amount: 70, rules: DemoData.rules
        )
        var account = DemoAccount()
        let order = account.place(preview)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,880.14")
        XCTAssertEqual(order.title, "Limit long \u{00B7} SOL-USD 5X")
        XCTAssertEqual(order.detail, "At $180.00 \u{00B7} Margin $70.00")
        account.cancel(orderID: order.id)
        XCTAssertEqual(account.available, DemoData.account.available)
        XCTAssertTrue(account.orders.isEmpty)
    }

    func testOpenChargesMarginAndFeeInCents() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let preview = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, leverage: 5), amount: 70, rules: DemoData.rules)
        var account = DemoAccount()
        account.open(preview)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,879.96")
        XCTAssertEqual(account.positions.count, 4)
    }

    /// The worked example: $1,950.14 less $70.18, plus $5.00. The reward sits above the open, belongs to no position
    /// and leaves the open row as it was.
    func testOpeningXRPPaysItsReward() throws {
        let xrp = try XCTUnwrap(DemoData.market("XRP-USD"))
        let preview = OrderPreview(
            ticket: OrderTicket(market: xrp, direction: .long, leverage: 5), amount: 70, rules: DemoData.rules)
        var account = DemoAccount()
        let position = account.open(preview)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,884.96")
        let reward = account.history[0]
        XCTAssertEqual(reward.kind, .reward)
        XCTAssertEqual(reward.note, "To available")
        XCTAssertEqual(
            reward.cash, LedgerRow(title: "Reward", detail: "XRP-USD", value: "+$5.00", note: "To available"))
        XCTAssertEqual(account.history[1].cash?.value, "\u{2212}$70.18")
        XCTAssertEqual(account.activity(positionID: position.id).count, 1)
        XCTAssertEqual(account.paidRewards, ["XRP-USD"])
    }
}
