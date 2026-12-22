import Foundation

/// A position the person closed in full, in milliseconds. On its detail, from the moment the close is confirmed: the
/// line of its distance fades, then the rest, and the summary takes its place. On Positions, after that: its row is
/// still there while the screen comes into view, fades, and the list settles while its result arrives in History.
public enum ClosedMoment {
    public static let lineDelay = 140
    public static let line = 200
    public static let restDelay = 340
    public static let rest = 120
    public static let summaryDelay = 460
    public static let summary = 200

    public static let seen = 300
    public static let row = 140
    public static let settle = 240
    public static let resultDelay = 120
    public static let result = 200

    /// Closed in part: size, margin and result show their new value once.
    public static let partDelay = 180
    public static let part = 240
}
