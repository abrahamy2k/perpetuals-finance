import Foundation

/// A Stale gap in live mode: from the last valid mark to the first fresh one.
public struct StaleGap: Hashable, Sendable {
    /// Time of the last valid mark before Stale, epoch milliseconds.
    public let staleSince: Int64
    /// Time of the first fresh mark, epoch milliseconds.
    public let restoredAt: Int64
    public let firstRestoredMark: Decimal
    /// Candles returned for the gap, in any order. Empty when the request failed.
    public let candles: [VenueCandle]

    public init(staleSince: Int64, restoredAt: Int64, firstRestoredMark: Decimal, candles: [VenueCandle] = []) {
        self.staleSince = staleSince
        self.restoredAt = restoredAt
        self.firstRestoredMark = firstRestoredMark
        self.candles = candles
    }

    /// The `candleSnapshot` request that covers this gap.
    public func candleRequestBody(coin: String) -> Data {
        HyperliquidAPI.candleSnapshotBody(
            coin: coin,
            interval: HyperliquidAPI.gapInterval(staleSince: staleSince, restoredAt: restoredAt),
            start: staleSince,
            end: restoredAt
        )
    }
}

/// What a gap did to a simulated position.
public enum GapOutcome: Hashable, Sendable {
    public enum Basis: String, Hashable, Sendable {
        /// A candle inside the gap reached the liquidation price.
        case candle
        /// No candle showed it; the first restored mark did.
        case restoredMark
    }

    case notLiquidated
    /// Liquidated at the liquidation price, the honest bound for a fill nobody saw, at `at` epoch milliseconds.
    case liquidated(price: Decimal, at: Int64, basis: Basis)
}

public enum StaleGapError: Error, Hashable, Sendable {
    /// The gap's first fresh mark is earlier than its last valid mark.
    case endsBeforeStart
}

public enum StaleGapCheck {
    /// Did the position reach its liquidation price while prices were Stale?
    ///
    /// The first candle covering the gap whose low (long) or high (short) reaches the liquidation
    /// price liquidates the position at that price, timed at the start of the candle, clamped to the
    /// start of the gap. With no candles, or none that cross, the first restored mark decides.
    /// Reaching the line counts, as everywhere else in the core.
    /// - Parameter openedAt: When the position opened, epoch milliseconds. Of the candle it opened in only the close
    ///   counts: its low and high may be from before.
    public static func liquidationDuringGap(
        direction: Direction,
        liquidationPrice: Decimal,
        gap: StaleGap,
        openedAt: Int64? = nil
    ) throws -> GapOutcome {
        guard gap.restoredAt >= gap.staleSince else { throw StaleGapError.endsBeforeStart }
        func reaches(low: Decimal, high: Decimal) -> Bool {
            switch direction {
            case .long: low <= liquidationPrice
            case .short: high >= liquidationPrice
            }
        }
        let crossing = gap.candles
            .filter { $0.closeTime >= gap.staleSince && $0.openTime <= gap.restoredAt }
            .sorted { $0.openTime < $1.openTime }
            .first { candle in
                guard let openedAt, candle.openTime < openedAt else {
                    return reaches(low: candle.low, high: candle.high)
                }
                return candle.closeTime >= openedAt && reaches(low: candle.close, high: candle.close)
            }
        if let crossing {
            return .liquidated(price: liquidationPrice, at: max(crossing.openTime, gap.staleSince), basis: .candle)
        }
        if reaches(low: gap.firstRestoredMark, high: gap.firstRestoredMark) {
            return .liquidated(price: liquidationPrice, at: gap.restoredAt, basis: .restoredMark)
        }
        return .notLiquidated
    }
}
