import XCTest

@testable import TradingCore

/// Every amount in the account is whole cents, so the lines a person reads always add up to their total.
final class WholeCentsTests: XCTestCase {
    /// A size that does not divide: the size stays as typed and the margin is rounded up to cover it.
    func testASizeTypedTakesAMarginInCents() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let ticket = OrderTicket(market: sol, direction: .long, amountMode: .size, leverage: 3)
        let preview = OrderPreview(ticket: ticket, amount: 200, rules: .demo)
        XCTAssertEqual(preview.margin, .exact("66.67"))
        XCTAssertEqual(preview.size, 200)
        var account = DemoAccount(available: 100, positions: [], history: [])
        account.open(preview)
        XCTAssertEqual(account.available, .exact("33.23"))
    }

    /// A limit typed by its size opens with that size, and not with its margin times its leverage.
    func testALimitTypedBySizeKeepsItsSize() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        for (size, leverage) in [(Decimal(200), 3), (500, 18), (1_001, 80)] {
            var account = DemoAccount(available: 1_000, positions: [], history: [])
            let ticket = OrderTicket(
                market: sol, direction: .long, kind: .limit(price: 180), amountMode: .size, leverage: leverage)
            let order = account.place(OrderPreview(ticket: ticket, amount: size, rules: .demo))
            account.process(marks: ["SOL-USD": 180])
            let position = try XCTUnwrap(account.positions.first)
            XCTAssertEqual(position.size, size)
            XCTAssertEqual(position.margin, order.margin)
            XCTAssertEqual(position.leverage, leverage)
        }
    }

    /// 25% of $70 is $17.50, half of what is left $26.25, and a quarter of that rest $6.56.
    func testPartClosesStayInCents() throws {
        var account = DemoAccount(available: 0, positions: [DemoData.positions[0]], history: [])
        let mark = Decimal.exact("187.01")
        let first = try XCTUnwrap(account.positions.first).snapshot(markPrice: mark, rules: .demo)
        var margin = Decimal(70)
        for (share, closed) in [("0.25", "17.50"), ("0.5", "26.25"), ("0.25", "6.56")] {
            let sheet = try XCTUnwrap(account.positions.first).snapshot(markPrice: mark, rules: .demo)
                .closeEstimate(share: .exact(share), rules: .demo)
            let before = account.available
            let done = try XCTUnwrap(
                account.close(positionID: "demo-sol-long", share: .exact(share), markPrice: mark, rules: .demo))
            XCTAssertEqual(done, sheet, "The sheet and the account read one figure")
            XCTAssertEqual(done.closedMargin, .exact(closed))
            margin -= .exact(closed)
            let left = try XCTUnwrap(account.positions.first)
            XCTAssertEqual(left.margin, margin)
            XCTAssertEqual(account.available - before, done.cashBack)
            XCTAssertEqual(account.history.first?.cashMove?.amount, done.cashBack)
            let now = left.snapshot(markPrice: mark, rules: .demo)
            XCTAssertEqual(
                Decimal.settled(now.liquidationPrice), Decimal.settled(first.liquidationPrice), "It does not move")
        }
    }

    /// Any share leaves whole cents, closes at least one, and Wallet's lines add up to its total.
    func testAnyShareLeavesWholeCents() throws {
        for position in DemoData.positions {
            for hundredths in stride(from: 1, through: 99, by: 7) {
                var account = DemoAccount(available: 0, positions: [position], history: [])
                let mark = position.entryPrice * .exact("1.0123")
                let share = Decimal(hundredths) / 100 + .exact("0.00037")
                guard account.close(positionID: position.id, share: share, markPrice: mark, rules: .demo) != nil else {
                    continue
                }
                let left = try XCTUnwrap(account.positions.first)
                XCTAssertEqual(left.margin, left.margin.cents)
                XCTAssertEqual(account.available, account.available.cents)
                let summary = account.account.summary(of: [left.snapshot(markPrice: mark, rules: .demo)])
                XCTAssertEqual(
                    summary.equity, summary.available.cents + summary.marginInPositions.cents + summary.unrealisedPnL)
            }
        }
    }

    func testTheSmallestPartIsOneCent() {
        XCTAssertEqual(CloseEstimate.closedMargin(of: 70, share: .exact("0.00001")), .exact("0.01"))
        XCTAssertEqual(CloseEstimate.closedMargin(of: 70, share: 0), 0)
        XCTAssertEqual(CloseEstimate.closedMargin(of: 70, share: 1), 70)
    }
}
