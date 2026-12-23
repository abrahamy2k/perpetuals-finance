import Foundation

/// Where an event is told. Over the tabs it has its place at the bottom. While a sheet or a result covers them it is
/// told over it, at the top of the screen, as long as it hides neither a title nor a button, and it waits while
/// something is being sent.
public struct EventPlaces: Hashable, Sendable {
    /// What covers the tabs.
    public enum Cover: Hashable, Sendable {
        /// From the bottom of the screen. One that scrolls can move its content down.
        case sheet(height: Double, makesRoom: Bool)
        /// The whole screen, with its title starting here.
        case screen(titleTop: Double)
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

    /// Whether an event that ends this far down may be told now, over what covers the tabs.
    public func isTold(endingAt bottom: Double, screenHeight: Double) -> Bool {
        guard let front = entries.last, bottom > 0, screenHeight > 0, !entries.contains(where: \.isBusy) else {
            return false
        }
        if case .sheet(_, makesRoom: true) = front.cover { return true }
        return top(front.cover, screenHeight) >= bottom + Self.gap
    }

    /// How far the content of a sheet moves down for an event told over it.
    public func room(for id: String, endingAt bottom: Double, screenHeight: Double) -> Double {
        guard let front = entries.last, front.id == id, case .sheet(_, makesRoom: true) = front.cover,
            isTold(endingAt: bottom, screenHeight: screenHeight)
        else { return 0 }
        return max(0, bottom + Self.gap - top(front.cover, screenHeight))
    }

    private func top(_ cover: Cover, _ screenHeight: Double) -> Double {
        switch cover {
        case .sheet(let height, _): screenHeight - height - Self.float
        case .screen(let titleTop): titleTop
        }
    }
}
