import SwiftUI

/// Entry point. A visit opens on the splash, gets its prices and goes on to Home.
@main
struct PerpetualsApp: App {
    private let configuration = LaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)

    init() {
        #if DEBUG
        ScriptedMoment.listen()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            StartView(configuration: configuration)
        }
    }
}
