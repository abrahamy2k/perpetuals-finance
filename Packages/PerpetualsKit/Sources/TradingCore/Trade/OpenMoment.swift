import Foundation

/// The moment a position opens: the distance meter is drawn on the result, from the liquidation line out to the
/// position's distance. One timeline, in milliseconds from when the draw may begin, for the drawing and the haptics.
/// The figure is never part of the travel: it shows once, final, when the marker comes to rest.
public struct OpenMoment: Hashable, Sendable {
    /// The draw waits this long, so its start is seen.
    public static let delay = 100
    static let drawBase = 160.0
    static let drawPerTrack = 420.0
    /// Ease in out cubic: the marker leaves from rest and comes to rest.
    public static let drawCurve = (x1: 0.645, y1: 0.045, x2: 0.355, y2: 1.0)
    /// The marker is at rest, to the eye, once this share of the travel is done.
    static let restAt = 0.985
    /// The figure's fade.
    public static let land = 240
    /// The state word and the rows start this long after the figure.
    static let followAfter = 100
    public static let follow = 200
    /// A threshold tick answers over this long as the marker passes it.
    public static let tick = 280

    /// What happens on the way, in order.
    public enum Event: Hashable, Sendable {
        /// The marker passes a threshold, at this share of the track: a light tick.
        case crossing(Double)
        /// The marker rests and the figure shows: a firm tick.
        case landing
        case following
    }

    public struct Step: Hashable, Sendable {
        public let event: Event
        public let at: Int
    }

    /// Where the marker ends, 0 to 1 on the track from the liquidation line.
    public let fraction: Double
    public let draw: Int
    public let steps: [Step]
    /// Everything is still.
    public let end: Int

    public init(distance: Decimal, rule: RiskRule = .standard) {
        let fraction = Self.share(distance)
        let draw = Int((Self.drawBase + Self.drawPerTrack * fraction).rounded())
        let instant = { (progress: Double) in
            Int((Double(Self.delay) + Double(draw) * Self.time(for: progress)).rounded())
        }
        let landing = instant(Self.restAt)
        var steps = [rule.distanceDangerBelow, rule.distanceCautionBelow]
            .map(Self.share)
            .filter { $0 < fraction }
            .map { Step(event: .crossing($0), at: instant($0 / fraction)) }
        steps.append(Step(event: .landing, at: landing))
        steps.append(Step(event: .following, at: landing + Self.followAfter))
        self.fraction = fraction
        self.draw = draw
        self.steps = steps
        end = max(landing + Self.land, landing + Self.followAfter + Self.follow)
    }

    private static func share(_ distance: Decimal) -> Double {
        NSDecimalNumber(decimal: MeterPosition(gap: distance).fraction).doubleValue
    }

    /// The time, 0 to 1, at which the draw's curve reaches a progress.
    static func time(for progress: Double) -> Double {
        let curve = drawCurve
        let time = { (u: Double) in bezier(curve.x1, curve.x2, u) }
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if bezier(curve.y1, curve.y2, middle) < progress { low = middle } else { high = middle }
        }
        return time((low + high) / 2)
    }

    private static func bezier(_ first: Double, _ second: Double, _ u: Double) -> Double {
        3 * first * u * (1 - u) * (1 - u) + 3 * second * u * u * (1 - u) + u * u * u
    }
}

/// Leaving the result, in milliseconds from the tap. View position: the receipt clears and the reading travels to the
/// card where it will be watched. Done: the receipt lets go and the new row arrives last on Positions.
public enum LeaveMoment {
    public static let out = 120
    public static let travelDelay = 60
    public static let travel = 420
    /// The sheet's curve.
    public static let travelCurve = (x1: 0.32, y1: 0.72, x2: 0.0, y2: 1.0)
    public static let screenDelay = 140
    public static let screen = 240
    public static let rowDelay = 260
    public static let row = 200
    /// Everything has arrived.
    public static let end = 500
}
