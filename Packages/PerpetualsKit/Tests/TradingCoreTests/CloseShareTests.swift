import Foundation
import XCTest

@testable import TradingCore

final class CloseShareTests: XCTestCase {
    /// A part is never called the whole, and something is never called nothing.
    func testShareNeverRoundsToAllOrNothing() {
        let cases: [(String, String)] = [
            ("1", "100%"), ("0.999", "99%"), ("0.995", "99%"), ("0.994", "99%"), ("0.5", "50%"), ("0.2857", "29%"),
            ("0.004", "1%"), ("0.0001", "1%"),
        ]
        for (share, text) in cases { XCTAssertEqual(CloseEstimate.shareText(.exact(share)), text, share) }
        XCTAssertEqual(
            ConfirmationBanner.closedPart(share: .exact("0.997"), returned: 10).text,
            "Closed 99%. $10.00 back to available.")
    }
}
