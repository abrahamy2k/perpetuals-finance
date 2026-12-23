import Foundation
import XCTest

@testable import TradingCore

/// What a late answer does when its position or order has already ended, and the ticket's fee check.
final class LateAnswerTests: XCTestCase {
    private func limit() throws -> OrderPreview {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        return OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5), amount: 70,
            rules: DemoData.rules)
    }

    /// The write changes nothing, whatever the answer: the same banner and the same row for all three.
    func testAddedMarginComesBackWhateverTheAnswer() {
        for outcome in PendingOutcome.allCases {
            var account = DemoAccount()
            let write = account.beginPending(.addMargin(positionID: "demo-doge-long", amount: 27))
            account.process(marks: ["DOGE-USD": .exact("0.2100")])
            let resolution = account.resolvePending(write.id, outcome: outcome)
            XCTAssertEqual(
                resolution?.bannerText, "Margin not added. Your DOGE long ended first. $27.00 back to available.")
            XCTAssertEqual(resolution?.isConfirmation, false)
            XCTAssertEqual(account.available, .exact("1950.14"))
            XCTAssertEqual(account.history.first?.kind, .notCompleted(title: "Margin not added"))
            XCTAssertEqual(account.history.first?.marketSymbol, "DOGE-USD")
        }
    }

    func testACancelSaysTheOrderFilledFirstWhateverTheAnswer() throws {
        for outcome in PendingOutcome.allCases {
            var account = DemoAccount()
            let order = account.place(try limit())
            let write = account.beginPending(.cancel(order))
            account.process(marks: ["SOL-USD": .exact("179.90")])
            let available = account.available
            let resolution = account.resolvePending(write.id, outcome: outcome)
            XCTAssertEqual(resolution?.bannerText, "Not cancelled. Your SOL limit long filled first.")
            XCTAssertEqual(resolution?.foundNothingLeft, true)
            XCTAssertEqual(account.available, available)
            XCTAssertEqual(account.history.first?.kind, .notCompleted(title: "Cancel not done"))
            XCTAssertEqual(account.history.first?.marketSymbol, "SOL-USD")
        }
    }

    func testACloseAfterTheEndingIsSilent() {
        for outcome in PendingOutcome.allCases {
            var account = DemoAccount()
            let write = account.beginPending(
                .close(positionID: "demo-sol-long", share: 1, markPrice: .exact("187.01")))
            account.process(marks: ["SOL-USD": .exact("200.70")])
            let rows = account.history.count
            let resolution = account.resolvePending(write.id, outcome: outcome)
            XCTAssertNotNil(resolution)
            XCTAssertNil(resolution?.bannerText)
            XCTAssertEqual(account.history.count, rows)
            XCTAssertTrue(account.pending.isEmpty)
        }
    }

    /// Limit orders keep room for their fee too, though it is only taken at the fill.
    func testALimitOrderNeedsItsFee() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let ticket = OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), amount: 1950, leverage: 5)
        let state = TicketValidator.evaluate(ticket, available: .exact("1950.14"), rules: DemoData.rules)
        XCTAssertEqual(
            state.issues, [.aboveAvailableWithFee(available: .exact("1950.14"), needed: .exact("1954.88"))])
        XCTAssertTrue(state.issues.allSatisfy(\.needsFunds))
        XCTAssertFalse(TicketIssue.belowMinimum(minimumMargin: 10).needsFunds)
    }

    /// A limit fills while Review is open and takes its fee, so an order for everything no longer fits: Review asks
    /// again when the answer comes and refuses it. Without that, available would end below zero.
    func testAFillWhileReviewIsOpenLeavesTooLittleForTheOrder() throws {
        var account = DemoAccount()
        account.place(try limit())
        let eth = try XCTUnwrap(DemoData.market("ETH-USD"))
        let ticket = OrderTicket(market: eth, direction: .long, amount: .exact("1875.45"), leverage: 5)
        let state = TicketValidator.evaluate(ticket, available: account.available, rules: DemoData.rules)
        guard case .valid(let reviewed) = state else { return XCTFail("Expected a valid ticket, got \(state)") }
        XCTAssertTrue(TicketValidator.covers(reviewed, available: account.available))
        account.process(marks: ["SOL-USD": .exact("179.90")])
        XCTAssertFalse(TicketValidator.covers(reviewed, available: account.available))
        XCTAssertEqual(account.available - reviewed.margin - reviewed.fee.cents, .exact("-0.18"))
    }

    func testAboveSizeSaysWhy() throws {
        let position = try XCTUnwrap(DemoAccount().positions.first { $0.id == "demo-sol-long" })
        let state = AddMarginState.evaluate(
            position, amount: 300, available: .exact("1950.14"), markPrice: .exact("187.01"), rules: DemoData.rules)
        XCTAssertEqual(state.message, "You can add up to $280.00.")
        guard case .aboveSize(let maximum)? = state.issues.first else { return XCTFail("Expected above size") }
        XCTAssertEqual(
            AddMarginState.aboveSizeText(maximum: maximum),
            "You can add up to $280.00.")
    }
}
