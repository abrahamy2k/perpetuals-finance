import XCTest

@testable import TradingCore

final class LedgerTests: XCTestCase {
    /// Positions history: results take gain or loss colour, money that only moved is neutral, funding names its size.
    func testHistoryResultsAndFundingNote() throws {
        let rows = Dictionary(uniqueKeysWithValues: DemoData.history.map { ($0.id, $0) })
        func row(_ number: Int) throws -> ActivityEntry { try XCTUnwrap(rows["demo-activity-\(number)"]) }
        XCTAssertNil(try row(1).isGain, "opened")
        XCTAssertEqual(try row(3).isGain, true, "closed, +$34.27")
        XCTAssertEqual(try row(4).isGain, false, "stop loss, -$5.65")
        XCTAssertEqual(try row(5).isGain, false, "funding, -$0.06")
        XCTAssertNil(try row(6).isGain, "add funds")
        XCTAssertEqual(try row(5).note, "On $1,500.00")
        XCTAssertNil(ActivityEntry(id: "r", kind: .reward, marketSymbol: "XRP-USD", amount: 5).isGain)
    }

    /// Every Wallet row is the change in available it caused, with what is inside (flows.md §8 v2.6).
    func testWalletListsCashMoves() {
        let rows = DemoAccount().history.compactMap(\.cash)
        XCTAssertEqual(
            rows.map(\.title),
            ["Funding", "Opened ETH short", "Opened SOL long", "Margin and result back", "Stop loss", "Add funds"])
        XCTAssertEqual(
            rows.map(\.value),
            ["\u{2212}$0.06", "\u{2212}$150.75", "\u{2212}$70.18", "+$134.77", "+$44.48", "+$500.00"])
        XCTAssertEqual(rows[3].detail, "XRP-USD 10X")
        XCTAssertEqual(rows[3].note, "After $0.52 fee")
        XCTAssertEqual(rows[2].note, "Incl. $0.18 fee")
        XCTAssertEqual(rows[0].note, "On $1,500.00")
    }

    /// A position's result after fees is the sum of its cash rows: open SOL, then close it at the same price.
    func testResultIsTheSumOfCashRows() {
        var account = DemoAccount(available: .exact("1950.14"), positions: [], history: [])
        let market = Market(
            symbol: "SOL-USD", baseAsset: "SOL", name: "Solana", price: .exact("187.01"), change24h: 0, maxLeverage: 25)
        let position = account.open(
            OrderPreview(
                ticket: OrderTicket(market: market, direction: .long, leverage: 5), amount: 70, rules: DemoData.rules))
        account.close(positionID: position.id, share: 1, markPrice: .exact("187.01"))
        let cash = account.history.compactMap(\.cashMove).reduce(Decimal(0)) { $0 + $1.amount }
        XCTAssertEqual(account.closed[position.id]?.result, cash)
        XCTAssertEqual(NumberFormat.signedDollars(cash), "\u{2212}$0.36")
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
