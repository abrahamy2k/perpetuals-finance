import Foundation

/// Reading a chart with a finger: which real point is under it, and what the screen says about that point.
public enum ChartTouch {
    /// The point nearest in time; the earlier one on a tie. The points are in order.
    public static func nearestIndex(_ points: [PricePoint], at time: Date) -> Int {
        var low = 0
        var high = max(0, points.count - 1)
        while low < high {
            let middle = (low + high) / 2
            if points[middle].time < time { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return low }
        let before = time.timeIntervalSince(points[low - 1].time)
        return before <= points[low].time.timeIntervalSince(time) ? low - 1 : low
    }

    /// The point under a horizontal place in the plot, from 0 at its left edge to 1 at its right one.
    public static func index(_ points: [PricePoint], fraction: Double) -> Int {
        guard let first = points.first?.time, let last = points.last?.time else { return 0 }
        let inside = min(1, max(0, fraction))
        return nearestIndex(points, at: first.addingTimeInterval(last.timeIntervalSince(first) * inside))
    }

    /// `14:32`, with seconds on the one minute range, and `Yesterday 14:32` for another day.
    public static func timeText(
        _ time: Date, now: Date, range: ChartRange, calendar: Calendar = .current
    ) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: time)
        let digits = { (value: Int?) in String(format: "%02d", value ?? 0) }
        var clock = digits(parts.hour) + ":" + digits(parts.minute)
        if range == .oneMinute { clock += ":" + digits(parts.second) }
        return calendar.isDate(time, inSameDayAs: now) ? clock : "Yesterday " + clock
    }

    /// `$186.20 at 14:32`, `$186.20 yesterday at 18:05`.
    public static func spoken(price: String, time: String) -> String {
        guard time.hasPrefix("Yesterday ") else { return "\(price) at \(time)" }
        return "\(price) yesterday at \(time.dropFirst("Yesterday ".count))"
    }

    /// `Price over the last hour`.
    public static func name(_ range: ChartRange) -> String {
        let words =
            switch range {
            case .oneMinute: "minute"
            case .fifteenMinutes: "15 minutes"
            case .oneHour: "hour"
            case .fourHours: "4 hours"
            case .oneDay: "day"
            }
        return "Price over the last \(words)"
    }

    /// The change from the start of the range to a point.
    public static func change(_ points: [PricePoint], at index: Int) -> Decimal? {
        guard let start = points.first?.price, start != 0, points.indices.contains(index) else { return nil }
        return PriceHistory.decimal(points[index].price) / PriceHistory.decimal(start) - 1
    }

    /// The highest and the lowest price of the range: the finger feels a firmer tick on them.
    public static func isExtreme(_ points: [PricePoint], at index: Int) -> Bool {
        guard points.count > 1, points.indices.contains(index) else { return false }
        let prices = points.map(\.price)
        return points[index].price == prices.max() || points[index].price == prices.min()
    }
}

/// Which tick a finger feels as it goes from point to point: a light one at most every 60 ms, a firm one on the
/// highest and the lowest point.
public struct ChartTicks: Hashable, Sendable {
    public enum Tick: Hashable, Sendable {
        case light
        case firm
    }

    public static let apart = 0.06
    private var last: Date?

    public init() {}

    public mutating func tick(isExtreme: Bool, at now: Date) -> Tick? {
        if let last, now.timeIntervalSince(last) < Self.apart, !isExtreme { return nil }
        last = now
        return isExtreme ? .firm : .light
    }
}
