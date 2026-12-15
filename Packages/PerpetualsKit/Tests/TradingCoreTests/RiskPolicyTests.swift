import Foundation
import XCTest

@testable import TradingCore

final class RiskPolicyTests: XCTestCase {
    private func reading(distance: String = "1", buffer: String = "1") -> RiskReading {
        RiskReading(distanceToLiquidation: .exact(distance), bufferLeft: .exact(buffer))
    }

    func testDistancePolicyBoundaries() {
        let policy = RiskPolicy.distanceToLiquidation
        XCTAssertEqual(policy.level(for: reading(distance: "0.1001")), .safe)
        XCTAssertEqual(policy.level(for: reading(distance: "0.10")), .caution)
        XCTAssertEqual(policy.level(for: reading(distance: "0.03")), .caution)
        XCTAssertEqual(policy.level(for: reading(distance: "0.0299")), .danger)
    }

    func testBufferPolicyBoundaries() {
        let policy = RiskPolicy.bufferLeft
        XCTAssertEqual(policy.level(for: reading(buffer: "0.501")), .safe)
        XCTAssertEqual(policy.level(for: reading(buffer: "0.50")), .caution)
        XCTAssertEqual(policy.level(for: reading(buffer: "0.20")), .caution)
        XCTAssertEqual(policy.level(for: reading(buffer: "0.199")), .danger)
    }

    func testPoliciesReadDifferentMeasures() {
        let fresh80x = reading(distance: "0.0075", buffer: "1")
        XCTAssertEqual(RiskPolicy.distanceToLiquidation.level(for: fresh80x), .danger)
        XCTAssertEqual(RiskPolicy.bufferLeft.level(for: fresh80x), .safe)
    }

    func testCustomThresholds() {
        let policy = RiskPolicy(
            measure: .distanceToLiquidation, cautionAtOrBelow: .exact("0.2"), dangerBelow: .exact("0.05")
        )
        XCTAssertEqual(policy.level(for: reading(distance: "0.15")), .caution)
        XCTAssertEqual(policy.level(for: reading(distance: "0.04")), .danger)
    }

    func testLevelsAreOrderedBySeverity() {
        XCTAssertLessThan(RiskLevel.safe, .caution)
        XCTAssertLessThan(RiskLevel.caution, .danger)
    }
}
