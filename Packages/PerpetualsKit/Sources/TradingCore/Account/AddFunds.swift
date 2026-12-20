import Foundation

/// Add funds (W2): simulated USDC credited instantly. Available can reach $10,000.00.
public enum AddFunds {
    public static let cap: Decimal = 10_000
    public static let presets: [Decimal] = [100, 500, 1_000]

    public enum State: Hashable, Sendable {
        case empty
        case valid(availableAfter: Decimal)
        /// Above the cap; carries the most that can still be added.
        case limitReached(maximum: Decimal)
    }

    public static func evaluate(_ amount: Decimal?, available: Decimal) -> State {
        guard let amount, amount > 0 else { return .empty }
        let maximum = max(cap - available, 0)
        return amount > maximum ? .limitReached(maximum: maximum) : .valid(availableAfter: available + amount)
    }

    /// `Available can be at most $10,000.00. You can add up to $8,049.86.`
    public static func limitMessage(maximum: Decimal) -> String {
        "Available can be at most \(NumberFormat.dollars(cap)). You can add up to \(NumberFormat.dollars(maximum))."
    }
}

extension DemoAccount {
    /// Credits simulated USDC within the cap. Returns false when it would pass the cap.
    @discardableResult
    public mutating func addFunds(_ amount: Decimal) -> Bool {
        guard case .valid = AddFunds.evaluate(amount, available: available) else { return false }
        credit(amount)
        return true
    }
}

/// The Markets list's filters (M1): Gainers, Losers and 80X, combinable.
public struct MarketFilter: Hashable, Sendable {
    public var gainers = false
    public var losers = false
    public var maxLeverage80 = false
    public var query = ""

    public init(gainers: Bool = false, losers: Bool = false, maxLeverage80: Bool = false, query: String = "") {
        self.gainers = gainers
        self.losers = losers
        self.maxLeverage80 = maxLeverage80
        self.query = query
    }

    public var isActive: Bool { gainers || losers || maxLeverage80 || !query.isEmpty }

    /// Gainers rise first, losers fall first; otherwise the demo order.
    public func apply(_ markets: [LiveMarket]) -> [LiveMarket] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        var result = markets.filter { market in
            let change = market.change24h ?? 0
            if gainers && !losers && change <= 0 { return false }
            if losers && !gainers && change >= 0 { return false }
            if maxLeverage80 && market.maxLeverage != 80 { return false }
            if !text.isEmpty
                && !market.listing.baseAsset.lowercased().contains(text)
                && !market.listing.name.lowercased().contains(text)
            {
                return false
            }
            return true
        }
        if gainers && !losers { result.sort { ($0.change24h ?? 0) > ($1.change24h ?? 0) } }
        if losers && !gainers { result.sort { ($0.change24h ?? 0) < ($1.change24h ?? 0) } }
        return result
    }

    /// `No markets match Losers and 80X.`
    public var emptyMessage: String {
        var names: [String] = []
        if gainers { names.append("Gainers") }
        if losers { names.append("Losers") }
        if maxLeverage80 { names.append("80X") }
        if !query.isEmpty { names.append("\u{201C}\(query)\u{201D}") }
        return "No markets match \(names.joined(separator: " and "))."
    }
}
