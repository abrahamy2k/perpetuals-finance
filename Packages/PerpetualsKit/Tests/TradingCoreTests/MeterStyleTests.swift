import XCTest

@testable import TradingCore

/// The figure's 240 ms step animates the Archivo axes themselves (design-system.md §18.1).
final class MeterStyleTests: XCTestCase {
    func testAxesInterpolateTogether() {
        let start = MeterStyle.interpolated(from: .safe, to: .danger, fraction: 0)
        XCTAssertEqual(start.width, 125)
        XCTAssertEqual(start.weight, 400)
        let half = MeterStyle.interpolated(from: .safe, to: .danger, fraction: 0.5)
        XCTAssertEqual(half.width, 106.5, accuracy: 1e-9)
        XCTAssertEqual(half.weight, 540, accuracy: 1e-9)
        let end = MeterStyle.interpolated(from: .safe, to: .danger, fraction: 1)
        XCTAssertEqual(end.width, 88)
        XCTAssertEqual(end.weight, 680)
        let caution = MeterStyle.interpolated(from: .caution, to: .safe, fraction: 1.4)
        XCTAssertEqual(caution.width, 125)
    }

    func testStepCurveIsWebsEaseOutQuart() {
        XCTAssertEqual(MeterStyle.easedFraction(0), 0, accuracy: 1e-6)
        XCTAssertEqual(MeterStyle.easedFraction(1), 1, accuracy: 1e-6)
        // Ease out: most of the change lands early. cubic-bezier(0.165, 0.84, 0.44, 1) at half time is about 0.93.
        let half = MeterStyle.easedFraction(0.5)
        XCTAssertGreaterThan(half, 0.9)
        XCTAssertLessThan(half, 0.96)
        // 60 ms into the 240 ms step, Safe to Caution: the width is already most of the way.
        let early = MeterStyle.interpolated(from: .safe, to: .caution, fraction: MeterStyle.easedFraction(0.25))
        XCTAssertLessThan(early.width, 115)
        XCTAssertGreaterThan(early.width, 106)
    }
}
