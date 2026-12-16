import DesignSystem
import SwiftUI

extension View {
    /// Native Liquid Glass for the dock and the + button only. With Reduce Transparency it becomes an
    /// opaque surface with a solid edge; with Increase Contrast the rim gets stronger.
    func dockGlass<S: Shape>(in shape: S) -> some View {
        modifier(DockGlass(shape: shape))
    }
}

private struct DockGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.glassFallback, in: shape)
                .overlay(shape.stroke(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .glassEffect(.regular.tint(.glassTint).interactive(), in: shape)
                .overlay(
                    shape.stroke(
                        preferences.increaseContrast ? Color.borderStrong : Color.glassRim,
                        lineWidth: preferences.increaseContrast ? 1 : 0.5
                    )
                )
        }
    }
}
