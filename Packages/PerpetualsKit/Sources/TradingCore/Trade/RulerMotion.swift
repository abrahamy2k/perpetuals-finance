import Foundation

/// The physics of the leverage ruler, one bar per 1X. It follows the finger one to one, stretches past 1X and the
/// market maximum, projects a fling and settles on the nearest whole step with a critically damped spring, so it never
/// overshoots.
public struct RulerMotion: Hashable, Sendable {
    /// Points between two bars.
    public static let step = 36.0
    /// How far a fling carries, in seconds of its speed: the system's normal deceleration.
    static let projection = 0.325
    static let track = 0.35
    static let glide = 0.45

    private enum Mode: Hashable { case still, dragging, settling, gliding }

    public let maximum: Int
    /// Where the needle is, in steps: 1 at 1X, fractional on the way.
    public private(set) var position: Double
    private var velocity = 0.0
    private var target: Double
    private var grabbed = 0.0
    private var mode = Mode.still

    public init(leverage: Int, maximum: Int) {
        self.maximum = max(maximum, 1)
        position = Double(min(max(leverage, 1), self.maximum))
        target = position
    }

    /// The whole step under the needle.
    public var leverage: Int { min(max(Int(position.rounded()), 1), maximum) }
    /// It is moving by itself and needs time.
    public var isMoving: Bool { mode == .settling || mode == .gliding }
    /// The person is choosing with the finger, so every step it passes is a choice. A glide goes to one already made.
    public var isChoosing: Bool { mode == .dragging || mode == .settling }

    /// The finger has moved `points` from where it came down.
    public mutating func drag(points: Double) {
        if mode != .dragging {
            mode = .dragging
            grabbed = position
            velocity = 0
        }
        position = stretched(grabbed - points / Self.step)
    }

    /// The finger lifts at a speed in points per second.
    public mutating func release(pointsPerSecond: Double) {
        guard mode == .dragging else { return }
        velocity = -pointsPerSecond / Self.step
        target = min(max((position + velocity * Self.projection).rounded(), 1), Double(maximum))
        mode = .settling
    }

    /// A chip or the stepper: the ruler travels to a leverage already chosen, or stands there with Reduce Motion.
    public mutating func go(to leverage: Int, animated: Bool) {
        target = Double(min(max(leverage, 1), maximum))
        if animated {
            mode = .gliding
        } else {
            stop()
        }
    }

    public mutating func advance(by seconds: Double) {
        guard isMoving else { return }
        let pull = 2 * Double.pi / (mode == .gliding ? Self.glide : Self.track)
        var left = min(max(seconds, 0), 0.048)
        while left > 0 {
            let slice = min(left, 0.004)
            left -= slice
            velocity += (-pull * pull * (position - target) - 2 * pull * velocity) * slice
            position += velocity * slice
            if abs(position - target) < 0.002, abs(velocity) < 0.02 { return stop() }
        }
    }

    private mutating func stop() {
        position = target
        velocity = 0
        mode = .still
    }

    /// Past either end the ruler gives less and less, up to about one step.
    private func stretched(_ position: Double) -> Double {
        func band(_ over: Double) -> Double { (1 - 1 / (over * 0.55 + 1)) / 0.55 * 0.6 }
        if position < 1 { return 1 - band(1 - position) }
        if position > Double(maximum) { return Double(maximum) + band(position - Double(maximum)) }
        return position
    }
}
