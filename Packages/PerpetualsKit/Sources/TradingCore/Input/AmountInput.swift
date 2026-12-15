import Foundation

/// The amount being typed on the keypad, as a small state machine.
///
/// It stores exactly what was typed, so the screen can show `$70`, `$70.` and `$70.5`
/// as different states, and it refuses keys that would produce an invalid amount.
public struct AmountInput: Hashable, Sendable {
    public enum Key: Hashable, Sendable {
        case digit(Int)
        case decimalSeparator
        case delete
    }

    public let maxIntegerDigits: Int
    public let maxFractionDigits: Int

    /// Canonical text: digits with a period as the decimal mark. Empty when nothing is typed.
    public private(set) var text: String = ""

    public init(maxIntegerDigits: Int = 7, maxFractionDigits: Int = 2) {
        self.maxIntegerDigits = maxIntegerDigits
        self.maxFractionDigits = maxFractionDigits
    }

    public var isEmpty: Bool {
        text.isEmpty
    }

    /// The typed amount, or `nil` when nothing is typed.
    public var value: Decimal? {
        guard !text.isEmpty else { return nil }
        return Decimal.exact(text.hasSuffix(".") ? text + "0" : text)
    }

    /// The amount as typed, with a dollar sign and thousands separators: `$0`, `$70.5`, `$1,950.14`.
    public var display: String {
        guard !text.isEmpty else { return "$0" }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let whole = NumberFormat.grouped(String(parts[0]))
        return parts.count > 1 ? "$" + whole + "." + parts[1] : "$" + whole
    }

    /// Applies a key. Returns `false` when the key is refused, so the interface can respond.
    @discardableResult
    public mutating func press(_ key: Key) -> Bool {
        switch key {
        case .digit(let digit): appendDigit(digit)
        case .decimalSeparator: appendSeparator()
        case .delete: deleteLast()
        }
    }

    public mutating func clear() {
        text = ""
    }

    /// Replaces the amount with pasted text such as `$1,950.14`, `70,5` or `1 950`.
    /// Returns `false` and leaves the amount untouched when the text is not a valid amount.
    @discardableResult
    public mutating func paste(_ pasted: String) -> Bool {
        guard let canonical = Self.canonicalText(from: pasted) else { return false }
        let parts = canonical.split(separator: ".", omittingEmptySubsequences: false)
        guard parts[0].count <= maxIntegerDigits else { return false }
        if parts.count > 1, parts[1].count > maxFractionDigits { return false }
        text = canonical
        return true
    }

    // MARK: Keys

    private mutating func appendDigit(_ digit: Int) -> Bool {
        guard (0...9).contains(digit) else { return false }
        if let separator = text.firstIndex(of: ".") {
            let fractionCount = text.distance(from: separator, to: text.endIndex) - 1
            guard fractionCount < maxFractionDigits else { return false }
            text.append(String(digit))
            return true
        }
        if text == "0" {
            guard digit != 0 else { return false }
            text = String(digit)
            return true
        }
        guard text.count < maxIntegerDigits else { return false }
        text.append(String(digit))
        return true
    }

    private mutating func appendSeparator() -> Bool {
        guard maxFractionDigits > 0, !text.contains(".") else { return false }
        text = text.isEmpty ? "0." : text + "."
        return true
    }

    private mutating func deleteLast() -> Bool {
        guard !text.isEmpty else { return false }
        text.removeLast()
        return true
    }

    // MARK: Paste

    /// Reduces pasted text to digits and one period, or returns `nil` when it cannot be read as an amount.
    ///
    /// A period is always the decimal mark, as in the app's own format. A comma is the decimal
    /// mark too (`70,5`), except where it can only be a thousands separator: when a period also
    /// appears after it (`1,950.14`), when it repeats (`1,950,000`), or when it is followed by
    /// exactly three digits and preceded by one to three (`1,950`).
    static func canonicalText(from pasted: String) -> String? {
        let allowed = Set("0123456789.,")
        let stripped = pasted.filter { !$0.isWhitespace && $0 != "$" }
        guard !stripped.isEmpty, stripped.allSatisfy(allowed.contains), stripped.contains(where: \.isNumber) else {
            return nil
        }

        let periods = stripped.filter { $0 == "." }.count
        let commas = stripped.filter { $0 == "," }.count
        guard periods <= 1 else { return nil }

        var decimalMark: Character?
        if periods == 1 {
            guard let period = stripped.firstIndex(of: "."), !stripped[period...].contains(",") else { return nil }
            decimalMark = "."
        } else if commas == 1, let comma = stripped.firstIndex(of: ",") {
            let before = stripped[..<comma]
            let digitsAfter = stripped.distance(from: comma, to: stripped.endIndex) - 1
            let isThousands = digitsAfter == 3 && (1...3).contains(before.count) && before.first != "0"
            decimalMark = isThousands ? nil : ","
        }

        var whole = ""
        var fraction = ""
        var inFraction = false
        for character in stripped {
            if character == decimalMark {
                inFraction = true
            } else if character.isNumber {
                if inFraction { fraction.append(character) } else { whole.append(character) }
            }
        }

        let trimmed = String(whole.drop(while: { $0 == "0" }))
        whole = trimmed.isEmpty ? "0" : trimmed
        return decimalMark == nil ? whole : whole + "." + fraction
    }
}
