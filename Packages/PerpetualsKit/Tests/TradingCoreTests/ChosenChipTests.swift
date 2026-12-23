import XCTest

@testable import TradingCore

/// Reach Safe and Leave Danger with the price moving under an open sheet.
final class ChosenChipTests: XCTestCase {
    private func chips(at price: String) -> [AddMarginChips.Chip] {
        AddMarginChips.chips(DemoData.positions[2], markPrice: .exact(price), rules: DemoData.rules)
    }

    private func state(adding amount: Decimal, at price: String) -> RiskState {
        var doge = DemoData.positions[2]
        doge.margin += amount
        return doge.snapshot(markPrice: .exact(price), rules: DemoData.rules).assessment.state
    }

    /// DOGE in Caution at $0.2214 needs $50. It falls into Danger: the chosen chip goes up and still reaches Safe, and
    /// Leave Danger appears.
    func testAChosenChipGoesUpWithThePrice() throws {
        let start = chips(at: "0.2214")
        XCTAssertEqual(start.map(\.title), ["Reach Safe"])
        var chosen = try XCTUnwrap(start.first)
        XCTAssertEqual(chosen.amount, 50)
        for price in ["0.2210", "0.2195", "0.2170", "0.2150"] {
            let now = chips(at: price)
            chosen = AddMarginChips.following(chosen, now)
            XCTAssertEqual(state(adding: chosen.amount, at: price), .safe, price)
            XCTAssertEqual(AddMarginChips.shown(now, chosen: chosen).first, chosen, "One amount on chip and preview")
        }
        let danger = AddMarginChips.shown(chips(at: "0.2150"), chosen: chosen)
        XCTAssertEqual(danger.map(\.title), ["Reach Safe", "Leave Danger"])
    }

    /// The price comes back: the chosen amount stays, and one that is not chosen follows it down.
    func testAChosenChipNeverGoesDown() throws {
        let danger = chips(at: "0.2150")
        let chosen = try XCTUnwrap(danger.first)
        let back = chips(at: "0.2214")
        XCTAssertEqual(AddMarginChips.following(chosen, back), chosen)
        XCTAssertEqual(AddMarginChips.shown(back, chosen: chosen), [chosen])
        XCTAssertLessThan(try XCTUnwrap(back.first).amount, chosen.amount)
    }

    /// The price alone takes the position out of Danger: the chosen chip stays, after Reach Safe.
    func testAChosenChipStaysWhenThePriceChangesTheState() throws {
        let leave = try XCTUnwrap(chips(at: "0.2150").last)
        XCTAssertEqual(leave.title, "Leave Danger")
        XCTAssertEqual(
            AddMarginChips.shown(chips(at: "0.2214"), chosen: leave).map(\.title), ["Reach Safe", "Leave Danger"])
        let reach = try XCTUnwrap(chips(at: "0.2214").first)
        XCTAssertEqual(AddMarginChips.shown([], chosen: reach), [reach])
        XCTAssertEqual(AddMarginChips.following(reach, []), reach)
    }

    /// Above available, funds solve it; above what the position takes, they do not.
    func testWhenFundsSolveIt() {
        func needsFunds(_ amount: Decimal, available: Decimal) -> Bool {
            AddMarginState.evaluate(
                DemoData.positions[2], amount: amount, available: available, markPrice: .exact("0.2214"),
                rules: DemoData.rules
            ).needsFunds
        }
        XCTAssertTrue(needsFunds(50, available: 20))
        XCTAssertFalse(needsFunds(50, available: 50))
        // Above both limits, the smaller one is what the sheet names and what its button solves.
        XCTAssertTrue(needsFunds(1_900, available: 20))
        XCTAssertFalse(needsFunds(1_900, available: 1_850))
        XCTAssertFalse(needsFunds(0, available: 0))
    }
}
