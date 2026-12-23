import Foundation

/// Where an event is told. Over the tabs it has its place at the bottom. While a sheet or a result covers them it is
/// told over it, at the top of the screen, as long as it hides neither a title nor a button. A liquidation does not
/// wait for room: it may cover the title. All wait while something is being sent or an opening is drawn.
public struct EventPlaces: Hashable, Sendable {
    /// What covers the tabs.
    public enum Cover: Hashable, Sendable {
        /// From the bottom of the screen. One that scrolls can move its content down.
        case sheet(height: Double, makesRoom: Bool)
        /// The whole screen, with its title starting here. It scrolls too.
        case screen(titleTop: Double)

        var canMakeRoom: Bool {
            switch self {
            case .sheet(_, let makesRoom): makesRoom
            case .screen: true
            }
        }
    }

    private struct Entry: Hashable, Sendable {
        let id: String
        var cover: Cover
        var isBusy: Bool
    }

    /// Between the event and what is under it.
    public static let gap: Double = 8
    /// A sheet that is not full height may float this far from the bottom.
    static let float: Double = 8

    /// The most that what scrolls gives, as a share of the screen: at the largest text an event takes several lines,
    /// and under it there is still something to read over the buttons.
    static let mostRoom: Double = 0.3

    private var entries: [Entry] = []

    public init() {}

    public var isCovered: Bool { !entries.isEmpty }

    /// The last one to come is in front.
    ///
    /// - Parameter isBusy: something is being sent, or drawn once: nothing may come over it.
    public mutating func set(_ cover: Cover, isBusy: Bool, for id: String) {
        let entry = Entry(id: id, cover: cover, isBusy: isBusy)
        if let index = entries.firstIndex(where: { $0.id == id }) {
            entries[index] = entry
        } else {
            entries.append(entry)
        }
    }

    public mutating func remove(_ id: String) { entries.removeAll { $0.id == id } }

    /// How an event is told now over what covers the tabs.
    public enum Telling: Hashable, Sendable {
        case waits
        case whole
        /// With no room for it: small, over the title until it is dismissed.
        case tight
    }

    /// - Parameters:
    ///   - bottom: how far down the event ends when it is told whole.
    ///   - cannotWait: a liquidation finds a place where any other event would wait for room.
    public func telling(endingAt bottom: Double, screenHeight: Double, cannotWait: Bool) -> Telling {
        guard let front = entries.last, bottom > 0, screenHeight > 0, !entries.contains(where: \.isBusy) else {
            return .waits
        }
        let missing = missing(for: front.cover, bottom, screenHeight)
        if missing <= 0 || (front.cover.canMakeRoom && missing <= Self.mostRoom * screenHeight) { return .whole }
        return cannotWait ? .tight : .waits
    }

    /// How far the content under it moves down for an event told whole over it.
    public func room(for id: String, endingAt bottom: Double, screenHeight: Double) -> Double {
        guard let front = entries.last, front.id == id, front.cover.canMakeRoom,
            telling(endingAt: bottom, screenHeight: screenHeight, cannotWait: false) == .whole
        else { return 0 }
        return max(0, missing(for: front.cover, bottom, screenHeight))
    }

    private func missing(for cover: Cover, _ bottom: Double, _ screenHeight: Double) -> Double {
        bottom + Self.gap - top(cover, screenHeight)
    }

    private func top(_ cover: Cover, _ screenHeight: Double) -> Double {
        switch cover {
        case .sheet(let height, _): screenHeight - height - Self.float
        case .screen(let titleTop): titleTop
        }
    }
}
