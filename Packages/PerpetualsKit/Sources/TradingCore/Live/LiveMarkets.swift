import Foundation

/// A market of the spec's list: what it is called, independent of any price.
public struct MarketListing: Hashable, Sendable {
    /// Market name as shown, for example `SOL-USD`.
    public let symbol: String
    /// Ticker of the asset, and the venue's name for the market, for example `SOL`.
    public let baseAsset: String
    public let name: String

    public init(baseAsset: String, name: String) {
        self.symbol = "\(baseAsset)-USD"
        self.baseAsset = baseAsset
        self.name = name
    }
}

/// One of our markets with its current figures and the rules it trades under. In live mode the
/// figures and the maintenance rule are the venue's; in demo mode they come from the demo walk.
public struct LiveMarket: Identifiable, Hashable, Sendable {
    public let listing: MarketListing
    public let markPrice: Decimal
    /// `markPx ÷ prevDayPx − 1`; `nil` when the previous day price is missing or zero (show no change).
    public let change24h: Decimal?
    /// The venue's maximum leverage in live mode.
    public let maxLeverage: Int
    public let margin: VenueMarginRule
    /// Funding rate per hour as a fraction (unit to confirm with the probe).
    public let fundingRatePerHour: Decimal?
    /// Open interest in dollars: base units times the mark (unit to confirm with the probe).
    public let openInterest: Decimal?
    public let volume24h: Decimal?
    /// Live: the venue's maintenance rule and base taker fee. Demo: the demo rules.
    public let rules: TradingRules

    public var id: String { listing.symbol }

    /// - Parameter rules: defaults to the live rules for `margin`.
    public init(
        listing: MarketListing,
        markPrice: Decimal,
        change24h: Decimal?,
        maxLeverage: Int,
        margin: VenueMarginRule,
        fundingRatePerHour: Decimal? = nil,
        openInterest: Decimal? = nil,
        volume24h: Decimal? = nil,
        rules: TradingRules? = nil
    ) {
        self.listing = listing
        self.markPrice = markPrice
        self.change24h = change24h
        self.maxLeverage = maxLeverage
        self.margin = margin
        self.fundingRatePerHour = fundingRatePerHour
        self.openInterest = openInterest
        self.volume24h = volume24h
        self.rules = rules ?? .live(margin: margin)
    }

    /// The market with a fresh asset context applied. `nil` when the context has no usable mark,
    /// so the last reading stays as it was.
    public func updated(with context: VenueAssetContext) -> LiveMarket? {
        guard let mark = context.validMark else { return nil }
        return LiveMarket(
            listing: listing,
            markPrice: mark,
            change24h: LiveMarkets.change24h(mark: mark, previousDay: context.previousDayPrice),
            maxLeverage: maxLeverage,
            margin: margin,
            fundingRatePerHour: context.funding,
            openInterest: context.openInterest.map { $0 * mark },
            volume24h: context.dayNotionalVolume,
            rules: rules
        )
    }

    /// This market's price and figures with the maximum leverage and rules of `venue`: for a snapshot
    /// older than the price shown, whose rules still apply.
    func keepingFigures(withRulesOf venue: LiveMarket) -> LiveMarket {
        LiveMarket(
            listing: listing,
            markPrice: markPrice,
            change24h: change24h,
            maxLeverage: venue.maxLeverage,
            margin: venue.margin,
            fundingRatePerHour: fundingRatePerHour,
            openInterest: openInterest,
            volume24h: volume24h,
            rules: venue.rules
        )
    }

    /// The same market at another mark price, for scripted prices. The change follows, against the same price a day
    /// ago, so it never contradicts the price beside it.
    public func moved(to price: Decimal) -> LiveMarket {
        LiveMarket(
            listing: listing,
            markPrice: price,
            change24h: change24h.flatMap { change in
                markPrice > 0 ? (1 + change) * price / markPrice - 1 : change
            },
            maxLeverage: maxLeverage,
            margin: margin,
            fundingRatePerHour: fundingRatePerHour,
            openInterest: openInterest,
            volume24h: volume24h,
            rules: rules
        )
    }

