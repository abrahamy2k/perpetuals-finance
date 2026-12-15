import Foundation

/// One place that turns numbers into the text the interface shows.
///
/// Rules: a period as the decimal mark, a comma between thousands, the sign before
/// the currency symbol, a true minus sign, and no sign on zero. Output does not
/// depend on the device locale.
public enum NumberFormat {
    public static let minusSign = "\u{2212}"

    // MARK: Dollars

    /// A dollar amount with two decimals: `$1,950.14`, `−$107.69`.
    public static func dollars(_ amount: Decimal) -> String {
        let rounded = amount.rounded(scale: 2)
        let sign = rounded < 0 ? minusSign : ""
        return sign + "$" + fixed(rounded, scale: 2)
    }

    /// A gain or loss with its sign: `+$8.85`, `−$107.69`, `$0.00`.
    public static func signedDollars(_ amount: Decimal) -> String {
        let rounded = amount.rounded(scale: 2)
        return sign(of: rounded) + "$" + fixed(rounded, scale: 2)
    }

    /// A market price. Decimals follow the magnitude so small prices keep their detail:
    /// 1 and above, two decimals; 0.1 to under 1, four; under 0.1, six.
    public static func price(_ price: Decimal) -> String {
        let scale = priceScale(for: price)
        let sign = price.rounded(scale: scale) < 0 ? minusSign : ""
        return sign + "$" + fixed(price, scale: scale)
    }

    /// Decimals for a price of this magnitude. A price whose rounded value reaches the band
    /// above takes that band's decimals, so 0.99999 shows as `$1.00` and not `$1.0000`.
    public static func priceScale(for price: Decimal) -> Int {
        let magnitude = abs(price)
        let tenth = Decimal.exact("0.1")
        var scale = magnitude >= 1 ? 2 : (magnitude >= tenth ? 4 : 6)
        if scale == 6, magnitude.rounded(scale: 6) >= tenth { scale = 4 }
        if scale == 4, magnitude.rounded(scale: 4) >= 1 { scale = 2 }
        return scale
    }

    /// A market statistic shortened with K, M or B and two decimals: `$5.93B`.
    /// Balances and results are never shortened; use `dollars` for those.
    public static func compactDollars(_ amount: Decimal) -> String {
        let magnitude = abs(amount)
        let units: [(divisor: Decimal, suffix: String)] = [
            (1_000, "K"),
            (1_000_000, "M"),
            (1_000_000_000, "B"),
        ]
        guard var index = units.lastIndex(where: { magnitude >= $0.divisor }) else {
            return dollars(amount)
        }
        var scaled = (magnitude / units[index].divisor).rounded(scale: 2)
        // 999,999 rounds to 1000.00K; show it as 1.00M instead.
        if scaled >= 1_000, index + 1 < units.count {
            index += 1
            scaled = (magnitude / units[index].divisor).rounded(scale: 2)
        }
        let sign = amount < 0 ? minusSign : ""
        return sign + "$" + fixed(scaled, scale: 2, grouping: false) + units[index].suffix
    }

    // MARK: Percentages

    /// A change or a return, signed, two decimals: `+12.64%`, `−0.75%`, `0.00%`.
    public static func signedPercent(_ fraction: Decimal) -> String {
        let rounded = (fraction * 100).rounded(scale: 2)
        return sign(of: rounded) + fixed(rounded, scale: 2) + "%"
    }

    /// A distance or a buffer, unsigned, one decimal: `19.5%`.
    public static func distancePercent(_ fraction: Decimal) -> String {
        fixed((fraction * 100).rounded(scale: 1), scale: 1) + "%"
    }

    /// A funding rate, four decimals: `0.0041%`, `−0.0041%`.
    public static func fundingPercent(_ fraction: Decimal) -> String {
        let rounded = (fraction * 100).rounded(scale: 4)
        let sign = rounded < 0 ? minusSign : ""
        return sign + fixed(rounded, scale: 4) + "%"
    }

    // MARK: Other

    /// Leverage as a whole number and a capital X: `5X`.
    public static func leverage(_ leverage: Int) -> String {
        "\(leverage)X"
    }

    /// A quantity of the asset with up to four decimals and its ticker: `1.8716 SOL`.
    public static func quantity(_ quantity: Decimal, asset: String) -> String {
        var text = fixed(quantity, scale: 4)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text + " " + asset
    }

    // MARK: Building blocks

    /// Digits of the absolute value at a fixed number of decimals, with optional thousands separators.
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

    private static func sign(of rounded: Decimal) -> String {
        if rounded > 0 { return "+" }
        if rounded < 0 { return minusSign }
        return ""
    }
}
