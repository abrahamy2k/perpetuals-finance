import SwiftUI
import UIKit

/// A window over the sheets of the app, for the event at the top of the screen. It never becomes key, so the keyboard
/// and what is being typed under it stay as they are, and it only takes the touches that land on the event.
struct EventWindow<Content: View>: UIViewRepresentable {
    let isActive: Bool
    /// The event, when it may be touched.
    let touchable: CGRect
    let content: Content

    init(isActive: Bool, touchable: CGRect, @ViewBuilder content: () -> Content) {
        self.isActive = isActive
        self.touchable = touchable
        self.content = content()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.update(isActive ? view.window?.windowScene : nil, content, touchable)
    }

    static func dismantleUIView(_ view: UIView, coordinator: EventWindowCoordinator<Content>) {
        coordinator.close()
    }

    func makeCoordinator() -> EventWindowCoordinator<Content> { EventWindowCoordinator() }
}

/// Keeps the window while there is an event to tell in it.
@MainActor
final class EventWindowCoordinator<Content: View> {
    private var window: PassthroughWindow?
    private var host: UIHostingController<Content>?

    func update(_ scene: UIWindowScene?, _ content: Content, _ touchable: CGRect) {
        guard let scene else { return close() }
        if let host {
            host.rootView = content
        } else {
            let host = UIHostingController(rootView: content)
            host.view.backgroundColor = .clear
            let window = PassthroughWindow(windowScene: scene)
            // Over the sheets, under the system's alerts.
            window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
            // The app is always dark.
            window.overrideUserInterfaceStyle = .dark
            window.backgroundColor = .clear
            window.rootViewController = host
            window.isHidden = false
            self.host = host
            self.window = window
        }
        window?.touchable = touchable
    }

    func close() {
        window?.isHidden = true
        window = nil
        host = nil
    }
}

private final class PassthroughWindow: UIWindow {
    var touchable = CGRect.zero

    /// The keyboard belongs to the key window: a tap on the event must not take it from the field under it.
    override var canBecomeKey: Bool { false }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { touchable.contains(point) }
}
