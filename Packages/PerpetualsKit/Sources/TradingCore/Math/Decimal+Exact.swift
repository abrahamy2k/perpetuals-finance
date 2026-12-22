import Foundation

extension Decimal {
    /// Creates a decimal from its exact base ten text, for example `.exact("187.01")`.
    ///
    /// Money never goes through a floating point literal: `187.01` as a `Double`
    /// is not exactly 187.01, and the error would reach the screen.
    public static func exact(_ text: String) -> Decimal {
        guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
            preconditionFailure("Not a decimal number: \(text)")
        }
        return value
    }

    /// The value to 20 decimals, halves up. A third or a sixth is stored cut at its last digit, so a figure that is
    /// exactly 20% can be held as 19.999…, and rounding that down would show 19.9%. Settled first, a value that is
    /// exactly on a step reads as that step. No price, share or dollar here means anything past 20 decimals.
    public static func settled(_ value: Decimal) -> Decimal {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, 20, .plain)
        return result
    }

    /// Rounds to a number of decimal places. Halves round away from zero.
    public func rounded(scale: Int) -> Decimal {
        var value = Self.settled(self)
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }

    /// The direction a value rounds in when it must never read better than it is.
    public enum RoundingDirection: Sendable {
        /// Toward positive infinity.
        case up
        /// Toward negative infinity.
        case down
    }

    /// Rounds toward positive or negative infinity at a number of decimal places.
    ///
    /// The result is corrected by one unit of the last place if needed, so it does not
    /// depend on how a platform treats negative values in `NSDecimalRound`.
    public func rounded(scale: Int, toward direction: RoundingDirection) -> Decimal {
        let settled = Self.settled(self)
        var value = settled
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, direction == .up ? .up : .down)
        let unit = Decimal(sign: .plus, exponent: -scale, significand: 1)
        switch direction {
        case .up:
            while result < settled { result += unit }
            while result - unit >= settled { result -= unit }
        case .down:
            while result > settled { result -= unit }
            while result + unit <= settled { result += unit }
        }
        return result
    }

    /// The value rounded to cents, the unit every balance and result is settled in.
    public var cents: Decimal {
        rounded(scale: 2)
    }
}
