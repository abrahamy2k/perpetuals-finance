#if canImport(SwiftUI)
import SwiftUI
import XCTest

@testable import DesignSystem

/// Abraham's lock: Safe and Caution have no hue (white 64%); only Danger has colour, heat/500.
final class RiskTokenTests: XCTestCase {
    private func components(_ color: Color) -> [Float] {
        let resolved = color.resolve(in: EnvironmentValues())
        return [resolved.red, resolved.green, resolved.blue, resolved.opacity].map { ($0 * 1000).rounded() / 1000 }
    }

    func testSafeAndCautionAreWhiteAt64Percent() {
        XCTAssertEqual(components(.riskSafe), [1, 1, 1, 0.64])
        XCTAssertEqual(components(.riskCaution), [1, 1, 1, 0.64])
    }

    func testDangerIsHeat500() {
        XCTAssertEqual(components(.riskDanger), components(Color(.sRGB, red: 1, green: 106 / 255, blue: 43 / 255)))
    }

    func testTrackAndTick() {
        XCTAssertEqual(components(.riskTrack), [1, 1, 1, 0.14])
        XCTAssertEqual(components(.riskTick), [1, 1, 1, 0.64])
    }
}
#endif
