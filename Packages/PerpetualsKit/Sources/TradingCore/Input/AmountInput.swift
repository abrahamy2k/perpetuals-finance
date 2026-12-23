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
    /// A price takes only the decimals it is shown with: two from $1, four from $0.10 and six under it.
    public let isPrice: Bool

    /// Canonical text: digits with a period as the decimal mark. Empty when nothing is typed.
    public private(set) var text: String = ""
    /// Put there by a chip, by Max or by the screen itself, and not by the person: the first digit replaces it.
    public private(set) var isFilled = false

    public init(maxIntegerDigits: Int = 7, maxFractionDigits: Int = 2) {
        self.maxIntegerDigits = maxIntegerDigits
        self.maxFractionDigits = maxFractionDigits
        isPrice = false
    }

    private init(priceIntegerDigits: Int) {
        maxIntegerDigits = priceIntegerDigits
        maxFractionDigits = 6
        isPrice = true
    }

    /// An empty price.
    public static let price = AmountInput(priceIntegerDigits: 7)

    public var isEmpty: Bool {
        text.isEmpty
    }

    /// The typed amount, or `nil` when nothing is typed.
    public var value: Decimal? {
        guard !text.isEmpty else { return nil }
        return Decimal.exact(text.hasSuffix(".") ? text + "0" : text)
    }

    /// The amount as typed, with a dollar sign and the region's separators: `$0`, `$70.5`,
    /// `$1,950.14` in the United States, `$1.950,14` where the comma is the decimal mark.
    public func display(separators: Separators = .us) -> String {
        guard !text.isEmpty else { return "$0" }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let whole = NumberFormat.grouped(String(parts[0]))
        let us = parts.count > 1 ? "$" + whole + "." + parts[1] : "$" + whole
        return NumberFormat.localise(us, separators)
    }

    /// The amount as typed, in the United States format.
    public var display: String {
        display()
    }

    /// Applies a key. Returns `false` when the key is refused, so the interface can respond. On an amount that was
    /// filled, a digit or a decimal mark starts again and Delete edits what is there.
    @discardableResult
    public mutating func press(_ key: Key) -> Bool {
        if isFilled, key != .delete { text = "" }
        isFilled = false
        return switch key {
        case .digit(let digit): appendDigit(digit)
        case .decimalSeparator: appendSeparator()
        case .delete: deleteLast()
        }
    }

    public mutating func clear() {
        text = ""
        isFilled = false
    }

    /// Puts an amount there on the person's behalf, replacing what was typed.
    public mutating func fill(_ amount: String) {
        clear()
        isFilled = paste(amount)
    }

    /// Replaces the amount with pasted text, read with the region's separators:
    /// `$1,950.14` in the United States, `1.950,14` where the comma is the decimal mark.
    /// Spaces and the dollar sign are ignored. Returns `false` and leaves the amount untouched
    /// when the text is not an amount in that region.
    @discardableResult
    public mutating func paste(_ pasted: String, separators: Separators = .us) -> Bool {
        guard
            let canonical = Self.canonicalText(
                from: pasted,
                separators: separators,
                maxIntegerDigits: maxIntegerDigits,
                maxFractionDigits: maxFractionDigits
            )
        else { return false }
        text = canonical
        isFilled = false
        return true
    }

    // MARK: Keys

    private mutating func appendDigit(_ digit: Int) -> Bool {
        guard (0...9).contains(digit) else { return false }
        if let separator = text.firstIndex(of: ".") {
            let fractionCount = text.distance(from: separator, to: text.endIndex) - 1
            guard fractionCount < maxFractionDigits else { return false }
            let next = text + String(digit)
            if isPrice, fractionCount + 1 > NumberFormat.priceScale(for: Decimal.exact(next)) { return false }
            text = next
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

    /// Canonical text (digits and at most one period) for a pasted amount, or `nil`.
    ///
    /// At most one decimal mark; grouping marks only before it, in groups of three after a
    /// first group of one to three digits that does not start with zero.
    static func canonicalText(
        from pasted: String,
        separators: Separators,
        maxIntegerDigits: Int,
        maxFractionDigits: Int
    ) -> String? {
        let decimal: Character = separators.decimal.first ?? "."
        let grouping: Character? = separators.grouping.first
        let stripped = pasted.filter { !$0.isWhitespace && $0 != "$" }
        let isDigit: (Character) -> Bool = { ("0"..."9").contains($0) }
        guard !stripped.isEmpty,
            stripped.allSatisfy({ isDigit($0) || $0 == decimal || $0 == grouping }),
            stripped.contains(where: isDigit),
            stripped.filter({ $0 == decimal }).count <= 1
        else { return nil }

        let pieces = stripped.split(separator: decimal, omittingEmptySubsequences: false)
        var whole = String(pieces[0])
        let fraction = pieces.count > 1 ? String(pieces[1]) : nil
        if let grouping, let fraction, fraction.contains(grouping) { return nil }
        if let grouping, whole.contains(grouping) {
            let groups = whole.split(separator: grouping, omittingEmptySubsequences: false)
            let first = groups[0]
            guard (1...3).contains(first.count), first.first != "0",
                groups.dropFirst().allSatisfy({ $0.count == 3 })
            else { return nil }
            whole = groups.joined()
        }
        let trimmed = String(whole.drop { $0 == "0" })
        whole = trimmed.isEmpty ? "0" : trimmed
        guard whole.count <= maxIntegerDigits, (fraction?.count ?? 0) <= maxFractionDigits else { return nil }
        return fraction.map { whole + "." + $0 } ?? whole
    }
}
