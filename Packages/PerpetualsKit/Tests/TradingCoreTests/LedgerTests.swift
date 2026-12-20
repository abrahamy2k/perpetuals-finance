import XCTest

@testable import TradingCore

final class LedgerTests: XCTestCase {
    func testWalletListsCashMoves() {
        let rows = DemoAccount().history.compactMap(\.cash)
        XCTAssertEqual(
            rows.map(\.title), ["Opened SOL long", "Opened ETH short", "Margin and result returned", "Add funds"])
        XCTAssertEqual(rows.map(\.value), ["\u{2212}$70.00", "\u{2212}$150.00", "+$134.28", "+$500.00"])
        XCTAssertEqual(rows[2].detail, "XRP-USD 10X")
        XCTAssertEqual(rows[0].note, "From available")
    }

    func testHistoryNotes() {
        let history = DemoAccount().history
        XCTAssertEqual(history.first?.note, "Margin $70.00")
        XCTAssertEqual(history.first { $0.kind == .deposit }?.note, "To available")
    }

    func testSharedSeed() {
        XCTAssertEqual(DemoData.seed, 7)
    }
}
