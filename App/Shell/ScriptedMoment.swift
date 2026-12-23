import Foundation

/// The scripted moments of a visit. Each plays at its second. A UI test can ask for it sooner, once it has reached the
/// place it is about, so no test waits for the clock.
///
/// Only a debug build listens. In what ships there is nothing but the seconds.
enum ScriptedMoment: String, CaseIterable, Sendable {
    /// `-fixture-move`
    case move
    /// `-late-liquidation`
    case liquidation
    /// `-stale-after`
    case stale
    /// `-resolve-after`: the answer to an unknown write.
    case answer

    /// Returns when the moment comes.
    func wait(_ seconds: Int) async {
        #if DEBUG
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end, !Task.isCancelled {
            if await ScriptedMomentRequests.shared.take(self) { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
        #else
        try? await Task.sleep(for: .seconds(seconds))
        #endif
    }
}

#if DEBUG
/// What the tests have asked for and has not played yet.
private actor ScriptedMomentRequests {
    static let shared = ScriptedMomentRequests()
    private var asked: [ScriptedMoment: Int] = [:]

    func ask(for moment: ScriptedMoment) {
        asked[moment, default: 0] += 1
    }

    func take(_ moment: ScriptedMoment) -> Bool {
        let times = asked[moment, default: 0]
            guard times > 0 else { return false }
        asked[moment] = times - 1
        return true
    }
}

extension ScriptedMoment {
    /// The name a test calls it by, from its own process. The same as in UITests/ScriptedMoments.swift.
    private static let prefix = "com.abrahamux.perpetuals.scripted."

    static func listen() {
        for moment in allCases {
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                nil,
                { _, _, name, _, _ in
                    guard let name else { return }
                    ScriptedMoment.heard(name.rawValue as String)
                },
                (prefix + moment.rawValue) as CFString,
                nil,
                .deliverImmediately
            )
        }
    }

    private static func heard(_ name: String) {
        guard let moment = ScriptedMoment(rawValue: String(name.dropFirst(prefix.count))) else { return }
        Task { await ScriptedMomentRequests.shared.ask(for: moment) }
    }
}
#endif
