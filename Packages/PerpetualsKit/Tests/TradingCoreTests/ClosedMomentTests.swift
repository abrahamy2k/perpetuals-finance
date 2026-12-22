import XCTest

@testable import TradingCore

final class ClosedMomentTests: XCTestCase {
    /// Each part ends before the next one begins, so nothing is seen twice.
    func testOnePartAfterAnother() {
        XCTAssertEqual(ClosedMoment.lineDelay + ClosedMoment.line, ClosedMoment.restDelay)
        XCTAssertEqual(ClosedMoment.restDelay + ClosedMoment.rest, ClosedMoment.summaryDelay)
        XCTAssertGreaterThanOrEqual(ClosedMoment.resultDelay + ClosedMoment.result, ClosedMoment.settle)
    }

    /// Closing the last position leaves the message in the place of the summary line.
    func testClosingTheLastPositionLeavesNoneOpen() throws {
        var account = DemoAccount(positions: [try XCTUnwrap(DemoData.positions.first)])
        account.close(positionID: "demo-sol-long", share: 1, markPrice: .exact("187.01"))
        XCTAssertTrue(account.positions.isEmpty)
        XCTAssertEqual(account.history.first?.positionID, "demo-sol-long")
        XCTAssertEqual(account.closed["demo-sol-long"]?.kind, .closed)
    }
}
