import XCTest

@testable import TradingCore

final class AddMarginAndConfirmationCopyTests: XCTestCase {
    private func position(_ id: String) throws -> Position {
        try XCTUnwrap(DemoData.positions.first { $0.id == id })
    }

    func testCautionLabelCarriesItsThreshold() {
        let rows = DemoData.snapshots.sortedByRisk().map { PositionRow(snapshot: $0, baseAsset: "") }
        XCTAssertEqual(rows.first?.stateWord, "Caution \u{00B7} under 5% to liquidation")
        XCTAssertNil(rows.last?.stateWord)
    }

    func testHomeShowsTheCautionLineInGrey() throws {
        let line = try XCTUnwrap(HomeOverview.demo(.standard).safetyLine)
        XCTAssertEqual(line.ticker, "DOGE")
        XCTAssertEqual(line.distanceText, "4.3% to liquidation")
        XCTAssertEqual(line.state, .caution)
        XCTAssertEqual(line.actionTitle, "View")
        XCTAssertEqual(HomeOverview.demo(.standard).availableText, "$1,950.14 available")
        XCTAssertNil(HomeOverview.demo(.zeroBalance).availableText)
    }

    func testAddMarginChips() throws {
        let doge = try position("demo-doge-long")
        let caution = AddMarginChips.chips(doge, markPrice: .exact("0.2214"), rules: DemoData.rules)
        XCTAssertEqual(caution.map(\.title), ["Reach Safe"])
        XCTAssertEqual(caution.map(\.amount), [50])
        let sol = try position("demo-sol-long")
        let danger = AddMarginChips.chips(sol, markPrice: .exact("150.80"), rules: DemoData.rules)
        XCTAssertEqual(danger.map(\.title), ["Reach Safe", "Leave Danger"])
        XCTAssertEqual(danger.map(\.amount), [67, 13])
        let dogeDanger = AddMarginChips.chips(doge, markPrice: .exact("0.2150"), rules: DemoData.rules)
        XCTAssertEqual(dogeDanger.map(\.amount), [171, 27])
        XCTAssertTrue(AddMarginChips.chips(sol, markPrice: .exact("187.01"), rules: DemoData.rules).isEmpty)
    }

    func testEffectiveLeverageAndReturnAfterAddMargin() throws {
        var account = DemoAccount()
        account.addMargin(positionID: "demo-doge-long", amount: 50)
        let doge = try XCTUnwrap(account.positions.first { $0.id == "demo-doge-long" })
        let snapshot = doge.snapshot(markPrice: .exact("0.2214"), rules: DemoData.rules)
        let row = PositionRow(snapshot: snapshot, baseAsset: "DOGE")
        XCTAssertEqual(row.sideText, "Long 8X")
        XCTAssertEqual(row.returnText, "\u{2212}43.08%")
        XCTAssertEqual(
            TicketCopy.marginAdded(
                amount: 50, liquidation: snapshot.liquidationPrice, direction: .long, margin: doge.margin),
            "$50.00 added. Liquidation now $0.2060. PnL in dollars stays the same. Return % now uses $250.00 of margin."
        )
    }

    func testReserveKeepsEquity() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        var account = DemoAccount()
        account.place(
            OrderPreview(
                ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5),
                amount: 70, rules: DemoData.rules
            )
        )
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,880.14")
        XCTAssertEqual(account.reserved, 70)
        XCTAssertEqual(NumberFormat.dollars(account.equity(DemoData.snapshots)), "$2,291.75")
        let home = HomeOverview(
            account: account.account, positions: account.positions, markets: HomeOverview.demoMarkets(.standard),
            rules: DemoData.rules, reserved: account.reserved
        )
        XCTAssertEqual(home.equityText, "$2,291.75")
        XCTAssertEqual(account.history.first?.note, "Reserved")
        account.cancel(orderID: try XCTUnwrap(account.orders.first).id)
        XCTAssertEqual(account.history.first?.note, "To available")
    }

    func testNoticesSayLiquidates() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let preview = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, leverage: 25), amount: 70, rules: DemoData.rules)
        XCTAssertEqual(TicketCopy.riskNotice(preview), "At 25X, a 3.5% drop liquidates this position.")
        XCTAssertEqual(
            TicketCopy.secondPosition(base: "SOL", direction: .long),
            "You already have a SOL long. This opens a second position."
        )
    }
}
