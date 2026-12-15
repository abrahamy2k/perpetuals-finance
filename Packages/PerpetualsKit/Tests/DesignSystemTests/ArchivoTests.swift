#if canImport(SwiftUI)
import CoreText
import XCTest

@testable import DesignSystem

final class ArchivoTests: XCTestCase {
    private static let weightTag = 0x7767_6874
    private static let widthTag = 0x7764_7468

    override static func setUp() {
        super.setUp()
        Archivo.register()
    }

    func testFontIsRegisteredFromThePackageBundle() {
        let font = CTFontCreateWithName(Archivo.familyName as CFString, 17, nil)
        let family = CTFontCopyFamilyName(font) as String
        XCTAssertEqual(family, "Archivo")
    }

    func testBothAxesAreApplied() throws {
        let font = Archivo.font(size: 15, width: 104, weight: 550, tabularFigures: true)
        let variation = try XCTUnwrap(CTFontCopyVariation(font) as? [Int: Double])
        XCTAssertEqual(variation[Self.weightTag], 550)
        XCTAssertEqual(variation[Self.widthTag], 104)
    }

    func testDisplayStylesStayAtOrBelowTheTypeCeiling() {
        let display: [TextStyleToken] = [.displayAmount, .displayBalance, .displayPrice]
        for token in display {
            XCTAssertLessThanOrEqual(token.size, 64)
            XCTAssertLessThanOrEqual(token.maximumSize, 64)
        }
    }
}
#endif
