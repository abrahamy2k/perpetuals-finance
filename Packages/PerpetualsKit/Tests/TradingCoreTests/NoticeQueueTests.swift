import XCTest

@testable import TradingCore

final class NoticeQueueTests: XCTestCase {
    func testAConfirmationTakesThePlaceOfTheOneBefore() {
        var queue = NoticeQueue()
        queue.add("Closed 50%.", .confirmation)
        queue.add("Order cancelled.", .confirmation)
        XCTAssertEqual(queue.current?.text, "Order cancelled.")
        queue.remove(queue.current?.id ?? 0)
        XCTAssertNil(queue.current)
    }

    func testARepeatIsAnotherNotice() {
        var queue = NoticeQueue()
        queue.add("Auto close set.", .confirmation)
        let first = queue.current?.id
        queue.add("Auto close set.", .confirmation)
        XCTAssertNotEqual(queue.current?.id, first)
    }

    func testAnEventStaysAndTheConfirmationWaits() {
        var queue = NoticeQueue()
        queue.add("SOL take profit filled at $200.62.", .event, positionID: "sol")
        queue.add("$500.00 added.", .confirmation)
        XCTAssertEqual(queue.current?.tone, .event)
        XCTAssertNil(queue.current?.holdSeconds)
        queue.removeAll(positionID: "sol")
        XCTAssertEqual(queue.current?.text, "$500.00 added.")
        XCTAssertEqual(queue.current?.holdSeconds, 4)
    }

    func testEventsAreReadInOrderAndALiquidationGoesFirst() {
        var queue = NoticeQueue()
        queue.add("SOL limit long filled at $180.00.", .event)
        queue.add("ETH limit short cancelled.", .cancelled)
        queue.add("DOGE long liquidated.", .liquidated, positionID: "doge")
        var seen: [Notice.Tone] = []
        while let next = queue.current {
            seen.append(next.tone)
            queue.remove(next.id)
        }
        XCTAssertEqual(seen, [.liquidated, .event, .cancelled])
    }

    func testAnOutcomeHoldsLonger() {
        var queue = NoticeQueue()
        queue.add("Not cancelled. Your order is still open.", .outcome)
        XCTAssertEqual(queue.current?.holdSeconds, 6)
    }
}
