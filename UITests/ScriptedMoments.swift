import XCTest

/// Calls a scripted moment as soon as the test has reached the place it is about, instead of waiting for its second.
/// App/Shell/ScriptedMoment.swift listens, in a debug build only. If the call were lost, the moment would still play at
/// the second in the launch arguments, which every wait here allows for.
enum ScriptedMoment: String {
    /// `-fixture-move`
    case move
    /// `-late-liquidation`
    case liquidation
    /// `-stale-after`
    case stale
    /// `-resolve-after`: the answer to an unknown write.
    case answer

    func play() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: ("com.abrahamux.perpetuals.scripted." + rawValue) as CFString),
            nil,
            nil,
            true
        )
    }
}
