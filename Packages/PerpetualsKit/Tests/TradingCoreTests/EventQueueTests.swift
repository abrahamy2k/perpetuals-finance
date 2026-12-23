import XCTest

@testable import TradingCore

final class EventQueueTests: XCTestCase {
    /// A cancel is being checked when the order ends by its fee. The banner of the fee has told it: the answer adds
    /// nothing. An order that filled is still told.
    func testACancelOfAnOrderThatEndedByItsFeeSaysNothing() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        for (available, isTold) in [("70.10", true), ("70.18", false)] {
            var account = DemoAccount(available: .exact(available), positions: [], history: [])
            let ticket = OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5)
            let order = account.place(OrderPreview(ticket: ticket, amount: 70, rules: DemoData.rules))
            let write = account.beginPending(.cancel(order))
            account.process(marks: ["SOL-USD": 180])
            let rows = account.history.count
            let resolution = account.resolvePending(write.id, outcome: .filled, rules: { _ in DemoData.rules })
            XCTAssertEqual(
                resolution?.bannerText, isTold ? nil : "Not cancelled. Your SOL limit long filled first.")
            XCTAssertEqual(account.history.count, isTold ? rows : rows + 1)
        }
    }

    /// SOL's take profit and two limits at one price of which available can pay one fee, all on the same mark.
    func testEventsWaitTheirTurn() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        var account = DemoAccount(available: .exact("140.20"), positions: [DemoData.positions[0]], history: [])
        for _ in 0..<2 {
            let ticket = OrderTicket(market: sol, direction: .short, kind: .limit(price: 201), leverage: 5)
            account.place(OrderPreview(ticket: ticket, amount: 70, rules: DemoData.rules))
        }
        let events = account.process(marks: ["SOL-USD": 201])
        XCTAssertEqual(events.filled.count, 1)
        XCTAssertEqual(events.cancelled.count, 1)
        XCTAssertEqual(events.triggered, ["demo-sol-long"])

        var queue = EventQueue()
        for event in events.limits { queue.add(.limit(event)) }
        let summary = try XCTUnwrap(account.closed["demo-sol-long"])
        let away = try XCTUnwrap(AwayEvent(positionID: "demo-sol-long", summary: summary, at: Date()))
        queue.add(.away(away))

        XCTAssertEqual(queue.current?.text, "SOL limit short filled at $201.00.")
        XCTAssertNotNil(queue.current?.positionID)
        queue.dismiss(try XCTUnwrap(queue.current).id)
        XCTAssertEqual(
            queue.current?.text,
            "SOL limit short cancelled. Not enough available for its $0.18 fee. $70.00 back to available.")
        XCTAssertNil(queue.current?.positionID)
        queue.dismiss(try XCTUnwrap(queue.current).id)
        XCTAssertEqual(queue.current?.positionID, "demo-sol-long")
        // Seen on its own screen meanwhile: it is not told again.
        queue.removeAway("demo-sol-long")
        XCTAssertNil(queue.current)
        queue.dismiss("limit-none")
        XCTAssertNil(queue.current)
    }

    /// Liquidations first, in their order. What was showing comes back after them, and nothing is lost.
    func testALiquidationGoesFirst() throws {
        func event(_ id: String, _ kind: ClosedSummary.Kind) throws -> AccountEvent {
            let position = Position(
                id: id, marketSymbol: "DOGE-USD", direction: .long, leverage: 10, margin: 200, size: 2_000,
                entryPrice: .exact("0.2340"))
            var account = DemoAccount(available: 0, positions: [position], history: [])
            if kind == .liquidated {
                account.liquidate(positionID: id, price: .exact("0.2118"), at: Date())
            } else {
                account.setAutoClose(AutoClose(takeProfit: .exact("0.24")), positionID: id)
                account.process(marks: ["DOGE-USD": .exact("0.24")])
            }
            let summary = try XCTUnwrap(account.closed[id])
            XCTAssertEqual(summary.kind, kind)
            return .away(try XCTUnwrap(AwayEvent(positionID: id, summary: summary, at: Date())))
        }
        var queue = EventQueue()
        queue.add(try event("a", .takeProfit))
        queue.add(try event("b", .liquidated))
        queue.add(try event("c", .takeProfit))
        queue.add(try event("d", .liquidated))
        var told: [String] = []
        while let current = queue.current {
            told.append(current.positionID ?? "")
            queue.dismiss(current.id)
        }
        XCTAssertEqual(told, ["b", "d", "a", "c"])
    }
}
