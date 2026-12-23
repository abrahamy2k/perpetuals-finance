import Foundation

/// The decimal mark and the thousands separator of a region.
public struct Separators: Hashable, Codable, Sendable {
    public let decimal: String
    public let grouping: String

    public init(decimal: String, grouping: String) {
        self.decimal = decimal
        self.grouping = grouping
    }

    /// United States: `1,950.14`.
    public static let us = Separators(decimal: ".", grouping: ",")

    /// The separators of a locale, for example the device region.
    public init(locale: Locale) {
        self.init(decimal: locale.decimalSeparator ?? ".", grouping: locale.groupingSeparator ?? ",")
    }
}

/// One place that turns numbers into the text the interface shows.
///
/// Money and prices round half up. Two figures round toward danger instead: the
/// liquidation price rounds toward the mark, and distance and buffer round down, so a
/// rounded figure never reads safer than the exact one. The sign comes before the
/// currency symbol, the minus is a true minus sign and zero has no sign. Separators
/// follow the region passed in (United States by default); the currency is always
/// dollars with the $ symbol.
public enum NumberFormat {
    public static let minusSign = "\u{2212}"

    // MARK: Dollars

    /// A dollar amount with two decimals: `$1,950.14`, `−$107.69`.
    public static func dollars(_ amount: Decimal, separators: Separators = .us) -> String {
        let rounded = amount.rounded(scale: 2)
        return localise(minus(rounded) + "$" + fixed(rounded, scale: 2), separators)
    }

    /// A gain or loss with its sign: `+$8.85`, `−$107.69`, `$0.00`.
    public static func signedDollars(_ amount: Decimal, separators: Separators = .us) -> String {
        let rounded = amount.rounded(scale: 2)
        return localise(sign(of: rounded) + "$" + fixed(rounded, scale: 2), separators)
    }

    /// A market statistic shortened with K, M, B or T and two decimals: `$5.93B`, `−$42.50M`.
    /// Balances and results are never shortened; use `dollars` for those.
    ///
    /// The unit is chosen from the value after rounding: 999.995 reads `$1.00K` and 999,999 reads `$1.00M`.
    public static func compactDollars(_ amount: Decimal, separators: Separators = .us) -> String {
        let magnitude = abs(amount)
        let units: [(divisor: Decimal, suffix: String)] = [
            (1_000, "K"),
            (1_000_000, "M"),
            (1_000_000_000, "B"),
            (1_000_000_000_000, "T"),
        ]
        var index = units.lastIndex { magnitude >= $0.divisor }
        if index == nil, magnitude.rounded(scale: 2) >= units[0].divisor { index = 0 }
        guard var index else {
            return dollars(amount, separators: separators)
        }
        var scaled = (magnitude / units[index].divisor).rounded(scale: 2)
        if scaled >= 1_000, index + 1 < units.count {
            index += 1
            scaled = (magnitude / units[index].divisor).rounded(scale: 2)
        }
        let sign = amount < 0 ? minusSign : ""
        return localise(sign + "$" + fixed(scaled, scale: 2, grouping: false) + units[index].suffix, separators)
    }

    // MARK: Prices

    /// A market price. Decimals follow the magnitude so small prices keep their detail:
    /// 1 and above, two decimals; 0.1 to under 1, four; under 0.1, six.
    public static func price(_ price: Decimal, separators: Separators = .us) -> String {
        let rounded = price.rounded(scale: priceScale(for: price))
        return localise(priceText(rounded, scale: priceScale(for: price)), separators)
    }

    /// A liquidation price, rounded toward the mark at display precision: up for a long,
    /// down for a short. `146.832` reads `$146.84` on a long; `4,207.5375` reads `$4,207.53` on a short.
    /// The band comes from the value rounded that way: `0.99994` reads `$1.00` on a long and
    /// `0.99996` reads `$0.9999` on a short. A long at 1X cannot be liquidated: `None`.
    public static func liquidationPrice(
        _ price: Decimal,
        direction: Direction,
        separators: Separators = .us
    ) -> String {
        guard price > 0 else { return "None" }
        let toward: Decimal.RoundingDirection = direction == .long ? .up : .down
        let scale = priceScale(for: price) { $0.rounded(scale: $1, toward: toward) }
        let rounded = price.rounded(scale: scale, toward: toward)
        return localise(priceText(rounded, scale: scale), separators)
    }

    /// `Liquidation at $150.55`; nothing when there is no such price.
    public static func liquidationLine(_ price: Decimal, direction: Direction) -> String? {
        price > 0 ? "Liquidation at " + liquidationPrice(price, direction: direction) : nil
    }

    /// Decimals for a price of this magnitude: 1 and above, two; 0.1 to under 1, four; under 0.1, six.
    /// The band is chosen from the value after rounding, never from the raw value, so 0.99999
    /// shows as `$1.00` and not `$1.0000`.
    public static func priceScale(for price: Decimal) -> Int {
        priceScale(for: price) { $0.rounded(scale: $1) }
    }

    /// The band of a price after it is rounded with `round` at that band's decimals.
    static func priceScale(for price: Decimal, rounding round: (Decimal, Int) -> Decimal) -> Int {
        let magnitude = abs(price)
        let tenth = Decimal.exact("0.1")
        var scale = magnitude >= 1 ? 2 : (magnitude >= tenth ? 4 : 6)
        if scale == 6, abs(round(price, 6)) >= tenth { scale = 4 }
        if scale == 4, abs(round(price, 4)) >= 1 { scale = 2 }
        return scale
    }

