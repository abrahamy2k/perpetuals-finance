import Foundation

// Typed shapes of Hyperliquid's public info API and WebSocket, as its docs describe them.
// Every number the venue sends as a string is read as an exact decimal, never through a float.

extension Decimal {
    /// A decimal from the venue's text: digits with an optional sign and fraction, `"187.01"`.
    /// Anything else is `nil`, so a malformed figure is dropped rather than misread.
    public static func venue(_ text: String) -> Decimal? {
        var digits = Substring(text)
        if digits.first == "-" { digits = digits.dropFirst() }
        let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
            parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } })
        else { return nil }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension KeyedDecodingContainer {
    /// A venue decimal sent as a string. Missing, null or malformed reads as `nil`.
    func venueDecimal(_ key: Key) -> Decimal? {
        guard let text = try? decodeIfPresent(String.self, forKey: key) else { return nil }
        return Decimal.venue(text)
    }
}

/// One perpetual in the venue's universe.
public struct VenueAsset: Decodable, Hashable, Sendable {
    public let name: String
    public let szDecimals: Int?
    public let maxLeverage: Int
    public let marginTableId: Int?
    public let isDelisted: Bool

    public init(
        name: String, szDecimals: Int? = nil, maxLeverage: Int, marginTableId: Int? = nil, isDelisted: Bool = false
    ) {
        self.name = name
        self.szDecimals = szDecimals
        self.maxLeverage = maxLeverage
        self.marginTableId = marginTableId
        self.isDelisted = isDelisted
    }

    private enum CodingKeys: String, CodingKey {
        case name, szDecimals, maxLeverage, marginTableId, isDelisted
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        szDecimals = try container.decodeIfPresent(Int.self, forKey: .szDecimals)
        maxLeverage = try container.decode(Int.self, forKey: .maxLeverage)
        marginTableId = try container.decodeIfPresent(Int.self, forKey: .marginTableId)
        isDelisted = try container.decodeIfPresent(Bool.self, forKey: .isDelisted) ?? false
    }
}

/// A margin table: sent as a pair, `[id, {"description": ..., "marginTiers": [...]}]`.
public struct VenueMarginTable: Decodable, Hashable, Sendable {
    public let id: Int
    public let description: String
    public let tiers: [MarginTier]

    private struct Body: Decodable {
        let description: String?
        let marginTiers: [Tier]
    }

    private struct Tier: Decodable {
        let lowerBound: String
        let maxLeverage: Int
    }

    public init(from decoder: Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        id = try pair.decode(Int.self)
        let body = try pair.decode(Body.self)
        description = body.description ?? ""
        tiers = try body.marginTiers.map { tier in
            guard let bound = Decimal.venue(tier.lowerBound) else {
                throw DecodingError.dataCorruptedError(
                    in: pair, debugDescription: "Malformed lower bound \(tier.lowerBound)"
                )
            }
            return MarginTier(lowerBound: bound, maxLeverage: tier.maxLeverage)
        }
    }
}

public struct VenueMeta: Decodable, Hashable, Sendable {
    public let universe: [VenueAsset]
    public let marginTables: [VenueMarginTable]

    private enum CodingKeys: String, CodingKey {
        case universe, marginTables
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        universe = try container.decode([VenueAsset].self, forKey: .universe)
        marginTables = try container.decodeIfPresent([VenueMarginTable].self, forKey: .marginTables) ?? []
    }

    /// The maintenance rule of an asset: its margin table when the venue sends one, else one tier at its maximum.
    public func marginRule(for asset: VenueAsset) -> VenueMarginRule {
        let table = asset.marginTableId.flatMap { id in marginTables.first { $0.id == id } }
        return VenueMarginRule(maxLeverage: asset.maxLeverage, tiers: table?.tiers ?? [])
    }
}

/// The live figures of one perpetual. Fields the venue leaves out or sends as null are `nil`.
public struct VenueAssetContext: Decodable, Hashable, Sendable {
    public let markPrice: Decimal?
    public let previousDayPrice: Decimal?
    /// Funding rate as a fraction, per hour (to confirm with the probe).
    public let funding: Decimal?
    /// Open interest in base asset units (to confirm with the probe).
    public let openInterest: Decimal?
    /// 24 hour notional volume in dollars.
    public let dayNotionalVolume: Decimal?
    public let oraclePrice: Decimal?
    public let midPrice: Decimal?

    private enum CodingKeys: String, CodingKey {
        case markPx, prevDayPx, funding, openInterest, dayNtlVlm, oraclePx, midPx
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        markPrice = container.venueDecimal(.markPx)
        previousDayPrice = container.venueDecimal(.prevDayPx)
        funding = container.venueDecimal(.funding)
        openInterest = container.venueDecimal(.openInterest)
        dayNotionalVolume = container.venueDecimal(.dayNtlVlm)
        oraclePrice = container.venueDecimal(.oraclePx)
        midPrice = container.venueDecimal(.midPx)
    }

    /// The mark, when it is a usable price: present, numeric and above zero.
    public var validMark: Decimal? {
        guard let markPrice, markPrice > 0 else { return nil }
        return markPrice
    }
}

/// The answer to `{"type":"metaAndAssetCtxs"}`: `[meta, [assetContext, ...]]`, contexts in universe order.
public struct VenueSnapshot: Decodable, Hashable, Sendable {
    public let meta: VenueMeta
    public let contexts: [VenueAssetContext]

    public init(from decoder: Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        meta = try pair.decode(VenueMeta.self)
        contexts = try pair.decode([VenueAssetContext].self)
        guard contexts.count == meta.universe.count else {
            throw DecodingError.dataCorruptedError(
                in: pair, debugDescription: "\(contexts.count) contexts for \(meta.universe.count) assets"
            )
        }
    }

    /// Each asset with its context, in the venue's order.
    public var assets: [(asset: VenueAsset, context: VenueAssetContext)] {
        Array(zip(meta.universe, contexts))
    }
}

/// One candle of `candleSnapshot`. Times are epoch milliseconds.
public struct VenueCandle: Decodable, Hashable, Sendable {
    public let openTime: Int64
    public let closeTime: Int64
    public let open: Decimal
    public let high: Decimal
    public let low: Decimal
    public let close: Decimal

    public init(openTime: Int64, closeTime: Int64, open: Decimal, high: Decimal, low: Decimal, close: Decimal) {
        self.openTime = openTime
        self.closeTime = closeTime
        self.open = open
        self.high = high
        self.low = low
        self.close = close
    }

    private enum CodingKeys: String, CodingKey {
        case openTime = "t"
        case closeTime = "T"
        case open = "o"
        case high = "h"
        case low = "l"
        case close = "c"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        openTime = try container.decode(Int64.self, forKey: .openTime)
        closeTime = try container.decode(Int64.self, forKey: .closeTime)
        let prices = [CodingKeys.open, .high, .low, .close].map { container.venueDecimal($0) }
        guard let open = prices[0], let high = prices[1], let low = prices[2], let close = prices[3] else {
            throw DecodingError.dataCorruptedError(
                forKey: .high, in: container, debugDescription: "Malformed candle prices"
            )
        }
        self.open = open
        self.high = high
        self.low = low
        self.close = close
    }
}
