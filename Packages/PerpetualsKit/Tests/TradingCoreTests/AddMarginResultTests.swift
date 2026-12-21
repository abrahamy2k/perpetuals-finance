import XCTest

@testable import TradingCore

/// Proposal A (approved 21 Dec 2026): the Add margin result shows the room coming back.
final class AddMarginResultTests: XCTestCase {
    func testDOGECautionPlusFifty() throws {
        let doge = try XCTUnwrap(DemoData.positions.first { $0.id == "demo-doge-long" })
        let before = doge.snapshot(markPrice: .exact("0.2214"), rules: DemoData.rules)
        var topped = doge
        topped.margin += 50
        let after = topped.snapshot(markPrice: .exact("0.2214"), rules: DemoData.rules)
        let copy = AddMarginResultCopy(amount: 50, before: before, after: after)
        XCTAssertEqual(copy.changeLine, "4.3% \u{2192} 6.9% to liquidation")
        XCTAssertEqual(copy.headline, "$50.00 added. Liquidation now $0.2060.")
        XCTAssertEqual(copy.note, "PnL in dollars stays the same. Return % now uses $250.00 of margin.")
        XCTAssertEqual(copy.stateRow, "Caution \u{00B7} under 5% \u{2192} Safe")
        XCTAssertEqual(before.assessment.state, .caution)
        XCTAssertEqual(after.assessment.state, .safe)
    }
}
