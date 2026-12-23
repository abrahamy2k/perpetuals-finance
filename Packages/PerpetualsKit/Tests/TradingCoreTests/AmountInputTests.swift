import Foundation
import XCTest

@testable import TradingCore

final class AmountInputTests: XCTestCase {
    private func typed(_ keys: String) -> AmountInput {
        var input = AmountInput()
        for character in keys {
            switch character {
            case ".": input.press(.decimalSeparator)
            case "<": input.press(.delete)
            default: input.press(.digit(character.wholeNumberValue ?? -1))
            }
        }
        return input
    }

    func testStartsEmpty() {
        let input = AmountInput()
        XCTAssertTrue(input.isEmpty)
        XCTAssertNil(input.value)
        XCTAssertEqual(input.display, "$0")
    }

    func testTypingShowsExactlyWhatWasTyped() {
        XCTAssertEqual(typed("7").display, "$7")
        XCTAssertEqual(typed("70").display, "$70")
        XCTAssertEqual(typed("70.").display, "$70.")
        XCTAssertEqual(typed("70.5").display, "$70.5")
        XCTAssertEqual(typed("70.50").display, "$70.50")
        XCTAssertEqual(typed("1950.14").display, "$1,950.14")
        XCTAssertEqual(typed("70.5").value, .exact("70.5"))
        XCTAssertEqual(typed("70.").value, 70)
    }

    func testLeadingZeros() {
        XCTAssertEqual(typed("0").display, "$0")
        XCTAssertEqual(typed("00").text, "0")
        XCTAssertEqual(typed("07").text, "7")
        XCTAssertEqual(typed(".5").text, "0.5")
        XCTAssertEqual(typed("0.05").value, .exact("0.05"))
    }

    func testRefusedKeys() {
        var input = typed("70.55")
        XCTAssertFalse(input.press(.digit(1)), "A third decimal is refused")
        XCTAssertFalse(input.press(.decimalSeparator), "A second separator is refused")
        XCTAssertEqual(input.text, "70.55")

        var whole = typed("1234567")
        XCTAssertFalse(whole.press(.digit(8)), "An eighth whole digit is refused")
        XCTAssertTrue(whole.press(.decimalSeparator))
        XCTAssertTrue(whole.press(.digit(8)))
        XCTAssertEqual(whole.display, "$1,234,567.8")

        var empty = AmountInput()
        XCTAssertFalse(empty.press(.delete))
        XCTAssertFalse(empty.press(.digit(12)))
        var zero = typed("0")
        XCTAssertFalse(zero.press(.digit(0)))
    }

    func testDelete() {
        XCTAssertEqual(typed("70.5<").text, "70.")
        XCTAssertEqual(typed("70.5<<").text, "70")
        XCTAssertEqual(typed("7<").text, "")
        XCTAssertNil(typed("7<").value)
        var input = typed("70")
        input.clear()
        XCTAssertTrue(input.isEmpty)
    }

    func testPasteInTheAppFormat() {
        var input = AmountInput()
        XCTAssertTrue(input.paste("$1,950.14"))
        XCTAssertEqual(input.value, .exact("1950.14"))
        XCTAssertEqual(input.display, "$1,950.14")
        XCTAssertTrue(input.paste("70"))
        XCTAssertEqual(input.text, "70")
        XCTAssertTrue(input.paste(" 1,950 "))
        XCTAssertEqual(input.value, 1950)
        XCTAssertTrue(input.paste("1,234,567"))
        XCTAssertEqual(input.value, 1_234_567)
        XCTAssertTrue(input.paste("0070.5"))
        XCTAssertEqual(input.text, "70.5")
    }

    /// Pasted text is read with the region's marks, never guessed.
    func testPasteReadsTheRegionsSeparators() {
        let commaDecimal = Separators(decimal: ",", grouping: ".")
        var input = AmountInput()
        XCTAssertFalse(input.paste("70,5"), "In the United States a comma only groups thousands")
        XCTAssertTrue(input.paste("70,5", separators: commaDecimal))
        XCTAssertEqual(input.value, .exact("70.5"))
        XCTAssertTrue(input.paste("1.950,14", separators: commaDecimal))
        XCTAssertEqual(input.value, .exact("1950.14"))
        XCTAssertEqual(input.display(separators: commaDecimal), "$1.950,14")
        XCTAssertFalse(input.paste("1,950.14", separators: commaDecimal))
    }

    /// A price takes the decimals it is shown with, so the line that repeats it says the same.
    func testAPriceTakesTheDecimalsItIsShownWith() {
        func typed(_ keys: String) -> String {
            var input = AmountInput.price
            for key in keys {
                input.press(key == "." ? .decimalSeparator : .digit(key.wholeNumberValue ?? 0))
            }
            return input.text
        }
        XCTAssertEqual(typed("57.123456"), "57.12")
        XCTAssertEqual(typed("0.234567"), "0.2345")
        XCTAssertEqual(typed("0.0453589"), "0.045358")
        for keys in ["57.123456", "0.234567", "0.0453589", "1.999", "0.99999"] {
            XCTAssertEqual(NumberFormat.price(.exact(typed(keys))), "$" + typed(keys), keys)
        }
        var pasted = AmountInput.price
        XCTAssertTrue(pasted.paste("$0.045358"))
    }

    /// A chip, Max or the sheet itself put it there: the first digit starts again, Delete edits it.
    func testAFilledAmountIsReplacedByTheFirstDigit() {
        func after(_ keys: [AmountInput.Key]) -> String {
            var input = AmountInput()
            input.press(.digit(9))
            input.fill("$1,949.14")
            for key in keys { input.press(key) }
            return input.text
        }
        XCTAssertEqual(after([]), "1949.14")
        XCTAssertEqual(after([.digit(2)]), "2")
        XCTAssertEqual(after([.digit(2), .digit(5)]), "25")
        XCTAssertEqual(after([.decimalSeparator, .digit(5)]), "0.5")
        XCTAssertEqual(after([.delete]), "1949.1")
        XCTAssertEqual(after([.delete, .digit(2)]), "1949.12", "Once edited it is the person's")
        var typed = AmountInput()
        typed.fill("27")
        typed.clear()
        XCTAssertFalse(typed.isFilled)
        typed.paste("30")
        typed.press(.digit(1))
        XCTAssertEqual(typed.text, "301", "What was pasted was put there by the person")
    }

    func testPasteRefusesWhatItCannotRead() {
        var input = typed("70")
        let unreadable = [
            "", "abc", "70 USD", "-70", "1.2.3", "1.950,14", "70.125", "0,950", "1,95", "12345678", ".", "$",
        ]
        for pasted in unreadable {
            XCTAssertFalse(input.paste(pasted), "\(pasted) should be refused")
            XCTAssertEqual(input.text, "70", "A refused paste leaves the amount untouched")
        }
    }
}
