import SwiftUI

/// Entry point. Home opens on the demo account with a balance; the other screens follow in the build order.
@main
struct PerpetualsApp: App {
    private let configuration = LaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)

    var body: some Scene {
        WindowGroup {
            RootView(configuration: configuration)
        }
    }
}
