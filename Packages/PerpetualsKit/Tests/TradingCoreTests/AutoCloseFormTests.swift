import XCTest

@testable import TradingCore

final class AutoCloseFormTests: XCTestCase {
    private func solBasis(size: Decimal? = 350, isLimit: Bool = false) -> AutoCloseBasis {
        AutoCloseBasis(
            direction: .long, referencePrice: .exact("187.01"), leverage: 5, liquidationPrice: .exact("150.55"),
            size: size, isLimit: isLimit
        )
    }

    /// A return is asked for by a chip or by a line, and both give one price.
    func testAChipAndALineGiveTheSamePrice() {
        let returns = AutoCloseForm.takeProfitChips + AutoCloseForm.stopLossChips
        for basis in [solBasis(), solBasis(size: nil)] {
            for target in returns {
                let step = NSDecimalNumber(decimal: target / AutoCloseDrag.returnStep).intValue
                XCTAssertEqual(
                    AutoCloseForm.price(forReturn: target, basis), AutoCloseDrag.price(atStep: step, basis), "\(target)"
                )
            }
        }
    }

    func testFiguresUnderAPrice() {
        XCTAssertEqual(
            AutoCloseForm.figures(at: .exact("205.71"), return: .exact("0.5"), solBasis()),
            ["+50.00%", "+$35.00 before fees"])
        XCTAssertEqual(
            AutoCloseForm.figures(at: .exact("177.66"), return: .exact("-0.25"), solBasis()),
            ["\u{2212}25.00%", "\u{2212}$17.50 before fees"])
        // Until the size is known there is only the return.
        XCTAssertEqual(
            AutoCloseForm.figures(at: .exact("205.71"), return: .exact("0.5"), solBasis(size: nil)), ["+50.00%"])
    }

    func testPriceForReturn() {
        XCTAssertEqual(NumberFormat.price(AutoCloseForm.price(forReturn: .exact("0.5"), solBasis())), "$205.71")
        XCTAssertEqual(NumberFormat.price(AutoCloseForm.price(forReturn: .exact("-0.25"), solBasis())), "$177.66")
        XCTAssertEqual(
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: .exact("205.71"), solBasis())), "+50.00%"
        )
    }

    /// DOGE after + $50 (M' $250.00): returns use the margin now, from the entry.
    func testReturnUsesTheMarginNow() {
        let basis = AutoCloseBasis(
            direction: .long, referencePrice: .exact("0.2214"), leverage: 10, liquidationPrice: .exact("0.2060"),
            size: 2000, entryPrice: .exact("0.2340"), margin: 250
        )
        XCTAssertEqual(AutoCloseForm.price(forReturn: .exact("0.5"), basis), .exact("0.2486"))
        XCTAssertEqual(AutoCloseForm.price(forReturn: .exact("-0.5"), basis), .exact("0.2194"))
        XCTAssertEqual(
            NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: .exact("0.25"), basis)), "+54.70%")
        XCTAssertEqual(AutoCloseForm.result(at: .exact("0.25"), basis), "Gain $136.75 before fees")
    }

    func testResultWaitsForTheSize() {
        XCTAssertEqual(AutoCloseForm.result(at: .exact("205.71"), solBasis()), "Gain $35.00 before fees")
        XCTAssertEqual(AutoCloseForm.result(at: .exact("177.66"), solBasis()), "Lose $17.50 before fees")
        XCTAssertNil(AutoCloseForm.result(at: .exact("205.71"), solBasis(size: nil)))
    }

    func testMessages() {
        func message(_ form: AutoClose, _ basis: AutoCloseBasis) -> String? {
            AutoCloseForm.issues(form, basis).first.flatMap { AutoCloseForm.message(for: $0, basis) }
        }
        XCTAssertEqual(
            message(AutoClose(stopLoss: 140), solBasis()), "Set it above $150.55, where it is liquidated.")
        XCTAssertEqual(message(AutoClose(stopLoss: 190), solBasis()), "Set it below the current price, $187.01.")
        XCTAssertEqual(message(AutoClose(takeProfit: 180), solBasis()), "Set it above the current price, $187.01.")
        XCTAssertEqual(
            message(AutoClose(takeProfit: 180), solBasis(isLimit: true)), "Set it above the limit price, $187.01.")
        XCTAssertNil(message(AutoClose(takeProfit: .exact("205.71"), stopLoss: .exact("177.66")), solBasis()))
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
        XCTAssertEqual(TicketCopy.resultTitle(.limitOrderPlaced(limit)), "SOL limit long placed")
        XCTAssertEqual(TicketCopy.resultTitle(.openedAfterDelay(limit)), "SOL limit long placed")
        XCTAssertEqual(NumberFormat.liquidationPrice(limit.liquidationPrice, direction: .long), "$144.90")
        let high = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, leverage: 25), amount: 70, rules: DemoData.rules
        )
        XCTAssertEqual(TicketCopy.riskNotice(high), "Caution \u{00B7} under 5%")
        let btc = try XCTUnwrap(DemoData.market("BTC-USD"))
        let danger = OrderPreview(
            ticket: OrderTicket(market: btc, direction: .long, leverage: 80), amount: 70, rules: DemoData.rules
        )
        XCTAssertEqual(TicketCopy.riskNotice(danger), "Opens in Danger. A 0.75% drop liquidates it.")
        XCTAssertEqual(
            TicketCopy.riskNotice(danger)?.keepingLastWordsTogether,
            "Opens in Danger. A 0.75% drop liquidates\u{00A0}it.")
    }
}

final class FixedPlainTests: XCTestCase {
    func testKeypadText() {
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("187.01"), scale: 2), "187.01")
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("1750"), scale: 2), "1750.00")
        XCTAssertEqual(NumberFormat.fixedPlain(.exact("0.2214"), scale: 4), "0.2214")
    }
}