    /// The market for the ticket, at the venue's mark and maximum leverage. Its change is only
    /// meaningful when `change24h` is known; screens read `change24h`.
    public var market: Market {
        Market(
            symbol: listing.symbol,
            baseAsset: listing.baseAsset,
            name: listing.name,
            price: markPrice,
            change24h: change24h ?? 0,
            maxLeverage: maxLeverage
        )
    }
}

public enum LiveMarkets {
    /// The product's 22 markets, in its order. Live mode shows those the venue lists.
    public static let catalogue: [MarketListing] = [
        ("BTC", "Bitcoin"), ("ETH", "Ethereum"), ("XRP", "XRP"), ("SOL", "Solana"), ("LTC", "Litecoin"),
        ("UNI", "Uniswap"), ("ADA", "Cardano"), ("TRX", "Tron"), ("DOGE", "Dogecoin"), ("PENGU", "Pudgy Penguins"),
        ("JUP", "Jupiter"), ("DOT", "Polkadot"), ("BNB", "BNB"), ("LINK", "Chainlink"), ("ARB", "Arbitrum"),
        ("SUSHI", "Sushi"), ("SUI", "Sui"), ("AVAX", "Avalanche"), ("NEAR", "NEAR Protocol"), ("RENDER", "Render"),
        ("LDO", "Lido DAO"), ("TIA", "Celestia"),
    ].map { MarketListing(baseAsset: $0.0, name: $0.1) }

    /// The venue's name for one of our markets: its ticker, exactly.
    public static func venueName(for market: Market) -> String {
        market.baseAsset
    }

    /// Only plain tickers match: never a `k` prefixed name (priced per 1,000 units) or one with a dex prefix.
    public static func isMatchable(_ name: String) -> Bool {
        guard !name.contains(":") else { return false }
        if name.count > 1, name.hasPrefix("k"), let second = name.dropFirst().first, second.isUppercase {
            return false
        }
        return true
    }

    /// The catalogue's markets that the venue lists and has not delisted, in the catalogue's order,
    /// with their live figures. A market the venue does not list, or lists without a usable mark,
    /// is left out: never a demo price in its place.
    public static func listed(in snapshot: VenueSnapshot, catalogue: [MarketListing] = catalogue) -> [LiveMarket] {
        var byName: [String: (asset: VenueAsset, context: VenueAssetContext)] = [:]
        for entry in snapshot.assets where isMatchable(entry.asset.name) && !entry.asset.isDelisted {
            byName[entry.asset.name] = entry
        }
        return catalogue.compactMap { listing in
            guard let entry = byName[listing.baseAsset], let mark = entry.context.validMark else { return nil }
            return LiveMarket(
                listing: listing,
                markPrice: mark,
                change24h: change24h(mark: mark, previousDay: entry.context.previousDayPrice),
                maxLeverage: entry.asset.maxLeverage,
                margin: snapshot.meta.marginRule(for: entry.asset),
                fundingRatePerHour: entry.context.funding,
                openInterest: entry.context.openInterest.map { $0 * mark },
                volume24h: entry.context.dayNotionalVolume
            )
        }
    }

    /// 24 hour change as a fraction. `nil`, never zero, when the previous day price is missing or not above zero.
    public static func change24h(mark: Decimal, previousDay: Decimal?) -> Decimal? {
        guard let previousDay, previousDay > 0 else { return nil }
        return mark / previousDay - 1
    }

    /// Home's top gainers (rising) and losers (falling) among listed markets with a known change.
    /// A market with no change is neither. Ties keep our order.
    public static func gainersAndLosers(
        _ markets: [LiveMarket],
        count: Int = 3
    ) -> (gainers: [LiveMarket], losers: [LiveMarket]) {
        let ranked = markets.enumerated().compactMap { offset, market in
            market.change24h.map { (offset: offset, change: $0, market: market) }
        }
        let gainers = ranked.filter { $0.change > 0 }
            .sorted { $0.change != $1.change ? $0.change > $1.change : $0.offset < $1.offset }
        let losers = ranked.filter { $0.change < 0 }
            .sorted { $0.change != $1.change ? $0.change < $1.change : $0.offset < $1.offset }
        return (gainers.prefix(count).map(\.market), losers.prefix(count).map(\.market))
    }

    /// The 24 hour high: the largest high among the day's candles. `nil` without candles (show no figure).
    public static func high24h(_ candles: [VenueCandle]) -> Decimal? {
        candles.map(\.high).max()
    }
}
