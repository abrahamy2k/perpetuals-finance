import XCTest

@testable import TradingCore

/// The Add margin result shows the room coming back.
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
        XCTAssertEqual(copy.spoken, "$50.00 added. Liquidation now $0.2060. PnL in dollars stays the same.")
        XCTAssertEqual(copy.changes.map(\.name), ["Margin", "Leverage", "Liquidation price"])
        XCTAssertEqual(copy.changes.map(\.before), ["$200.00", "10X", "$0.2118"])
        XCTAssertEqual(copy.changes.map(\.after), ["$250.00", "8X", "$0.2060"])
        XCTAssertEqual(copy.stateRow, "Caution \u{00B7} under 5% \u{2192} Safe")
        XCTAssertEqual(before.assessment.state, .caution)
        XCTAssertEqual(after.assessment.state, .safe)
    }

    /// Above both limits it names the smaller one, and the button goes with the words.
    func testAboveBothLimitsSaysTheSmaller() {
        func message(_ amount: Decimal, available: Decimal) -> (String?, Bool) {
            let state = AddMarginState.evaluate(
                DemoData.positions[2], amount: amount, available: available, markPrice: .exact("0.2214"),
                rules: DemoData.rules)
            return (state.message, state.needsFunds)
        }
        XCTAssertEqual(message(2_500, available: .exact("1950.14")).0, "You can add up to $1,800.00.")
        XCTAssertFalse(message(2_500, available: .exact("1950.14")).1)
        XCTAssertEqual(message(1_990, available: .exact("1950.14")).0, "You can add up to $1,800.00.")
        XCTAssertEqual(message(2_500, available: 1_800).0, "You can add up to $1,800.00.", "The two are one")
        XCTAssertEqual(message(2_500, available: 1_000).0, "More than you have available.")
        XCTAssertTrue(message(2_500, available: 1_000).1)
        XCTAssertEqual(message(1_900, available: 5_000).0, "You can add up to $1,800.00.")
        XCTAssertEqual(message(60, available: 50).0, "More than you have available.")
        XCTAssertTrue(message(60, available: 50).1)
        XCTAssertNil(message(50, available: 50).0)
    }
}
