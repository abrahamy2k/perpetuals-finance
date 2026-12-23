import SwiftUI

/// The press, one response for everything that can be tapped: it gives way 3 pt on each side of its longer edge,
/// whatever its size, in 100 ms, and comes back in 200. With Reduce Motion it dims and does not move.
enum PressFeedback {
    nonisolated static let perSide: CGFloat = 3
    /// A small control never goes under this, or it would look like it is leaving.
    nonisolated static let smallest: CGFloat = 0.94
    static let dim = 0.7

    nonisolated static func scale(_ size: CGSize) -> CGFloat {
        let edge = max(size.width, size.height)
        return edge > 0 ? max(smallest, 1 - 2 * perSide / edge) : 1
    }
}

private struct PressEffect: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shrinks = isPressed && !reduceMotion
        content
            .visualEffect { view, proxy in view.scaleEffect(shrinks ? PressFeedback.scale(proxy.size) : 1) }
            .opacity(isPressed && reduceMotion ? PressFeedback.dim : 1)
            .animation(
                isPressed ? .easeOut(duration: 0.1) : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.2),
                value: isPressed)
    }
}

extension View {
    func pressFeedback(_ isPressed: Bool) -> some View {
        modifier(PressEffect(isPressed: isPressed))
    }
}

/// The label as it is, giving way under the finger. The style of every button that draws itself.
struct PressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressFeedback(configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressButtonStyle {
    static var press: PressButtonStyle { PressButtonStyle() }
}
