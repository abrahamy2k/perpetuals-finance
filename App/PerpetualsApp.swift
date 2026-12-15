import SwiftUI

/// Entry point. The interface is built once the design is approved; until then the app
/// launches to an empty window and exists so the stack, signing and CI can be proven.
@main
struct PerpetualsApp: App {
    var body: some Scene {
        WindowGroup {
            EmptyView()
        }
    }
}
