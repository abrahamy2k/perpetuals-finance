import XCTest

@testable import TradingCore

final class PressResponseTests: XCTestCase {
    /// 3 points on each side where there is room, 94% at the least where there is not.
    func testGivesWayByADistance() {
        XCTAssertEqual(PressResponse.scale(longestSide: 370), 1 - 6.0 / 370, accuracy: 1e-9)
        XCTAssertEqual(PressResponse.scale(longestSide: 100), 0.94, accuracy: 1e-9)
        XCTAssertEqual(PressResponse.scale(longestSide: 44), 0.94)
        XCTAssertEqual(PressResponse.scale(longestSide: 0), 1)
    }

    func testAQuickTapGetsItsWholeWayIn() {
        XCTAssertEqual(PressResponse.wait(afterPressOf: 30), 70)
        XCTAssertEqual(PressResponse.wait(afterPressOf: 400), 0)
    }
}
