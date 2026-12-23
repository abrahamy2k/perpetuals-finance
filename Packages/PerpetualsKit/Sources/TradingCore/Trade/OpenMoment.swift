import Foundation

/// The moment a position opens: the Distance meter is drawn on the result, from the liquidation line out to the
/// position's distance. One timeline, so the drawing and its haptics read the same instants. The figure is never part
/// of the travel: it is shown once, final, when the marker comes to rest.
public struct OpenTimeline: Hashable, Sendable {
    public enum Threshold: Hashable, Sendable {
        case danger
        case caution
    }

    public struct Crossing: Hashable, Sendable {
        public let threshold: Threshold
        public let milliseconds: Int
    }

    /// The result is still coming in: the draw waits this long, so its start is seen.
    public static let delay = 100
    /// `ease/in-out-cubic`: the marker leaves from rest and comes to rest.
    public static let drawCurve = (x1: 0.645, y1: 0.045, x2: 0.355, y2: 1.0)
    /// The marker is at rest, to the eye, once this share of the travel is done.
    static let restAt = 0.985
    public static let figureFade = 240
    /// The state word and the rows: this long after the figure starts, for `followFade`.
    static let followAfter = 100
    public static let followFade = 200
    /// A threshold tick, as the marker passes it.
    public static let tick = 280

    /// Where the marker comes to rest, 0 to 1 on the track. It starts on the liquidation line.
    public let target: Double
    /// `160 + 420 × travel`: a short distance is a short draw.
    public let draw: Int
    /// The thresholds the marker passes, in order, with the instant it does. One light tick each.
    public let crossings: [Crossing]
    /// The marker rests: the figure shows, the entry tick is set. One firm tick.
    public let land: Int
    public let follow: Int
    /// Everything is still.
    public let end: Int

    public init(distance: Decimal, rule: RiskRule = .standard) {
        func fraction(_ gap: Decimal) -> Double {
            NSDecimalNumber(decimal: MeterPosition(gap: gap).fraction).doubleValue
        }
        let target = fraction(distance)
        let draw = Int((160 + 420 * target).rounded())
        func instant(_ progress: Double) -> Int {
            Self.delay + Int((Double(draw) * Self.time(for: progress)).rounded())
        }
        crossings = [(Threshold.danger, rule.distanceDangerBelow), (.caution, rule.distanceCautionBelow)]
            .compactMap { threshold, gap in
                let at = fraction(gap)
                return at < target ? Crossing(threshold: threshold, milliseconds: instant(at / target)) : nil
            }
        self.target = target
        self.draw = draw
        land = instant(Self.restAt)
        follow = land + Self.followAfter
        end = max(land + Self.figureFade, follow + Self.followFade)
    }

    /// Progress of the draw's curve at time `t`, both 0 to 1.
    public static func eased(_ t: Double) -> Double {
        let u = solve { bezier(drawCurve.x1, drawCurve.x2, $0) < t }
        return bezier(drawCurve.y1, drawCurve.y2, u)
    }

    /// The time, 0 to 1, at which the draw reaches `progress`.
    public static func time(for progress: Double) -> Double {
        solve { eased($0) < progress }
    }

    private static func bezier(_ p: Double, _ q: Double, _ u: Double) -> Double {
        3 * p * u * (1 - u) * (1 - u) + 3 * q * u * u * (1 - u) + u * u * u
    }

    private static func solve(isBelow: (Double) -> Bool) -> Double {
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if isBelow(mid) { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }
}
