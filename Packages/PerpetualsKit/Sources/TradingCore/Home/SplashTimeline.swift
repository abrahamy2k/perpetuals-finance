import Foundation

/// The splash, in milliseconds. The system shows the field alone while the app starts and the app goes on from the
/// same picture: the mark eases in, rests, then the splash leaves while Home's blocks come in.
public enum SplashTimeline {
    public static let markDelay = 150
    public static let mark = 600
    public static let rest = 400
    /// Prices that take longer than this get a line under the mark.
    public static let slowLine = 2_000
    /// The splash leaves while Home comes in.
    public static let handOver = 320

    /// How long it is on screen at the least: the mark in, then at rest. Without motion it is simply there, then rests.
    public static func seen(reduceMotion: Bool) -> Int {
        reduceMotion ? rest : markDelay + mark + rest
    }
}

/// Home's entrance from the splash: its blocks in reading order, the dock last. Each rises 8 pt and fades in, once.
public enum HomeEntrance: Int, CaseIterable, Sendable {
    case balance
    case actions
    case risk
    case rewards
    case movers
    case banner
    case markets
    case dock

    public static let rise = 360
    public static let apart = 50
    public static let distance = 8

    /// When this block starts, after the hand over begins.
    public var delay: Int { rawValue * Self.apart }

    /// Everything has landed.
    public static var end: Int { (allCases.map(\.delay).max() ?? 0) + rise }
}
