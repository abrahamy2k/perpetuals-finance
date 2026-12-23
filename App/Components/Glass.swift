import DesignSystem
import SwiftUI

extension View {
    /// Native Liquid Glass for the dock and the + button. With Reduce Transparency it becomes an
    /// opaque surface with a solid edge; with Increase Contrast the rim gets stronger.
    func dockGlass<S: Shape>(in shape: S) -> some View {
        modifier(DockGlass(shape: shape, tint: .glassTint))
    }

    /// The same glass without the tint, for the round close and back buttons.
    func roundGlass<S: Shape>(in shape: S) -> some View {
        modifier(DockGlass(shape: shape, tint: nil))
    }
}

private struct DockGlass<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.glassFallback, in: shape)
                .overlay(shape.stroke(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .glassEffect(.regular.tint(tint).interactive(), in: shape)
                .overlay(
                    shape.stroke(
                        preferences.increaseContrast ? Color.borderStrong : Color.glassRim,
                        lineWidth: preferences.increaseContrast ? 1 : 0.5
                    )
                )
        }
    }
}

extension View {
    /// Sheets use the system's Liquid Glass sheet material on iOS 26. Under Reduce Transparency they are
    /// the solid sheet colour.
    func sheetMaterial() -> some View {
        modifier(SheetMaterial())
    }
}

private struct SheetMaterial: ViewModifier {
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content.presentationBackground(Color.bgSheet)
        } else {
            // The ink of the sheet over the system's glass, so what is behind stays behind.
            content.background(Color.bgCanvas.opacity(0.6).ignoresSafeArea())
        }
    }
}
