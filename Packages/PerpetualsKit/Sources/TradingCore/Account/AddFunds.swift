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

/// The Markets list's search and filters (M1). Gainers and Losers leave each other out; the leverage chip joins either.
public struct MarketFilter: Hashable, Sendable {
    public var gainers = false { didSet { if gainers { losers = false } } }
    public var losers = false { didSet { if losers { gainers = false } } }
    public var highLeverage = false
    public var query = ""

    public init(gainers: Bool = false, losers: Bool = false, highLeverage: Bool = false, query: String = "") {
        self.gainers = gainers
        self.losers = losers && !gainers
        self.highLeverage = highLeverage
        self.query = query
    }

    /// The fixed table has several markets at 80X. On the venue's limits the highest maximum belongs to one market,
    /// so the chip gathers the few that allow 20X or more.
    public static func leverageChip(_ markets: [LiveMarket]) -> (label: String, from: Int) {
        markets.filter { $0.maxLeverage >= 80 }.count > 1 ? ("80X", 80) : ("20X+", 20)
    }

    /// Case and spaces ignored: `sol`, `Solana` and `SOL-USD` all find SOL.
    private static func folded(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Gainers rise first, losers fall first; otherwise the demo order.
    public func apply(_ markets: [LiveMarket]) -> [LiveMarket] {
        let text = Self.folded(query)
        let from = Self.leverageChip(markets).from
        var result = markets.filter { market in
            let change = market.change24h ?? 0
            if gainers && change <= 0 { return false }
            if losers && change >= 0 { return false }
            if highLeverage && market.maxLeverage < from { return false }
            let listing = market.listing
            return text.isEmpty
                || ["\(listing.baseAsset)-USD", listing.name].contains { Self.folded($0).contains(text) }
        }
        if gainers { result.sort { ($0.change24h ?? 0) > ($1.change24h ?? 0) } }
        if losers { result.sort { ($0.change24h ?? 0) < ($1.change24h ?? 0) } }
        return result
    }

    /// `No markets match Losers and 80X.`
    public func emptyMessage(_ markets: [LiveMarket]) -> String {
        var names: [String] = []
        if !trimmed.isEmpty { names.append("\u{201C}\(trimmed)\u{201D}") }
        if gainers { names.append("Gainers") }
        if losers { names.append("Losers") }
        if highLeverage { names.append(Self.leverageChip(markets).label) }
        return "No markets match \(names.joined(separator: " and "))."
    }

    public var clearTitle: String {
        !trimmed.isEmpty && !gainers && !losers && !highLeverage ? "Clear search" : "Clear filters"
    }
}
