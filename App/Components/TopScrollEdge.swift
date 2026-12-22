import DesignSystem
import SwiftUI

extension View {
    /// The top scroll edge of a screen with no navigation bar: content that scrolls under the status bar fades into
    /// the canvas, so it never prints over the clock. At rest nothing is drawn and the screen keeps its background.
    func topScrollEdge() -> some View {
        modifier(TopScrollEdge())
    }
}

private struct TopScrollEdge: ViewModifier {
    @State private var isScrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, scrolled in
                isScrolled = scrolled
            }
            .overlay(alignment: .top) {
                // Solid behind the clock, then clear 16 pt under the status bar.
                LinearGradient(
                    stops: [
                        .init(color: Color.bgCanvas, location: 0),
                        .init(color: Color.bgCanvas, location: 0.6),
                        .init(color: Color.bgCanvas.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: .top)
                .frame(height: 16)
                .opacity(isScrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: isScrolled)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}
