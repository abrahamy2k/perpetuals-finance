import Foundation

/// Sending an order that opens in Danger: it is held until it fills, or asked and then confirmed. Two ways, one rule:
/// nothing is sent unless the person meant it for 700 ms. Times are seconds on one clock.
public enum HoldToSend: Hashable, Sendable {
    case rest
    case holding(since: TimeInterval)
    /// Let go early: nothing was sent, and the button says how it works.
    case short
    case asking(since: TimeInterval)

    /// How long the finger stays down, and how long the question waits before it listens.
    public static let hold: TimeInterval = 0.7
    /// Let go sooner than this and it was a tap: the person wants to act and did not hold, or cannot.
    public static let tap: TimeInterval = 0.3
    /// How long the button explains itself after it was let go early.
    public static let hint: TimeInterval = 1.6
    /// The finger may drift this far outside the button and still hold it.
    public static let drift = 24.0

    public enum Event: Hashable, Sendable {
        case down(at: TimeInterval)
        case up(at: TimeInterval)
        /// The finger left the button, or the system took it.
        case lost
        case filled(at: TimeInterval)
        /// A press that is not a hold: assistive technology, or a tap on the question. An answer counts from when it
        /// began, so one already under way before the question listens is not heard.
        case press(began: TimeInterval, at: TimeInterval)
        case dismissed
        case hintOver
        /// The order changed, or can no longer be sent.
        case changed
    }

    /// The figures stand still while it is held or its question waits.
    public var isPress: Bool {
        switch self {
        case .holding, .asking: true
        case .rest, .short: false
        }
    }

    /// One event. What does not apply leaves the state as it is. Returns true when the order is sent.
    public mutating func handle(_ event: Event) -> Bool {
        switch (event, self) {
        case (.down(let at), .rest), (.down(let at), .short):
            self = .holding(since: at)
        case (.up(let at), .holding(let since)):
            self = at - since < Self.tap ? .asking(since: at) : .short
        case (.lost, .holding):
            self = .short
        case (.filled(let at), .holding(let since)) where at - since >= Self.hold:
            self = .rest
            return true
        case (.press(_, let at), .rest), (.press(_, let at), .short):
            self = .asking(since: at)
        case (.press(let began, _), .asking(let since)) where began - since >= Self.hold:
            self = .rest
            return true
        case (.dismissed, .asking), (.hintOver, .short), (.changed, _):
            self = .rest
        default:
            break
        }
        return false
    }
}
