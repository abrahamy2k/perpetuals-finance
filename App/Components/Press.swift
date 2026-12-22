import SwiftUI
import TradingCore
import UIKit

/// The one response of everything that can be pressed: it gives way 3 pt on each side and comes back. It lets go when
/// the page scrolls or the finger leaves, as the system's own buttons do. The dock keeps the response of its glass.
struct PressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .givesWay(configuration.isPressed)
    }
}

extension View {
    /// Gives way while it is pressed.
    func givesWay(_ isPressed: Bool) -> some View {
        modifier(GivesWay(isPressed: isPressed))
    }
}

private struct GivesWay: ViewModifier {
    let isPressed: Bool

    @State private var isIn = false
    @State private var began = Date.distantPast
    @State private var release: Task<Void, Never>?
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .visualEffect { [scales = isIn && !reduceMotion] effect, proxy in
                let side = Double(max(proxy.size.width, proxy.size.height))
                return effect.scaleEffect(scales ? CGFloat(PressResponse.scale(longestSide: side)) : 1)
            }
            .opacity(isIn && reduceMotion ? PressResponse.dimmed : 1)
            // The target keeps its size while what is drawn gives way: a finger on the edge stays on the button.
            .contentShape(Rectangle())
            .onChange(of: isPressed) { _, pressed in
                if pressed { press() } else { letGo() }
            }
    }

    private func press() {
        release?.cancel()
        began = Date()
        withAnimation(reduceMotion ? nil : .easeOut(duration: Double(PressResponse.inward) / 1_000)) { isIn = true }
    }

    private func letGo() {
        let wait = PressResponse.wait(afterPressOf: Int(Date().timeIntervalSince(began) * 1_000))
        release = Task {
            try? await Task.sleep(for: .milliseconds(wait))
            guard !Task.isCancelled else { return }
            let seconds = Double(PressResponse.outward) / 1_000
            withAnimation(reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: seconds)) { isIn = false }
        }
    }
}

/// Taps under the finger. The system drops them when its haptics are off.
@MainActor
enum Haptics {
    /// An action follows: open, close, set, add margin, done. Nothing for what only moves around.
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }

    /// The action of a button that acts, with its tap. It is felt on release, when the action runs, and not on a press
    /// that was taken back.
    static func acting(_ action: @escaping () -> Void) -> () -> Void {
        {
            light()
            action()
        }
    }

    /// It happened.
    static func firm() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
}
