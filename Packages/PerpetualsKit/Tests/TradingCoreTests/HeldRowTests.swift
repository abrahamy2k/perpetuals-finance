import Foundation
import XCTest

@testable import TradingCore

final class HeldRowTests: XCTestCase {
    private let sol = DemoData.positions[0]
    private let doge = DemoData.positions[2]

    private func at(_ mark: String, _ position: Position) -> PositionSnapshot {
        position.snapshot(markPrice: .exact(mark), rules: DemoData.rules)
    }

    private func walk(_ position: Position, from first: String, _ marks: [String]) -> [RiskState] {
        var rows = HeldRow.rows(after: [], [at(first, position)])
        return marks.map { mark in
            rows = HeldRow.rows(after: rows, [at(mark, position)])
            return rows[0].state
        }
    }

    func testTheRiskiestIsFirst() {
        let eth = DemoData.positions[1]
        let rows = HeldRow.rows(after: [], [at("187.01", sol), at("3790.12", eth), at("0.2214", doge)])
        XCTAssertEqual(rows.map(\.id), [doge.id, eth.id, sol.id])
        XCTAssertEqual(rows.map(\.state), [.caution, .safe, .safe])
    }

    func testAWorseStateIsTakenAtOnceAndLeftOnlyPastTheBand() {
        // 4.9%, 5.2%, 4.9%, 5.4%, 5.6% to liquidation.
        XCTAssertEqual(
            walk(doge, from: "0.2235", ["0.2227", "0.2234", "0.2227", "0.2239", "0.2244"]),
            [.caution, .caution, .caution, .caution, .safe])
        // 52%, 54.9%, 55.1% left; then 22%, 24.9%, 25.1%.
        XCTAssertEqual(walk(sol, from: "164.30", ["165.40", "166.36", "166.44"]), [.caution, .caution, .safe])
        XCTAssertEqual(walk(sol, from: "153.60", ["154.70", "155.69", "155.77"]), [.danger, .danger, .caution])
    }

    func testAddedMarginReadsTheStateFresh() {
        let rows = HeldRow.rows(after: [], [at("0.2227", doge)])
        XCTAssertEqual(HeldRow.rows(after: rows, [at("0.2235", doge)])[0].state, .caution)
        var added = doge
        added.margin += 1
        XCTAssertEqual(HeldRow.rows(after: rows, [at("0.2235", added)])[0].state, .safe)
    }

    /// A third of $70 is $23.33: the margin that stays is $46.67, never a fraction of a cent.
    func testAPartialCloseMovesWholeCents() {
        var account = DemoAccount()
        let estimate = account.close(
            positionID: sol.id, share: Decimal(1) / Decimal(3), markPrice: .exact("187.01"))
        XCTAssertEqual(estimate?.remaining.margin, .exact("46.67"))
        XCTAssertEqual(account.positions.first { $0.id == sol.id }?.margin, .exact("46.67"))
        XCTAssertEqual(account.available, account.available.cents)
    }
}
