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

    /// `You can add up to $8,049.86.`
    public static func limitMessage(maximum: Decimal) -> String {
        "You can add up to \(NumberFormat.dollars(maximum))."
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

/// The Markets list's filters (M1): Gainers, Losers and the highest leverages, combinable.
public struct MarketFilter: Hashable, Sendable {
    public var gainers = false
    public var losers = false
    public var highLeverage = false
    public var query = ""

    public init(gainers: Bool = false, losers: Bool = false, highLeverage: Bool = false, query: String = "") {
        self.gainers = gainers
        self.losers = losers
        self.highLeverage = highLeverage
        self.query = query
    }

    public var isActive: Bool { gainers || losers || highLeverage || !query.isEmpty }

    /// Gainers rise first, losers fall first; otherwise the demo order.
    ///
    /// - Parameter ranking: what the order goes by, when it is not the figures now.
    public func apply(_ markets: [LiveMarket], ranking: [LiveMarket]? = nil) -> [LiveMarket] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        var result = markets.filter { market in
            let change = market.change24h ?? 0
            if gainers && !losers && change <= 0 { return false }
            if losers && !gainers && change >= 0 { return false }
            if highLeverage && market.maxLeverage < Self.leverage(in: markets).from { return false }
            if !text.isEmpty
                && !market.listing.baseAsset.lowercased().contains(text)
                && !market.listing.name.lowercased().contains(text)
            {
                return false
            }
            return true
        }
        guard gainers != losers else { return result }
        let changes = Dictionary(
            (ranking ?? markets).map { ($0.id, $0.change24h ?? 0) }, uniquingKeysWith: { first, _ in first })
        func change(_ market: LiveMarket) -> Decimal { changes[market.id] ?? 0 }
        result.sort { gainers ? change($0) > change($1) : change($0) < change($1) }
        return result
    }

    /// The leverage chip. The fixed table has several markets at 80X. Under the venue's limits one market alone has the
    /// highest maximum, so the chip gathers the few that allow 20X or more.
    public static func leverage(in markets: [LiveMarket]) -> (title: String, from: Int) {
        markets.filter { $0.maxLeverage >= 80 }.count > 1 ? ("80X", 80) : ("20X+", 20)
    }

    /// `No markets match Losers and 80X.`
    /// Nothing but what was typed narrows the list.
    public var isSearchAlone: Bool { !gainers && !losers && !highLeverage }

    public func emptyMessage(in markets: [LiveMarket]) -> String {
        var names: [String] = []
        if gainers { names.append("Gainers") }
        if losers { names.append("Losers") }
        if highLeverage { names.append(Self.leverage(in: markets).title) }
        if !query.isEmpty { names.append("\u{201C}\(query)\u{201D}") }
        return "No markets match \(names.joined(separator: " and "))."
    }
}
