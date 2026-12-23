import Foundation

/// One point of a price chart. A `Double`, because a chart draws a price and never settles money.
public struct PricePoint: Hashable, Sendable {
    public let time: Date
    public let price: Double

    public init(time: Date, price: Double) {
        self.time = time
        self.price = price
    }

    /// The price as the exact figure a screen formats.
    public var amount: Decimal {
        Decimal(string: String(format: "%.8f", price), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}

/// The point of a chart that is being read, and the change up to it from where its range starts.
public struct ChartReading: Hashable, Sendable {
    public let index: Int
    public let point: PricePoint
    public let change: Decimal?

    public init?(index: Int, in points: [PricePoint]) {
        guard points.indices.contains(index), let start = points.first else { return nil }
        self.index = index
        point = points[index]
        change = start.amount == 0 ? nil : point.amount / start.amount - 1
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

    /// `15 minutes`, for VoiceOver.
    public var spoken: String {
        switch self {
        case .oneMinute: "1 minute"
        case .fifteenMinutes: "15 minutes"
        case .oneHour: "1 hour"
        case .fourHours: "4 hours"
        case .oneDay: "1 day"
        }
    }

    /// How much time one point stands for. One minute has none: it shows every price.
    var candle: TimeInterval? {
        switch self {
        case .oneMinute: nil
        case .fifteenMinutes, .oneHour: 60
        case .fourHours, .oneDay: 300
        }
    }
}

/// A market's prices for its chart: the 24 hours before the visit, then every mark of the visit. On example prices the
/// past is a seeded walk, one point a minute, the same path the web demo draws: demo data, not real prices.
public struct PriceHistory: Hashable, Sendable {
    public private(set) var points: [PricePoint]
    /// On live prices the longer ranges have candles of their own; without them every range reads `points`.
    private var hour: [PricePoint]?
    private var day: [PricePoint]?

    init(minute: [PricePoint], hour: [PricePoint], day: [PricePoint]) {
        points = minute
        self.hour = hour
        self.day = day
    }

    private func source(_ range: ChartRange) -> [PricePoint] {
        switch range {
        case .oneMinute: points
        case .fifteenMinutes, .oneHour: hour ?? points
        case .fourHours, .oneDay: day ?? points
        }
    }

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
        Self.window(source(range), range, now: now)
    }

    private static func window(_ points: [PricePoint], _ range: ChartRange, now: Date) -> [PricePoint] {
        let from = now.addingTimeInterval(-range.seconds)
        guard let inside = points.firstIndex(where: { $0.time >= from }) else { return points.suffix(2) }
        return Array(points[max(0, inside - 1)...])
    }

    /// The points a chart draws: one a candle, its last price. The newest price is the candle still open: it moves the
    /// end of the line instead of adding a point beside it, which would draw each new price as a vertical jump.
    public func drawn(in range: ChartRange, now: Date) -> [PricePoint] {
        guard let candle = range.candle else { return points(in: range, now: now) }
        // A close belongs to the candle it ends, so a candle is (start, end].
        func slot(_ point: PricePoint) -> Double { (point.time.timeIntervalSince1970 / candle).rounded(.up) }
        var kept: [PricePoint] = []
        for point in source(range) {
            if let previous = kept.last, slot(previous) == slot(point) { kept.removeLast() }
            kept.append(point)
        }
        // While that candle is less than half as wide as the others, it takes the place of the one before.
        if kept.count > 2, let last = kept.last, last.time.timeIntervalSince(kept[kept.count - 2].time) < candle / 2 {
            kept.remove(at: kept.count - 2)
        }
        return Self.window(kept, range, now: now)
    }

    /// The point nearest in time, for a finger on the chart.
    public static func index(nearest time: Date, in points: [PricePoint]) -> Int? {
        points.indices.min {
            abs(points[$0].time.timeIntervalSince(time)) < abs(points[$1].time.timeIntervalSince(time))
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

    private static func decimal(_ value: Double) -> Decimal { PricePoint(time: .distantPast, price: value).amount }
}
