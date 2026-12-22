#if canImport(SwiftUI)
import SwiftUI
import XCTest

@testable import DesignSystem

/// The letters under the keypad digits: white 85%, 10 pt with 1.5 pt of tracking.
final class KeypadTokenTests: XCTestCase {
    func testLetters() {
        let letters = Color.keypadLetters.resolve(in: EnvironmentValues())
        XCTAssertEqual(letters.red, 1, accuracy: 0.001)
        XCTAssertEqual(letters.opacity, 0.85, accuracy: 0.001)
        let token = TextStyleToken.keypadLetters
        XCTAssertEqual(token.size * token.trackingPercent / 100, 1.5, accuracy: 0.001)
    }
}
#endif
