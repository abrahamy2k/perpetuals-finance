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

extension View {
    /// Sheets use the system's Liquid Glass sheet material on iOS 26, with the sheet's navy inside it: alone it falls
    /// back to grey. At full height the system makes it opaque, and so is the navy. Under Reduce Transparency they are
    /// the solid sheet colour. An event may be told over any of them, but not while it sends.
    func sheetMaterial(isSending: Bool = false, scrolls: Bool = false) -> some View {
        modifier(SheetMaterial(isSending: isSending, scrolls: scrolls))
    }
}

private struct SheetMaterial: ViewModifier {
    let isSending: Bool
    let scrolls: Bool
    @Environment(\.displayPreferences) private var preferences
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(EventStage.self) private var stage: EventStage?
    @State private var height: CGFloat = 0

    /// The navy inside the glass.
    private static let tint = 0.55

    /// From the top safe area down, as the large size is.
    private var isFullHeight: Bool {
        guard let screen = stage?.screenHeight, screen > 0 else { return typeSize.isAccessibilitySize }
        return typeSize.isAccessibilitySize || height > screen - 100
    }

    func body(content: Content) -> some View {
        // At accessibility sizes every sheet is full height and its text scrolls.
        let sheet = content.coversEvents(isSending: isSending, makesRoom: scrolls || typeSize.isAccessibilitySize)
        if preferences.reduceTransparency {
            sheet.presentationBackground(Color.bgSheet)
        } else {
            sheet
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height + $0.safeAreaInsets.bottom
                } action: {
                    height = $0
                }
                .background {
                    Color.bgSheet.opacity(isFullHeight ? 1 : Self.tint)
                        .ignoresSafeArea()
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isFullHeight)
                }
        }
    }
}
