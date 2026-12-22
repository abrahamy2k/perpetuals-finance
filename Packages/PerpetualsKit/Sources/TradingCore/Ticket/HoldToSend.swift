import Foundation

/// An order that opens in Danger and that a person held, or asked for and confirmed. Only `HoldToSend` makes one, and
/// `OrderFlow` sends no order in Danger without it: a view cannot send one by mistake.
public struct HeldOrder: Hashable, Sendable {
    public let order: OrderPreview

    fileprivate init(order: OrderPreview) {
        self.order = order
    }
}

/// The button that sends an order in Danger. The finger holds it while it fills, and letting go cancels. A tap, a key
/// or assistive technology takes two steps instead: the first asks, the second sends, and the second is heard only once
/// the same pause has passed, so a double tap never sends.
///
/// Every event says which order the button would send now, or none: prices went stale, new figures must be accepted, or
/// the order left Danger. When that is no longer the order the hold or the question began with, it ends there and
/// nothing is sent. Times are milliseconds on any clock that only goes forward.
public struct HoldToSend: Hashable, Sendable {
    /// How long the finger stays down before the order is sent, and how long a question waits before it hears.
    public static let hold = 700
    /// Let go sooner than this and it was a tap: the person wants to act and did not hold, or cannot.
    public static let tap = 300
    /// How long the button explains itself after it was let go early.
    public static let hint = 1_600
    /// The finger may drift this far outside the button and still hold it, in points.
    public static let drift = 24.0

    public enum Phase: Hashable, Sendable {
        case rest
        case holding(OrderPreview, since: Int)
        /// Let go before it filled: "Hold until it fills".
        case short(since: Int)
        case asking(OrderPreview, since: Int)
    }

    public enum Event: Hashable, Sendable {
        /// The finger lands.
        case pressed
        /// The finger lifts on the button.
        case released
        /// The finger drifts away, or the system takes the touch: a call, the app leaving the screen.
        case lost
        /// A press with no finger: a key, VoiceOver, Switch Control.
        case activated
        /// A press anywhere else.
        case dismissed
        /// Time passed.
        case tick
        /// The order the button would send may have changed.
        case changed
    }

    public private(set) var phase = Phase.rest
    /// The finger is down on the question, to answer it.
    private var isAnswering = false

    public init() {}

    /// Applies an event. Returns the order to send, or `nil`: only a hold that filled or a question that was answered
    /// after its pause ever returns one.
    public mutating func handle(_ event: Event, order: OrderPreview?, at time: Int) -> HeldOrder? {
        guard let order, order.assessment.state == .danger else {
            rest()
            return nil
        }
        switch phase {
        case .holding(let held, let since):
            guard held == order else { return end() }
            return holding(event, order, since: since, at: time)
        case .asking(let asked, let since):
            guard asked == order else { return end() }
            return asking(event, order, since: since, at: time)
        case .short(let since):
            if event == .tick, time - since >= Self.hint { rest() }
            begin(event, order, at: time)
        case .rest:
            begin(event, order, at: time)
        }
        return nil
    }

    private mutating func begin(_ event: Event, _ order: OrderPreview, at time: Int) {
        switch event {
        case .pressed: phase = .holding(order, since: time)
        case .activated: phase = .asking(order, since: time)
        case .released, .lost, .dismissed, .tick, .changed: break
        }
    }

    private mutating func holding(_ event: Event, _ order: OrderPreview, since: Int, at time: Int) -> HeldOrder? {
        switch event {
        case .tick:
            return time - since >= Self.hold ? send(order) : nil
        case .released:
            phase = time - since < Self.tap ? .asking(order, since: time) : .short(since: time)
        case .lost, .dismissed:
            phase = .short(since: time)
        case .pressed, .activated, .changed:
            break
        }
        return nil
    }

    private mutating func asking(_ event: Event, _ order: OrderPreview, since: Int, at time: Int) -> HeldOrder? {
        let isListening = time - since >= Self.hold
        switch event {
        case .pressed:
            // An answer that began before the question was heard is not one.
            isAnswering = isListening
        case .released:
            if isAnswering { return send(order) }
        case .activated:
            if isListening { return send(order) }
        case .lost:
            isAnswering = false
        case .dismissed:
            rest()
        case .tick, .changed:
            break
        }
        return nil
    }

    private mutating func send(_ order: OrderPreview) -> HeldOrder {
        rest()
        return HeldOrder(order: order)
    }

    private mutating func end() -> HeldOrder? {
        rest()
        return nil
    }

    private mutating func rest() {
        phase = .rest
        isAnswering = false
    }
}
