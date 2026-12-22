import XCTest

@testable import TradingCore

/// A write with no answer, from held to resolved or still checking, on the seeded demo account.
final class PendingWritesTests: XCTestCase {
    private let sol = DemoData.markets.first { $0.symbol == "SOL-USD" }!

    private func preview(
        _ direction: Direction = .long, amount: Decimal = 70, kind: OrderKind = .market
    )
        -> OrderPreview
    {
        OrderPreview(
            ticket: OrderTicket(market: sol, direction: direction, kind: kind, leverage: 5), amount: amount,
            rules: DemoData.rules)
    }

    private func equity(_ account: DemoAccount) -> String {
        let snapshots = account.positions.compactMap { position in
            DemoData.markets.first { $0.symbol == position.marketSymbol }.map {
                position.snapshot(markPrice: $0.price, rules: DemoData.rules)
            }
        }
        return NumberFormat.dollars(account.equity(snapshots))
    }

    func testOpenHoldsMarginAndFeeAndKeepsEquity() {
        var account = DemoAccount()
        let before = equity(account)
        let write = account.beginPending(.open(preview()))
        XCTAssertEqual(NumberFormat.dollars(write.held), "$70.18")
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,879.96")
        XCTAssertEqual(equity(account), before)
        XCTAssertEqual(PendingCopy.itemTitle(preview()), "SOL-USD Long 5X")
        XCTAssertEqual(PendingCopy.itemDetail(write), "Checking this order \u{00B7} $70.18 held")
        let resolution = account.resolvePending(write.id, outcome: .filled)
        XCTAssertEqual(resolution?.bannerText, "SOL long opened after a delay.")
        XCTAssertEqual(account.positions.count, 4)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,879.96")
        XCTAssertTrue(account.pending.isEmpty)
    }

    func testRejectedAndNotSentReleaseTheHold() {
        for (outcome, text) in [
            (PendingOutcome.rejected, "SOL long not placed. Nothing was charged. $70.18 back to available."),
            (.notSent, "SOL long not sent. Nothing was charged. $70.18 back to available."),
        ] {
            var account = DemoAccount()
            let write = account.beginPending(.open(preview()))
            let resolution = account.resolvePending(write.id, outcome: outcome)
            XCTAssertEqual(resolution?.bannerText, text)
            XCTAssertEqual(NumberFormat.dollars(account.available), "$1,950.14")
            XCTAssertEqual(account.positions.count, 3)
            if case .notCompleted = account.history.first?.kind {} else { XCTFail("Expected a history row") }
        }
    }

    func testSendAndMarginHolds() throws {
        var account = DemoAccount()
        let address = try XCTUnwrap(ArbitrumAddress("0x8f3C5a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5dA91e"))
        let quote = SendQuote(amount: 250, available: account.available, address: address)
        let send = account.beginPending(.send(quote))
        XCTAssertEqual(NumberFormat.dollars(send.held), "$251.00")
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,699.14")
        XCTAssertNotNil(account.pendingSendDuplicate(amount: 250, address: address))
        XCTAssertEqual(account.resolvePending(send.id, outcome: .filled)?.bannerText, "$250.00 sent after a delay.")
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,699.14")

        var margin = DemoAccount()
        let write = margin.beginPending(.addMargin(positionID: "demo-doge-long", amount: 27))
        XCTAssertEqual(NumberFormat.dollars(margin.available), "$1,923.14")
        XCTAssertTrue(margin.isPaused(positionID: "demo-doge-long"))
        XCTAssertEqual(PendingCopy.rowLine(write), "Checking $27.00 of margin")
    }

    func testCloseAndCancelHoldNothing() {
        var account = DemoAccount()
        let close = account.beginPending(
            .close(positionID: "demo-sol-long", share: .exact("0.5"), markPrice: .exact("187.01")))
        XCTAssertEqual(close.held, 0)
        XCTAssertEqual(PendingCopy.rowLine(close), "Checking your 50% close")
        XCTAssertEqual(
            PendingCopy.positionBanner(close),
            "Checking your close. Changes to this position are paused until it clears.")
        XCTAssertEqual(
            account.resolvePending(close.id, outcome: .rejected)?.bannerText, "Not closed. Your position is unchanged.")
    }

    func testDuplicates() {
        var account = DemoAccount()
        account.beginPending(.open(preview()))
        XCTAssertEqual(
            account.pendingDuplicate(of: preview()),
            .blocked("A SOL long like this one is still being checked. Wait until it clears."))
        XCTAssertEqual(
            account.pendingDuplicate(of: preview(amount: 80)),
            .warned("A SOL long is still being checked. If it opened, this opens another position."))
        XCTAssertNil(account.pendingDuplicate(of: preview(.short)))
    }

    func testAwayEventCopy() throws {
        let tp = ClosedSummary(
            kind: .takeProfit, marketSymbol: "SOL-USD", direction: .long, result: .exact("34.81"),
            returned: .exact("104.81"), price: .exact("200.64"), margin: 70)
        let event = try XCTUnwrap(AwayEvent(positionID: "demo-sol-long", summary: tp, at: Date()))
        XCTAssertEqual(event.bannerText, "SOL take profit filled at $200.64. $104.81 back to available.")
        XCTAssertEqual(event.homeLineText, "SOL take profit filled \u{00B7} $104.81 back")
        let liq = ClosedSummary(
            kind: .liquidated, marketSymbol: "DOGE-USD", direction: .long, result: -200, returned: 0,
            price: .exact("0.2118"), margin: 200)
        let liquidated = try XCTUnwrap(AwayEvent(positionID: "demo-doge-long", summary: liq, at: Date()))
        XCTAssertEqual(liquidated.bannerText, "DOGE long was liquidated at $0.2118. $0.00 back to available.")
        XCTAssertEqual(
            liquidated.whileAwayText,
            "While the app was closed, DOGE long was liquidated at $0.2118. $0.00 back to available.")
        let caution = try XCTUnwrap(HomeOverview.demo(.standard).safetyLine)
        XCTAssertEqual(HomeSlot.choose(line: caution, unseen: [event]), .away(event))
        XCTAssertEqual(HomeSlot.choose(line: caution, unseen: [event, liquidated]), .awayCount(2))
        let danger = try XCTUnwrap(HomeOverview.demo(.danger).safetyLine)
        XCTAssertEqual(HomeSlot.choose(line: danger, unseen: [event]), .risk(danger))
        XCTAssertEqual(HomeDelayed.lineText(caution, delayed: true), "DOGE 4.3% to liquidation, delayed")
    }
}
