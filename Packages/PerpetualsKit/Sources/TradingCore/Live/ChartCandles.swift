import Foundation

/// What a market's chart is drawn from on live prices: the last hour in 1 minute candles, the last 24 hours in 5
/// minute ones, and the highest price of those 24 hours.
public struct ChartCandles: Hashable, Sendable {
    public let hour: [PricePoint]
    public let day: [PricePoint]
    public let high24h: Decimal?

    private static let dayMilliseconds: Int64 = 86_400_000

    public init(hour: [VenueCandle], day: [VenueCandle], now: Int64) {
        self.hour = Self.closes(hour, now: now)
        self.day = Self.closes(day, now: now)
        let recent = day.filter { $0.closeTime >= now - Self.dayMilliseconds && $0.openTime <= now }
        high24h = LiveMarkets.high24h(recent)
    }

    /// The closes in order, each at the moment its candle ended; the open one is at `now`.
    static func closes(_ candles: [VenueCandle], now: Int64) -> [PricePoint] {
        candles.filter { $0.openTime <= now }
            .sorted { $0.openTime < $1.openTime }
            .map { PricePoint(at: min($0.closeTime + 1, now), price: $0.close) }
    }
}

extension PricePoint {
    /// A price at a time in epoch milliseconds.
    init(at time: Int64, price: Decimal) {
        self.init(
            time: Date(timeIntervalSince1970: Double(time) / 1_000), price: NSDecimalNumber(decimal: price).doubleValue)
    }
}

/// The marks of the visit in one market. Two minutes are kept whole, then one mark a minute: a long visit stays small.
struct PriceTrail {
    private(set) var points: [PricePoint] = []

    private static let whole: TimeInterval = 120
    private static let length: TimeInterval = 86_400

    /// - Parameter drawnAt: the last draw. Only the last mark between two draws is ever on screen, so only it is kept.
    mutating func append(_ point: PricePoint, drawnAt: Date?) {
        if let last = points.last {
            guard point.time >= last.time else { return }
            if last.time == point.time || drawnAt.map({ last.time > $0 }) == true { points.removeLast() }
        }
        var kept: [PricePoint] = []
        for old in points where old.time > point.time.addingTimeInterval(-Self.length) {
            if old.time < point.time.addingTimeInterval(-Self.whole), let previous = kept.last,
                Self.minute(previous) == Self.minute(old)
            {
                kept.removeLast()
            }
            kept.append(old)
        }
        points = kept + [point]
    }

    private static func minute(_ point: PricePoint) -> Double {
        (point.time.timeIntervalSince1970 / 60).rounded(.down)
    }
}

extension ChartCandles {
    /// The 24h high with what the visit has seen since the candles arrived.
    func high24h(with visit: [PricePoint], now: Date) -> Decimal? {
        let seen = visit.filter { now.timeIntervalSince($0.time) <= 86_400 }.map(\.price).max().map { Decimal($0) }
        return [high24h, seen].compactMap(\.self).max()
    }
}

extension PriceHistory {
    /// The candles from before the visit, then its marks.
    init(candles: ChartCandles, visit: [PricePoint]) {
        func extended(_ closes: [PricePoint]) -> [PricePoint] {
            closes + visit.filter { point in closes.last.map { point.time > $0.time } ?? true }
        }
        // A candle closes at a trade and the visit's prices are marks, a hair apart: a close just before the first
        // mark is left out, so the two never meet as a step.
        let before = visit.first.map { first in
            candles.hour.filter { $0.time <= first.time.addingTimeInterval(-15) }
        }
        self.init(minute: (before ?? candles.hour) + visit, hour: extended(candles.hour), day: extended(candles.day))
    }
}

/// A market's chart, and the highest price of its last 24 hours.
public struct ChartSeries: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case loading
        case ready(PriceHistory)
        case failed
    }

    public let status: Status
    public let high24h: Decimal?

    public init(status: Status, high24h: Decimal? = nil) {
        self.status = status
        self.high24h = high24h
    }

    public var history: PriceHistory? {
        if case .ready(let history) = status { history } else { nil }
    }

    /// The 24h high beside a price: never under it.
    public func highText(mark: Decimal) -> String? {
        if let high24h { return NumberFormat.price(max(high24h, mark)) }
        switch status {
        case .loading: return "Loading"
        case .failed: return "Not available"
        case .ready: return nil
        }
    }
}
