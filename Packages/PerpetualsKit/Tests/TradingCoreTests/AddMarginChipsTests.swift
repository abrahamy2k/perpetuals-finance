import XCTest

@testable import TradingCore

final class AddMarginChipsTests: XCTestCase {
    /// The amount is the smallest that is enough: a dollar less is not.
    func testEachChipIsTheSmallestWholeDollarThatIsEnough() throws {
        let market = try XCTUnwrap(SavedMarkets.load().first { $0.id == "BTC-USD" })
        for margin in [Decimal(10), 87, 1_000, 9_700] {
            for drop in ["1", "0.995", "0.99"] {
                let mark = market.markPrice * .exact(drop)
                let position = Position(
                    id: "btc", marketSymbol: market.id, direction: .long, leverage: 40, margin: margin,
                    size: margin * 40, entryPrice: market.markPrice)
                func state(adding amount: Decimal) -> RiskState {
                    var moved = position
                    moved.margin += amount
                    return moved.snapshot(markPrice: mark, rules: market.rules).assessment.state
                }
                let chips = AddMarginChips.chips(position, markPrice: mark, rules: market.rules)
                XCTAssertFalse(chips.isEmpty)
                for chip in chips {
                    XCTAssertEqual(chip.amount, chip.amount.rounded(scale: 0))
                    if chip.title == AddMarginChips.reachSafe { XCTAssertEqual(state(adding: chip.amount), .safe) }
                    XCTAssertNotEqual(state(adding: chip.amount), .danger)
                    XCTAssertEqual(chip.amount, linear(position, mark, market.rules, chip.title), "\(margin) \(drop)")
                }
            }
        }
    }

    /// The same search one dollar at a time, from 40 under the answer, which is what the chip must agree with.
    private func linear(_ position: Position, _ mark: Decimal, _ rules: TradingRules, _ title: String) -> Decimal? {
        let rule = RiskRule.standard
        let isSafe = title == AddMarginChips.reachSafe
        let answer = AddMarginChips.chips(position, markPrice: mark, rules: rules).first { $0.title == title }
        guard let answer else { return nil }
        let from = max(1, NSDecimalNumber(decimal: answer.amount).intValue - 40)
        for dollars in from...(from + 80) {
            var moved = position
            moved.margin += Decimal(dollars)
            let risk = moved.snapshot(markPrice: mark, rules: rules).risk
            let isEnough =
                isSafe
                ? risk.bufferLeft > rule.bufferSafeAbove + rule.bufferBand
                    && risk.distanceToLiquidation >= rule.distanceCautionBelow + rule.distanceBand
                : risk.bufferLeft >= rule.bufferDangerBelow + rule.bufferBand
                    && risk.distanceToLiquidation >= rule.distanceDangerBelow + rule.distanceBand
            if isEnough { return Decimal(dollars) }
        }
        return nil
    }
}
