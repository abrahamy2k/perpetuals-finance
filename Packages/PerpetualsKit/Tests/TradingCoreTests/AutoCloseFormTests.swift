import XCTest

@testable import TradingCore

final class AutoCloseFormTests: XCTestCase {
    private func solBasis(size: Decimal? = 350, isLimit: Bool = false) -> AutoCloseBasis {
        AutoCloseBasis(
            direction: .long, referencePrice: .exact("187.01"), leverage: 5, liquidationPrice: .exact("150.55"),
            size: size, isLimit: isLimit
        )
    }

    func testPriceForReturn() {
        XCTAssertEqual(NumberFormat.price(AutoCloseForm.price(forReturn: .exact("0.5"), solBasis())), "$205.71")
        XCTAssertEqual(NumberFormat.price(AutoCloseForm.price(forReturn: .exact("-0.25"), solBasis())), "$177.66")
        XCTAssertEqual(
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: .exact("205.71"), solBasis())), "+50.00%"
        )
    }

    /// DOGE after + $50 (M' $250.00, flows.md §7 v2.4): returns use the margin now, from the entry.
    func testReturnUsesTheMarginNow() {
        let basis = AutoCloseBasis(
            direction: .long, referencePrice: .exact("0.2214"), leverage: 10, liquidationPrice: .exact("0.2060"),
            size: 2000, entryPrice: .exact("0.2340"), margin: 250
        )
        XCTAssertEqual(AutoCloseForm.price(forReturn: .exact("0.5"), basis), .exact("0.2486"))
        XCTAssertEqual(AutoCloseForm.price(forReturn: .exact("-0.5"), basis), .exact("0.2194"))
        XCTAssertEqual(
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: .exact("0.25"), basis)), "+54.70%")
        XCTAssertEqual(AutoCloseForm.result(at: .exact("0.25"), basis), "+$136.75 before fees")
    }

    func testResultWaitsForTheSize() {
        XCTAssertEqual(AutoCloseForm.result(at: .exact("205.71"), solBasis()), "+$35.00 before fees")
        XCTAssertEqual(AutoCloseForm.result(at: .exact("177.66"), solBasis()), "\u{2212}$17.50 before fees")
        XCTAssertNil(AutoCloseForm.result(at: .exact("205.71"), solBasis(size: nil)))
    }

    func testReturnTextDropsEmptyDecimals() {
        XCTAssertEqual(AutoCloseForm.returnText(.exact("0.5")), "+50%")
        XCTAssertEqual(AutoCloseForm.returnText(.exact("-0.0934")), "\u{2212}9.34%")
    }

    func testMessages() {
        let basis = solBasis()
        let below = AutoClose(stopLoss: .exact("140"))
        let issue = AutoCloseForm.issues(below, basis).first
        XCTAssertEqual(
            issue.flatMap { AutoCloseForm.message(for: $0, basis) },
            "Set it above $150.55, where it is liquidated.")
        XCTAssertEqual(
            issue.flatMap { AutoCloseForm.notice(for: $0, basis) },
            "Set the stop loss above $150.55, where the position is liquidated.")
        let wrong = AutoClose(stopLoss: .exact("190"))
        let wrongIssue = AutoCloseForm.issues(wrong, basis).first
        XCTAssertEqual(
            wrongIssue.flatMap { AutoCloseForm.message(for: $0, basis) },
            "Set it below the current price, $187.01.")
        let tp = AutoClose(takeProfit: .exact("180"))
        let tpIssue = AutoCloseForm.issues(tp, solBasis(isLimit: true)).first
        XCTAssertEqual(
            tpIssue.flatMap { AutoCloseForm.message(for: $0, solBasis(isLimit: true)) },
            "Set it above the limit price, $187.01.")
        XCTAssertTrue(
            AutoCloseForm.issues(AutoClose(takeProfit: .exact("205.71"), stopLoss: .exact("177.66")), basis).isEmpty)
    }

    func testReviewCopy() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let ticket = OrderTicket(market: sol, direction: .long, leverage: 5)
        let preview = OrderPreview(ticket: ticket, amount: 70, rules: DemoData.rules)
        XCTAssertEqual(TicketCopy.reviewButton(preview), "Open long \u{00B7} $70")
        XCTAssertNil(TicketCopy.riskNotice(preview))
        XCTAssertEqual(TicketCopy.resultTitle(.positionOpened(preview)), "Long SOL opened")
        XCTAssertEqual(NumberFormat.dollars(preview.fee), "$0.18")
        let limit = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5),
            amount: 70, rules: DemoData.rules
        )
        XCTAssertEqual(TicketCopy.reviewButton(limit), "Place limit long \u{00B7} $70")
        XCTAssertEqual(TicketCopy.resultTitle(.limitOrderPlaced(limit)), "Limit long placed")
        XCTAssertEqual(TicketCopy.resultTitle(.openedAfterDelay(limit)), "Limit long placed")
        XCTAssertEqual(NumberFormat.liquidationPrice(limit.liquidationPrice, direction: .long), "$144.90")
        let high = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, leverage: 25), amount: 70, rules: DemoData.rules
        )
        XCTAssertEqual(TicketCopy.riskNotice(high), "At 25X, a 3.5% drop liquidates this position.")
        let btc = try XCTUnwrap(DemoData.market("BTC-USD"))
        let danger = OrderPreview(
            ticket: OrderTicket(market: btc, direction: .long, leverage: 80), amount: 70, rules: DemoData.rules
        )
        XCTAssertEqual(
            TicketCopy.riskNotice(danger), "At 80X, a 0.75% drop liquidates this position. It opens in Danger.")
    }
}

final class FixedPlainTests: XCTestCase {
    func testKeypadText() {
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("187.01"), scale: 2), "187.01")
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("1750"), scale: 2), "1750.00")
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("0.2214"), scale: 4), "0.2214")
    }
}
