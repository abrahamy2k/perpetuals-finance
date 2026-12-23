import DesignSystem
import SwiftUI

extension View {
    /// The ground of a screen: one field, still, behind everything that scrolls. The four tabs share one, so changing
    /// tab does not move it.
    func screenField() -> some View {
        modifier(ScreenField())
    }
}

private struct ScreenField: ViewModifier {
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
            }
            .coordinateSpace(.named(FieldSpace.name))
    }
}

/// How what scrolls ends at an edge: it fades into the field and not into a flat colour. Solid until `solid`, counted
/// from the edge, then gone.
struct FieldEdge: View {
    let edge: VerticalEdge
    let solid: CGFloat

    var body: some View {
        FieldSlice()
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0), .init(color: .black, location: solid),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
            }
    }
}
