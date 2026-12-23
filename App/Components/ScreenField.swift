import DesignSystem
import SwiftUI

extension View {
    /// The ground of a screen: one field, still, behind everything that scrolls. The four tabs share one, so changing
    /// tab does not move it.
    func screenField(opacity: Double = 1) -> some View {
        modifier(ScreenField(opacity: opacity))
    }
}

private struct ScreenField: ViewModifier {
    let opacity: Double

    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .environment(\.fieldFrame, frame)
            .background {
                FieldGround()
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named(FieldSpace.name))
                    } action: {
                        frame = $0
                    }
                    // The keyboard too: it comes over the field and never resizes it.
                    .ignoresSafeArea()
                    .opacity(opacity)
            }
            .coordinateSpace(.named(FieldSpace.name))
    }
}
