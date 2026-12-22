import XCTest

@testable import TradingCore

final class HeldPositionsTests: XCTestCase {
    private func snapshot(_ asset: String, at mark: String, addingMargin added: Decimal = 0) throws -> PositionSnapshot
    {
        var position = try XCTUnwrap(DemoData.positions.first { $0.marketSymbol == asset + "-USD" })
        position.margin += added
        return position.snapshot(markPrice: .exact(mark), rules: DemoData.rules)
    }

    func testRiskiestFirst() throws {
        let list = HeldPositions().next([
            try snapshot("SOL", at: "187.01"), try snapshot("ETH", at: "3790.12"), try snapshot("DOGE", at: "0.2214"),
        ])
        XCTAssertEqual(list.rows.map(\.state), [.caution, .safe, .safe])
        let ids = try ["DOGE", "ETH", "SOL"].map { try snapshot($0, at: "1").position.id }
        XCTAssertEqual(list.rows.map(\.id), ids)
    }

    /// 4.9%, 5.2%, 4.9%, 5.4%, 5.6% to liquidation.
    func testAWorseStateIsTakenAtOnceAndGivenUpPastTheBand() throws {
        var list = HeldPositions().next([try snapshot("DOGE", at: "0.2235")])
        XCTAssertEqual(list.rows.map(\.isCard), [false])
        var seen: [Bool] = []
        for mark in ["0.2227", "0.2234", "0.2227", "0.2239", "0.2244"] {
            list = list.next([try snapshot("DOGE", at: mark)])
            seen += list.rows.map(\.isCard)
        }
        XCTAssertEqual(seen, [true, true, true, true, false])
    }

    /// In the band the card stays and what it reads now has no state word.
    func testTheReadingInTheBandHasNoWord() throws {
        let inBand = try snapshot("DOGE", at: "0.2234")
        XCTAssertEqual(inBand.assessment.state, .safe)
        XCTAssertNil(PositionRow(snapshot: inBand, baseAsset: "DOGE").rowLabel)
    }

    /// The band covers the loss too. SOL's distance is Safe here, so only what it has lost counts: 52% of its room left
    /// after 48% keeps the card with no word, 23% after 19% stays held as Danger and reads Caution in its short label.
    func testTheBandHoldsTheLossToo() throws {
        func label(_ mark: String) throws -> String? {
            PositionRow(snapshot: try snapshot("SOL", at: mark), baseAsset: "SOL").rowLabel
        }
        var list = HeldPositions().next([try snapshot("SOL", at: "163.90")])
        XCTAssertEqual(list.rows.map(\.state), [.caution])
        list = list.next([try snapshot("SOL", at: "165.70")])
        XCTAssertEqual(list.rows.map(\.state), [.caution])
        XCTAssertNil(try label("165.70"))
        list = list.next([try snapshot("SOL", at: "166.80")])
        XCTAssertEqual(list.rows.map(\.state), [.safe])

        list = list.next([try snapshot("SOL", at: "153.60")])
        XCTAssertEqual(list.rows.map(\.state), [.danger])
        list = list.next([try snapshot("SOL", at: "155.02")])
        XCTAssertEqual(list.rows.map(\.state), [.danger])
        XCTAssertEqual(try label("155.02"), "Caution \u{00B7} over half lost")
        list = list.next([try snapshot("SOL", at: "156.20")])
        XCTAssertEqual(list.rows.map(\.state), [.caution])
    }

    func testAddingMarginReadsTheStateFresh() throws {
        let list = HeldPositions().next([try snapshot("DOGE", at: "0.2227")])
        XCTAssertEqual(list.next([try snapshot("DOGE", at: "0.2235")]).rows.map(\.state), [.caution])
        let added = try snapshot("DOGE", at: "0.2235", addingMargin: 1)
        XCTAssertEqual(list.next([added]).rows.map(\.state), [.safe])
    }

    func testFormsChangeOnlyWithTheForm() throws {
        let list = HeldPositions().next([try snapshot("DOGE", at: "0.2227")])
        XCTAssertEqual(list.next([try snapshot("DOGE", at: "0.2228")]).rows.map(\.form), list.rows.map(\.form))
        XCTAssertNotEqual(list.next([try snapshot("DOGE", at: "0.2260")]).rows.map(\.form), list.rows.map(\.form))
        XCTAssertEqual(list.next([]).rows, [])
    }
}
