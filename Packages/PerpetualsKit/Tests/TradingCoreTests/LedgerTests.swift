import XCTest

@testable import TradingCore

final class LedgerTests: XCTestCase {
    func testWalletListsCashMoves() {
        let rows = DemoAccount().history.compactMap(\.cash)
        XCTAssertEqual(
            rows.map(\.title), ["Opened ETH short", "Opened SOL long", "Margin and result returned", "Add funds"])
        XCTAssertEqual(rows.map(\.value), ["\u{2212}$150.00", "\u{2212}$70.00", "+$134.28", "+$500.00"])
        XCTAssertEqual(rows[2].detail, "XRP-USD 10X")
        XCTAssertEqual(rows[0].note, "From available")
    }

    func testHistoryNotes() {
        let history = DemoAccount().history
        XCTAssertEqual(history.first { $0.id == "demo-activity-1" }?.note, "Margin $70.00")
        XCTAssertEqual(history.first { $0.kind == .deposit }?.note, "To available")
    }

    /// Seeded ledger newest first (flows.md §7 v2.4), and a new event goes on top.
    func testActivityNewestFirst() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        var account = DemoAccount(now: now)
        XCTAssertEqual(
            account.history.map(\.id),
            [
                "demo-activity-5", "demo-activity-2", "demo-activity-1", "demo-activity-3", "demo-activity-4",
                "demo-activity-6",
            ])
        XCTAssertEqual(
            account.history.compactMap(\.at).map { RelativeTime.text($0, now: now) },
            ["1h ago", "1d ago", "2d ago", "2d ago", "3d ago", "4d ago"])
        account.credit(10)
        XCTAssertEqual(account.history.first?.kind, .deposit)
    }

    /// A position's Recent activity lists only its own events, by position id.
    func testActivityByPosition() throws {
        var account = DemoAccount()
        XCTAssertEqual(account.activity(positionID: "demo-sol-long").map(\.id), ["demo-activity-1"])
        let market = try XCTUnwrap(DemoData.markets.first { $0.symbol == "SOL-USD" })
        let ticket = OrderTicket(market: market, direction: .long, leverage: 5)
        let opened = account.open(OrderPreview(ticket: ticket, amount: 70, rules: DemoData.rules), id: "second-sol")
        XCTAssertEqual(account.activity(positionID: opened.id).count, 1)
        XCTAssertEqual(account.activity(positionID: "demo-sol-long").map(\.id), ["demo-activity-1"])
        XCTAssertEqual(account.openCount(symbol: "SOL-USD", direction: .long), 2)
        XCTAssertEqual(
            TicketCopy.secondPosition(base: "SOL", direction: .long, count: 2),
            "You already have 2 SOL longs. This opens another position.")
        XCTAssertEqual(
            TicketCopy.secondPosition(base: "SOL", direction: .long, count: 1),
            "You already have a SOL long. This opens a second position.")
    }

    func testSharedSeed() {
        XCTAssertEqual(DemoData.seed, 7)
    }
}
