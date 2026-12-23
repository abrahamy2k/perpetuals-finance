import Foundation
import XCTest

@testable import TradingCore

/// Drives the core from the test vectors shared with the TypeScript core.
///
/// The vectors are generated from the product specification by the script that verifies
/// every figure in it, so neither core can drift from the spec unnoticed. The file is
/// copied into this package by `scripts/sync-vectors.sh`; `testCopyMatchesTheSharedFile`
/// fails when the copy is stale and the shared file sits next to this repository.
final class SharedVectorsTests: XCTestCase {
    private func run(_ section: (VectorRunner) -> Void) throws {
        section(try VectorRunner(asserting: true))
    }

    func testFileIsVersion2() throws {
        let vectors = try VectorRunner(asserting: true).vectors
        XCTAssertEqual(vectors["schema"].string, "perpetuals-finance/test-vectors")
        XCTAssertEqual(vectors["version"].int, 2)
    }

    func testCopyMatchesTheSharedFile() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // TradingCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // PerpetualsKit
            .deletingLastPathComponent()  // Packages
            .deletingLastPathComponent()  // repository root
        let shared = repository.deletingLastPathComponent().appendingPathComponent("shared/test-vectors.json")
        guard FileManager.default.fileExists(atPath: shared.path) else {
            throw XCTSkip("The shared vectors are not next to this repository")
        }
        let copy = try VectorRunner(asserting: true).vectors
        let original = try JSONDecoder().decode(JSON.self, from: Data(contentsOf: shared))
        XCTAssertEqual(copy, original, "Run scripts/sync-vectors.sh to refresh the copy")
    }

    func testFormat() throws {
        try run { $0.runFormat() }
    }

    func testMath() throws {
        try run { $0.runMath() }
    }

    func testRisk() throws {
        try run { $0.runRisk() }
    }

    func testPositions() throws {
        try run { $0.runPositions() }
    }

    func testAccount() throws {
        try run { $0.runAccount() }
    }

    func testAddMarginChips() throws {
        try run { $0.runAddMarginChips() }
    }

    func testReserve() throws {
        try run { $0.runReserve() }
    }

    func testCopy() throws {
        try run { $0.runCopy() }
    }

    func testDemoAccount() throws {
        try run { $0.runDemoAccount() }
    }

    /// The Home rewards: which fills pay, which do not, once per card.
    func testRewards() throws {
        try run { $0.runRewards() }
    }

    func testTicket() throws {
        try run { $0.runTicket() }
        try run { $0.runLimitStart() }
    }

    func testLimitFee() throws {
        try run { $0.runLimitFee() }
    }

    func testAutoCloseDrag() throws {
        try run { $0.runAutoCloseDrag() }
    }

    func testClose() throws {
        try run { $0.runClose() }
    }

    func testAddMargin() throws {
        try run { $0.runAddMargin() }
    }

    func testAutoClose() throws {
        try run { $0.runAutoClose() }
    }

    func testPriceMoved() throws {
        try run { $0.runPriceMoved() }
    }

    func testOrderFlow() throws {
        try run { $0.runOrderFlow() }
    }

    func testAmountInput() throws {
        try run { $0.runAmountInput() }
    }

    /// Chip order, the Add margin preview, activity order and ownership, Auto close on the margin now,
    /// and the count aware and margin added copy.
    func testAddMarginPreviewAndActivity() throws {
        try run { $0.runAddMarginPreviewAndActivity() }
    }

    /// Pending writes, away events, Home delayed, the ticket side and the meter style.
    func testPendingAndAway() throws {
        try run { $0.runPendingAndAway() }
    }

    /// The cash ledger, history results, the position chart's scale and the context panel.
    func testLedgerAndChart() throws {
        try run { $0.runLedgerAndChart() }
    }

    func testFeed() throws {
        try run { $0.runFeed() }
    }

    func testLive() throws {
        try run { $0.runLive() }
    }

    /// The example positions, placed around a price under the venue's rules.
    func testLiveSeed() throws {
        try run { $0.runLiveSeed() }
    }

    /// Where the states start under each of the venue's maximums, and Add margin on them.
    func testVenueStates() throws {
        try run { $0.runVenueStates() }
    }

    func testOrderIsSentWithTheSlippageLimit() throws {
        let runner = try VectorRunner(asserting: true)
        let flow = OrderFlow()
        let reviewing = flow.reduce(.editing, .review(runner.flowPreview(kind: .market, price: "187.01")))
        guard case .submitting(_, let limit) = flow.reduce(reviewing, .confirm) else {
            return XCTFail("Expected the order to be submitting")
        }
        let long = runner.vectors["math"]["slippageLimit"].array.first { $0["direction"].string == "long" }
        XCTAssertEqual(limit.rounded(scale: 8), runner.decimal(long?["expected"] ?? .null).rounded(scale: 8))
    }

    /// Every case in the file is run and compares at least one value, and the number of cases matches the file's count.
    /// The pass asserts as it goes, so a section that is run but has no asserting test of its own still fails here
    /// on any mismatch: no section can be covered without being asserted.
    func testEveryVectorIsCovered() throws {
        let runner = try VectorRunner(asserting: true)
        runner.runAll()
        let ids = runner.vectors.vectorIds
        XCTAssertEqual(ids.count, runner.vectors["count"].int)
        XCTAssertEqual(Set(ids).count, ids.count, "Vector ids must be unique")
        XCTAssertEqual(ids.filter { !runner.visited.contains($0) }, [])
        XCTAssertEqual(
            ids.filter { !runner.compared.contains($0) }, [], "Every case must compare a value, not only be visited")
        XCTAssertEqual(runner.visited.subtracting(ids).sorted(), [])
    }
}
