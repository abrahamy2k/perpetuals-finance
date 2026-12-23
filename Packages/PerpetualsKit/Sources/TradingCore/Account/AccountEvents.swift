import Foundation

/// Something that happened to the account by itself: the system ended a position, or a resting limit reached its price.
public enum AccountEvent: Identifiable, Hashable, Sendable {
    case away(AwayEvent)
    case limit(LimitEvent)

    public var id: String {
        switch self {
        case .away(let event): "away-\(event.id)"
        case .limit(let event): "limit-\(event.id)"
        }
    }

    public var text: String {
        switch self {
        case .away(let event): event.bannerText
        case .limit(let event): event.text
        }
    }

    /// Where a tap goes; `nil` for a limit that opened nothing.
    public var positionID: String? {
        switch self {
        case .away(let event): event.id
        case .limit(let event): event.positionID
        }
    }
}

/// The events waiting to be told, one at a time in the order they happened. Each stays until it is seen, and none
/// takes the place of another.
public struct EventQueue: Hashable, Sendable {
    private var waiting: [AccountEvent] = []

    public init() {}

    public var current: AccountEvent? { waiting.first }

    public mutating func add(_ event: AccountEvent) { waiting.append(event) }

    public mutating func dismissCurrent() {
        if !waiting.isEmpty { waiting.removeFirst() }
    }

    /// An ending seen somewhere else, or all of them, has nothing left to tell. Limits keep their place.
    public mutating func removeAway(_ positionID: String?) {
        waiting.removeAll { event in
            guard case .away(let away) = event else { return false }
            return positionID == nil || away.id == positionID
        }
    }
}
