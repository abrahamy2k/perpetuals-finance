import Foundation
import TradingCore

/// Turns a price into editable text and reads it back.
enum PriceText {
    static func plain(_ price: Decimal) -> String {
        NumberFormat.price(price).replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
    }

    /// Reads a typed price. The keypad types the region's decimal mark, so a comma counts as a period.
    static func decimal(_ text: String) -> Decimal? {
        let price = text.replacingOccurrences(of: ",", with: ".")
        guard price.wholeMatch(of: /[0-9]+(\.[0-9]*)?/) != nil else { return nil }
        return Decimal(string: price, locale: Locale(identifier: "en_US_POSIX"))
    }
}
