import Foundation

/// One point of a price chart. A `Double`, because a chart draws a price and never settles money.
public struct PricePoint: Hashable, Sendable {
    public let time: Date
    public let price: Double

    public init(time: Date, price: Double) {
        self.time = time
        self.price = price
    }
}

/// How far back a price chart looks, in the order of its chips.
public enum ChartRange: String, CaseIterable, Sendable {
    case oneMinute = "1m"
    case fifteenMinutes = "15m"
    case oneHour = "1h"
    case fourHours = "4h"
    case oneDay = "1d"

    public var minutes: Int {
        switch self {
        case .oneMinute: 1
        case .fifteenMinutes: 15
        case .oneHour: 60
        case .fourHours: 240
        case .oneDay: 1_440
        }
    }

    var seconds: TimeInterval { TimeInterval(minutes * 60) }
}

/// A market's prices for its chart. On live prices they are the venue's candles and then the prices of the visit. On
/// scripted ones, the 24 hours before the visit, one point a minute, then every mark of the visit: the web demo draws
/// the same path, and it is not real prices.
public struct PriceHistory: Hashable, Sendable {
    /// The last 24 hours.
    public private(set) var points: [PricePoint]
    /// The last hour and the last minutes, when they come from candles of their own.
    private var hour: [PricePoint]?
    private var recent: [PricePoint]?

    /// Live prices: one minute candles of the last hour, five minute ones of the last 24 hours, and the prices since.
    init(hour: [PricePoint], day: [PricePoint], visit: [PricePoint]) {
        points = PriceTrail.extended(day, with: visit)
        self.hour = PriceTrail.extended(hour, with: visit)
        recent = PriceTrail.lastMinutes(hour, with: visit)
    }

    /// The highest price of the last 24 hours, on scripted prices.
    public var high: Decimal? { points.map(\.price).max().map(Self.decimal) }

    /// The day before the visit is a seeded walk from the price a day ago, which the 24 hour change gives, to the
    /// opening price, so the chart agrees with the change beside it.
    public init(market: Market, endingAt end: Date, seed: UInt64 = DemoData.seed) {
        let opening = NSDecimalNumber(decimal: market.price).doubleValue
        let start = opening / (1 + NSDecimalNumber(decimal: market.change24h).doubleValue)
        let count = ChartRange.oneDay.minutes
        var generator = SeededGenerator(seed: seed ^ Self.hash(market.symbol))
        var walk = [0.0]
        for index in 1...count {
            walk.append(walk[index - 1] + Double(generator.next() % 2_001) / 1_000 - 1)
        }
        let drift = log(opening / start)
        let last = walk[count]
        points = walk.enumerated().map { index, step in
            let time = end.addingTimeInterval(-TimeInterval((count - index) * 60))
            guard index < count else { return PricePoint(time: time, price: opening) }
            let elapsed = Double(index) / Double(count)
            let bridge = drift * elapsed + Self.volatility * (step - last * elapsed)
            return PricePoint(time: time, price: start * exp(bridge))
        }
    }

    private static let volatility = 0.0009

    /// The web demo's hash, with its own starting value, so both apps draw one path.
    private static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(1_469_598_103_934_665_603) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    /// Adds a mark and drops what fell out of the 24 hours, so a long visit stays one day long.
    public mutating func append(mark: Decimal, at time: Date) {
        let from = time.addingTimeInterval(-ChartRange.oneDay.seconds)
        var first = 0
        while first < points.count - 1, points[first + 1].time <= from { first += 1 }
        points.removeFirst(first)
        points.append(PricePoint(time: time, price: NSDecimalNumber(decimal: mark).doubleValue))
    }

    /// The points inside a range that ends now. The last point before it opens anchors the left edge. When every point
    /// is older, as after a long time without prices, the last two remain.
    public func points(in range: ChartRange, now: Date) -> [PricePoint] {
        let points = source(of: range)
        let from = now.addingTimeInterval(-range.seconds)
        guard let inside = points.firstIndex(where: { $0.time >= from }) else { return points.suffix(2) }
        return Array(points[max(0, inside - 1)...])
    }

    /// One point per candle of the range. The one minute range shows every price.
    private func source(of range: ChartRange) -> [PricePoint] {
        switch range {
        case .oneMinute: recent ?? points
        case .fifteenMinutes, .oneHour: PriceTrail.byCandle(hour ?? points, minutes: 1)
        case .fourHours, .oneDay: PriceTrail.byCandle(points, minutes: 5)
        }
    }

    /// `SOL-USD price, 1h: from $186.99 to $187.01.`
    public static func summary(symbol: String, range: ChartRange, points: [PricePoint]) -> String {
        guard let first = points.first, let last = points.last else { return "\(symbol) price" }
        return "\(symbol) price, \(range.rawValue): from \(NumberFormat.price(decimal(first.price))) "
            + "to \(NumberFormat.price(decimal(last.price)))."
    }

    /// The lowest and highest prices of some points, for a chart's scale.
    public static func bounds(_ points: [PricePoint]) -> (low: Decimal, high: Decimal)? {
        let prices = points.map(\.price)
        guard let low = prices.min(), let high = prices.max() else { return nil }
        return (decimal(low), decimal(high))
    }

    /// A chart's number as the exact figure a screen formats.
    public static func decimal(_ value: Double) -> Decimal {
        Decimal(string: String(format: "%.8f", value), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