    // MARK: Percentages

    /// A change or a return, signed, two decimals: `+12.64%`, `−0.75%`, `0.00%`.
    public static func signedPercent(_ fraction: Decimal, separators: Separators = .us) -> String {
        let rounded = (fraction * 100).rounded(scale: 2)
        return localise(sign(of: rounded) + fixed(rounded, scale: 2, grouping: false) + "%", separators)
    }

    /// An unsigned percentage with two decimals, as in a price move: `0.18%`.
    public static func percent(_ fraction: Decimal, separators: Separators = .us) -> String {
        localise(fixed((fraction * 100).rounded(scale: 2), scale: 2, grouping: false) + "%", separators)
    }

    /// Distance to liquidation or buffer, rounded down: one decimal from 1%, two under 1%.
    /// `0.21482` reads `21.4%`; at 80X `0.0075` reads `0.75%`, never `0.8%`.
    public static func riskPercent(_ fraction: Decimal, separators: Separators = .us) -> String {
        let value = fraction * 100
        let scale = value >= 1 ? 1 : 2
        let rounded = value.rounded(scale: scale, toward: .down)
        return localise(minus(rounded) + fixed(rounded, scale: scale, grouping: false) + "%", separators)
    }

    /// Buffer left: a full buffer reads `100%`; anything else follows `riskPercent`.
    public static func bufferPercent(_ fraction: Decimal, separators: Separators = .us) -> String {
        fraction == 1 ? "100%" : riskPercent(fraction, separators: separators)
    }

    /// The distance to liquidation: `19.5%`, and `100%` only for a long with no liquidation price.
    public static func distancePercent(_ fraction: Decimal, liquidation: Decimal) -> String {
        liquidation > 0 ? riskPercent(fraction) : "100%"
    }

    /// A funding rate, four decimals: `0.0041%`, `−0.0041%`.
    public static func fundingPercent(_ fraction: Decimal, separators: Separators = .us) -> String {
        let rounded = (fraction * 100).rounded(scale: 4)
        return localise(minus(rounded) + fixed(rounded, scale: 4, grouping: false) + "%", separators)
    }

    /// Position of the meter marker as a percentage of the track, one decimal: `97.5%`.
    public static func meterMarker(_ fraction: Decimal, separators: Separators = .us) -> String {
        localise(fixed((fraction * 100).rounded(scale: 1), scale: 1, grouping: false) + "%", separators)
    }

    // MARK: Other

    /// Leverage chosen at open, a whole number and a capital X: `5X`.
    public static func leverage(_ leverage: Int) -> String {
        "\(leverage)X"
    }

    /// Effective leverage after margin is added, up to one decimal: `8X`, `7.5X`.
    public static func effectiveLeverage(_ leverage: Decimal, separators: Separators = .us) -> String {
        var text = fixed(leverage.rounded(scale: 1), scale: 1, grouping: false)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return localise(minus(leverage.rounded(scale: 1)) + text + "X", separators)
    }

    /// A quantity of the asset with up to four decimals and its ticker: `1.8716 SOL`.
    public static func quantity(_ quantity: Decimal, asset: String, separators: Separators = .us) -> String {
        var text = fixed(quantity, scale: 4)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return localise(text, separators) + " " + asset
    }

    // MARK: Building blocks

    /// Replaces the United States marks in formatted text with the region's: `$1,950.14` becomes `$1.950,14`.
    public static func localise(_ text: String, _ separators: Separators) -> String {
        guard separators != .us else { return text }
        var result = ""
        for character in text {
            switch character {
            case ",": result += separators.grouping
            case ".": result += separators.decimal
            default: result.append(character)
            }
        }
        return result
    }

    /// Digits of the absolute value at a fixed number of decimals, with optional thousands separators.
    /// Digits and a period, no grouping and no sign, as a keypad field holds them: `187.01`.
    public static func fixedPlain(_ value: Decimal, scale: Int) -> String {
        fixed(abs(value), scale: scale, grouping: false)
    }

    static func fixed(_ value: Decimal, scale: Int, grouping: Bool = true) -> String {
        let rounded = abs(value).rounded(scale: scale)
        let parts = "\(rounded)".split(separator: ".", omittingEmptySubsequences: false)
        let whole = String(parts.first ?? "0")
        var fraction = parts.count > 1 ? String(parts[1]) : ""
        if fraction.count < scale {
            fraction += String(repeating: "0", count: scale - fraction.count)
        }
        let integerPart = grouping ? grouped(whole) : whole
        return scale > 0 ? integerPart + "." + fraction : integerPart
    }

    static func grouped(_ digits: String) -> String {
        var result = ""
        for (offset, character) in digits.reversed().enumerated() {
            if offset > 0, offset.isMultiple(of: 3) { result.append(",") }
            result.append(character)
        }
        return String(result.reversed())
    }

    private static func priceText(_ rounded: Decimal, scale: Int) -> String {
        minus(rounded) + "$" + fixed(rounded, scale: scale)
    }

    private static func minus(_ rounded: Decimal) -> String {
        rounded < 0 ? minusSign : ""
    }

    private static func sign(of rounded: Decimal) -> String {
        if rounded > 0 { return "+" }
        if rounded < 0 { return minusSign }
        return ""
    }
}
