import Foundation

/// The points of a chart on live prices: the closes of the venue's candles, then the prices of the visit.
enum PriceTrail {
    private static let minute: TimeInterval = 60
    /// Prices of the visit are all kept this long, then one a minute: a long visit stays small.
    private static let full = 2 * minute
    private static let length = 1_440 * minute

    /// The closes of the candles in order, each at the moment its candle ended; the open one is at `now`.
    static func closes(_ candles: [VenueCandle], now: Date) -> [PricePoint] {
        candles
            .filter { date($0.openTime) <= now }
            .sorted { $0.openTime < $1.openTime }
            .map { candle in
                PricePoint(
                    time: min(date(candle.closeTime + 1), now),
                    price: NSDecimalNumber(decimal: candle.close).doubleValue)
            }
    }

    /// Adds a price of the visit and thins the old ones to the last of each minute.
    static func adding(_ point: PricePoint, to points: [PricePoint]) -> [PricePoint] {
        let recent = point.time.addingTimeInterval(-full)
        let oldest = point.time.addingTimeInterval(-length)
        var kept: [PricePoint] = []
        for old in points where old.time > oldest {
            if old.time < recent, let last = kept.last, minuteOf(last) == minuteOf(old) { kept.removeLast() }
            kept.append(old)
        }
        return kept + [point]
    }

    /// The candles, then the prices of the visit since the last one.
    static func extended(_ candles: [PricePoint], with visit: [PricePoint]) -> [PricePoint] {
        guard let last = candles.last?.time else { return visit }
        return candles + visit.filter { $0.time > last }
    }

    /// Every price of the visit, after the candles from before it. A candle closes at a trade and the visit's prices
    /// are marks, a hair apart: a close just before the first mark is left out, so the two never meet as a step.
    static func lastMinutes(_ candles: [PricePoint], with visit: [PricePoint]) -> [PricePoint] {
        guard let first = visit.first?.time.addingTimeInterval(-minute / 4) else { return candles }
        return candles.filter { $0.time <= first } + visit
    }

    /// One point a candle, its last price. The newest price is the candle that is still open: it moves the end of the
    /// line instead of adding a point beside it, which would draw every new price as a vertical jump. While that candle
    /// is less than half as wide as the others, it takes the place of the one before.
    static func byCandle(_ points: [PricePoint], minutes: Int) -> [PricePoint] {
        let width = TimeInterval(minutes) * minute
        // A close belongs to the candle it ends, so a candle runs from after its start to its end.
        func candle(_ point: PricePoint) -> Double { (point.time.timeIntervalSince1970 / width).rounded(.up) }
        var kept: [PricePoint] = []
        for point in points {
            if let last = kept.last, candle(last) == candle(point) { kept.removeLast() }
            kept.append(point)
        }
        if kept.count > 2, kept[kept.count - 1].time.timeIntervalSince(kept[kept.count - 2].time) < width / 2 {
            kept.remove(at: kept.count - 2)
        }
        return kept
    }

    private static func date(_ milliseconds: Int64) -> Date {
        Date(timeIntervalSince1970: Double(milliseconds) / 1_000)
    }

    private static func minuteOf(_ point: PricePoint) -> Double {
        (point.time.timeIntervalSince1970 / minute).rounded(.down)
    }
}
