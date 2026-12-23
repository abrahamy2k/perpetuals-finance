import Foundation

/// A line that tells what happened, at the foot of a screen or over a sheet.
public struct Notice: Identifiable, Hashable, Sendable {
    public enum Tone: Hashable, Sendable {
        case confirmation
        /// A pending write that did not go through.
        case outcome
        /// Something nobody asked for just now.
        case event
        /// An order the account could not fill.
        case cancelled
        case liquidated
    }

    /// Counts up, so a repeat of the same words is another notice.
    public let id: Int
    public let text: String
    public let tone: Tone
    /// What an event opens.
    public let positionID: String?

    /// Events stay until they are tapped or dismissed.
    public var holdSeconds: Int? {
        switch tone {
        case .confirmation: 4
        case .outcome: 6
        case .event, .cancelled, .liquidated: nil
        }
    }
}

/// The notices that wait, one shown at a time. A confirmation takes the place of the one before it and waits for the
/// events, which are read in order; a liquidation goes first.
public struct NoticeQueue: Hashable, Sendable {
    private var waiting: [Notice] = []
    private var serial = 0

    public init() {}

    public var current: Notice? { waiting.first }

    public mutating func add(_ text: String, _ tone: Notice.Tone, positionID: String? = nil) {
        serial += 1
        let notice = Notice(id: serial, text: text, tone: tone, positionID: positionID)
        waiting.removeAll { $0.holdSeconds != nil }
        if tone == .liquidated {
            waiting.insert(notice, at: waiting.firstIndex { $0.tone != .liquidated } ?? waiting.endIndex)
        } else {
            waiting.append(notice)
        }
    }

    public mutating func remove(_ id: Int) {
        waiting.removeAll { $0.id == id }
    }

    /// What it tells has been seen somewhere else.
    public mutating func removeAll(positionID: String?) {
        waiting.removeAll { $0.positionID != nil && (positionID == nil || $0.positionID == positionID) }
    }
}
