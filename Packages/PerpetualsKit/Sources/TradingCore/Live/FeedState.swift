import Foundation

/// Where one market's live prices stand.
public enum FeedStatus: Hashable, Sendable {
    /// Live mode opened; no snapshot parsed yet.
    case loading
    case live
    /// No valid mark for 10 seconds, or the socket closed. The last reading is kept and writes are disabled.
    /// A fresh mark makes it Live again, with a `restored` event carrying the gap.
    case stale
}

/// A change the screens and the position checks react to.
public enum FeedEvent: Hashable, Sendable {
    case live(symbol: String)
    case stale(symbol: String, since: Int64)
    /// Prices are back and the market is Live: the screens show Restored, and the core runs the
    /// gap liquidation check on `gap` before the hysteresis band.
    case restored(symbol: String, gap: StaleGap)
}

/// One market's last reading.
public struct MarketFeed: Hashable, Sendable {
    public internal(set) var status: FeedStatus
    public internal(set) var lastMark: Decimal?
    /// Time of the last valid mark, epoch milliseconds.
    public internal(set) var lastMarkAt: Int64?

    /// Review, submit, close, add margin, auto close edits and new orders.
    public var writesEnabled: Bool {
        status == .live
    }

    /// Resting limit orders and auto close only trigger on a fresh reading.
    public var fillsEnabled: Bool {
        writesEnabled
    }
}

/// Feed states of live mode, per market. Time is passed in, so it replays in tests.
///
/// Loading until the first snapshot; Live while marks arrive; Stale after 10 seconds without a valid
/// mark or when the socket closes; Live again on the first fresh mark, reported as Restored with the gap.
/// There is no demo walk in live mode: Stale keeps the last reading.
public struct FeedStateMachine: Hashable, Sendable {
    /// Ten seconds without a valid mark, about three missed mark updates.
    public static let staleAfter: Int64 = 10_000

    public private(set) var markets: [String: MarketFeed]

    public init(symbols: [String]) {
        markets = Dictionary(
            uniqueKeysWithValues: symbols.map { ($0, MarketFeed(status: .loading, lastMark: nil, lastMarkAt: nil)) }
        )
    }

    /// Starts following markets that were not followed yet, as Loading. Known markets keep their state.
    public mutating func track(_ symbols: [String]) {
        for symbol in symbols where markets[symbol] == nil {
            markets[symbol] = MarketFeed(status: .loading, lastMark: nil, lastMarkAt: nil)
        }
    }

    /// Puts a market back to Stale since `time`, as if the marks after it never arrived.
    mutating func markStale(_ symbol: String, since time: Int64) {
        guard var market = markets[symbol] else { return }
        market.status = .stale
        market.lastMarkAt = time
        markets[symbol] = market
    }

    public subscript(symbol: String) -> MarketFeed? {
        markets[symbol]
    }

    /// True while any of the given markets is Stale: Home and Markets show the delayed line.
    public func anyStale(_ symbols: [String]) -> Bool {
        symbols.contains { markets[$0]?.status == .stale }
    }

    /// A valid mark from the socket or the REST snapshot. A mark that is not above zero is ignored.
    public mutating func receiveMark(_ price: Decimal, symbol: String, at time: Int64) -> [FeedEvent] {
        guard price > 0, var feed = markets[symbol] else { return [] }
        if let last = feed.lastMarkAt, time < last { return [] }
        var events: [FeedEvent] = []
        switch feed.status {
        case .loading:
            feed.status = .live
            events.append(.live(symbol: symbol))
        case .live where time - (feed.lastMarkAt ?? time) < Self.staleAfter:
            break
        // The app may have slept through the silence, so a mark can come before the clock has said Stale.
        case .stale, .live:
            feed.status = .live
            let gap = StaleGap(staleSince: feed.lastMarkAt ?? time, restoredAt: time, firstRestoredMark: price)
            events.append(.restored(symbol: symbol, gap: gap))
        }
        feed.lastMark = price
        feed.lastMarkAt = time
        markets[symbol] = feed
        return events
    }

    /// Marks from a REST snapshot, all at the same time.
    public mutating func receiveSnapshot(_ marks: [String: Decimal], at time: Int64) -> [FeedEvent] {
        marks.keys.sorted().flatMap { symbol in receiveMark(marks[symbol] ?? 0, symbol: symbol, at: time) }
    }

    /// The clock moved: a market with no valid mark for 10 seconds goes Stale.
    public mutating func advance(to time: Int64) -> [FeedEvent] {
        var events: [FeedEvent] = []
        for symbol in markets.keys.sorted() {
            guard var feed = markets[symbol], feed.status == .live,
                let last = feed.lastMarkAt, time - last >= Self.staleAfter
            else { continue }
            feed.status = .stale
            markets[symbol] = feed
            events.append(.stale(symbol: symbol, since: last))
        }
        return events
    }

    /// The socket closed: every market with a reading goes Stale at once.
    public mutating func socketClosed() -> [FeedEvent] {
        var events: [FeedEvent] = []
        for symbol in markets.keys.sorted() {
            guard var feed = markets[symbol], feed.status == .live,
                let last = feed.lastMarkAt
            else { continue }
            feed.status = .stale
            markets[symbol] = feed
            events.append(.stale(symbol: symbol, since: last))
        }
        return events
    }
}

/// Whether an answer that arrives now can fill at the price held.
public enum PriceFreshness {
    /// Not while the market is Stale, and not on a price old enough to be: after a sleep the answer can come before
    /// the clock has said so.
    public static func canFill(isStale: Bool, lastUpdate: Date?, now: Date) -> Bool {
        guard !isStale else { return false }
        guard let lastUpdate else { return true }
        return now.timeIntervalSince(lastUpdate) * 1_000 < Double(FeedStateMachine.staleAfter)
    }
}

/// Delays between reconnect attempts: 1, 2, 4, 8 and 16 seconds, then every 30 seconds.
public enum ReconnectBackoff {
    public static func delaySeconds(attempt: Int) -> Int {
        guard attempt >= 1 else { return 0 }
        return attempt <= 5 ? 1 << (attempt - 1) : 30
    }
}
