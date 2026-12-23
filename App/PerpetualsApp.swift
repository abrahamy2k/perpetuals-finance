import DesignSystem
import SwiftUI

/// Entry point. Registers the bundled Archivo font, then shows the app shell.
@main
struct PerpetualsApp: App {
    @State private var portfolio = Portfolio()

    init() {
        Archivo.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(portfolio)
        }
    }
}
