import XCTest

@testable import TradingCore

/// A send leaves the balance as it is when it is confirmed. The account keeps moving while the sheet is open: money
/// that arrives between the quote and the send stays, and a send the balance no longer covers does not happen.
final class SendBalanceTests: XCTestCase {
    private func quote(_ amount: Decimal, from account: DemoAccount) throws -> SendQuote {
        let address = try XCTUnwrap(ArbitrumAddress("0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e"))
        return SendQuote(amount: amount, available: account.available, address: address)
    }

    private func order(_ symbol: String, limit: String? = nil) throws -> OrderPreview {
        let market = try XCTUnwrap(DemoData.market(symbol))
        let kind: OrderKind = limit.map { .limit(price: .exact($0)) } ?? .market
        return OrderPreview(
            ticket: OrderTicket(market: market, direction: .long, kind: kind, leverage: 5), amount: 70,
            rules: DemoData.rules)
    }

    /// Every Wallet row is the change in available it caused, so the rows add up to the balance.
    private func expectLedgerAddsUp(_ account: DemoAccount, line: UInt = #line) {
        let seeded = Set(DemoData.history.map(\.id))
        let moved = account.history.filter { !seeded.contains($0.id) }.reduce(Decimal(0)) { sum, entry in
            if let cash = entry.cashMove { return sum + cash.amount }
            if case .sent = entry.kind { return sum + entry.amount }
            return sum
        }
        XCTAssertEqual(DemoData.account.available + moved, account.available, line: line)
    }

    func testALimitFillAndItsRewardSurviveTheSend() throws {
        var account = DemoAccount()
        account.place(try order("XRP-USD", limit: "3.51"))
        let send = try quote(250, from: account)
        XCTAssertEqual(account.process(marks: ["XRP-USD": .exact("3.51")]).filled.count, 1)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,884.96")
        XCTAssertEqual(account.settle(.sent, send), .sent)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,633.96")
        expectLedgerAddsUp(account)
    }

    func testATakeProfitSurvivesTheSend() throws {
        var account = DemoAccount()
        let send = try quote(250, from: account)
        XCTAssertEqual(account.process(marks: ["SOL-USD": .exact("200.64")]).triggered, ["demo-sol-long"])
        XCTAssertEqual(NumberFormat.dollars(account.available), "$2,054.95")
        XCTAssertEqual(account.settle(.sent, send), .sent)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,803.95")
        expectLedgerAddsUp(account)
    }

    func testAnUnknownOrderThatResolvesSurvivesTheSend() throws {
        for (outcome, after) in [
            (PendingOutcome.rejected, "$1,699.14"), (.notSent, "$1,699.14"), (.filled, "$1,628.96"),
        ] {
            var account = DemoAccount()
            let write = account.beginPending(.open(try order("SOL-USD")))
            let send = try quote(250, from: account)
            account.resolvePending(write.id, outcome: outcome)
            XCTAssertEqual(account.settle(.sent, send), .sent)
            XCTAssertEqual(NumberFormat.dollars(account.available), after, outcome.rawValue)
            expectLedgerAddsUp(account)
        }
    }

    /// The fill's fee takes the balance $0.18 under a send of everything: it is not sent and nothing is charged.
    func testASendTheBalanceNoLongerCoversDoesNotHappen() throws {
        for outcome in [SendOutcome.sent, .unknown] {
            var account = DemoAccount()
            account.place(try order("SOL-USD", limit: "180.00"))
            let send = try quote(SendRules.maximum(available: account.available), from: account)
            account.process(marks: ["SOL-USD": .exact("180.00")])
            let before = account
            XCTAssertEqual(NumberFormat.dollars(account.available), "$1,879.96")
            XCTAssertEqual(account.settle(outcome, send), .rejected, outcome.rawValue)
            XCTAssertEqual(account, before)
            // The sheet reads the same balance, so Review turns Send off with the line the amount step uses.
            XCTAssertEqual(SendAmountState.evaluate(send.amount, available: account.available), .aboveAvailable)
        }
    }

    func testASendOfExactlyTheBalanceGoesThrough() throws {
        var account = DemoAccount()
        let send = try quote(SendRules.maximum(available: account.available), from: account)
        XCTAssertEqual(account.settle(.sent, send), .sent)
        XCTAssertEqual(account.available, 0)
    }

    func testOnlyASentSendMovesMoneyNow() throws {
        for outcome in [SendOutcome.notSent, .rejected, .unknown] {
            var account = DemoAccount()
            let before = account
            XCTAssertEqual(account.settle(outcome, try quote(250, from: account)), outcome)
            XCTAssertEqual(account, before, outcome.rawValue)
        }
    }

    func testTwoEqualSendsAreTwoRows() throws {
        var account = DemoAccount()
        for _ in 0..<2 { _ = account.settle(.sent, try quote(250, from: account)) }
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,448.14")
        XCTAssertEqual(Set(account.history.map(\.id)).count, account.history.count)
    }

    /// Add margin and Add funds check the balance now too, and say when they did nothing.
    func testAddMarginAndAddFundsRefuseAgainstTheBalanceNow() throws {
        var account = DemoAccount()
        XCTAssertTrue(account.addMargin(positionID: "demo-doge-long", amount: 50))
        account.debit(account.available - 40)
        XCTAssertFalse(account.addMargin(positionID: "demo-doge-long", amount: 50))
        XCTAssertFalse(account.addMargin(positionID: "gone", amount: 10))
        XCTAssertEqual(account.available, 40)
        XCTAssertFalse(account.addFunds(9_999))
        XCTAssertEqual(account.available, 40)
    }
}
