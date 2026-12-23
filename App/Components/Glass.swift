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
        modifier(ButtonGlass(shape: shape))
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

/// The glass of a round button, close and back: clear, with a rim that catches the light from above. The regular
/// glass turns a flat grey on the dark sheets.
private struct ButtonGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.glassFallback, in: shape)
                .overlay(shape.stroke(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .glassEffect(.clear.interactive(), in: shape)
                .overlay {
                    if preferences.increaseContrast {
                        shape.stroke(Color.borderStrong, lineWidth: 1)
                    } else {
                        shape.stroke(GlassLight.rim, lineWidth: 1)
                    }
                }
        }
    }
}

/// The light on the edge of a glass: from above, with a weaker answer below.
private enum GlassLight {
    static let rim = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.44), location: 0), .init(color: .white.opacity(0.16), location: 0.38),
            .init(color: .white.opacity(0.12), location: 0.62), .init(color: .white.opacity(0.28), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)
    /// A sheet is tall: its light stays on the top edge and its corners.
    static let sheet = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.5), location: 0), .init(color: .white.opacity(0.16), location: 0.12),
            .init(color: .white.opacity(0.14), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)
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
            content.background {
                Color.bgCanvas.opacity(0.6)
                    .overlay {
                        // Half of the line falls outside the sheet, which clips it: 1 pt is left.
                        ConcentricRectangle(corners: .concentric(minimum: .fixed(Radius.sheet)))
                            .stroke(GlassLight.sheet, lineWidth: 2)
                    }
                    .ignoresSafeArea()
            }
        }
    }
}
