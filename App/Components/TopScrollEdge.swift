import DesignSystem
import SwiftUI

extension View {
    /// The top scroll edge of a screen with no navigation bar: content that scrolls under the status bar fades into
    /// the canvas, so it never prints over the clock. At rest nothing is drawn and the screen keeps its background.
    func topScrollEdge() -> some View {
        modifier(TopScrollEdge(coversStatusBar: true))
    }

    /// The same edge for a list under fixed controls: rows fade out under them instead of being cut.
    func topListEdge() -> some View {
        modifier(TopScrollEdge(coversStatusBar: false))
    }

    /// The bottom edge over a pinned bar: while more content waits below, it fades out over 24 pt. At the end of the
    /// content, or when only its bottom padding is left, nothing is drawn.
    func bottomScrollEdge(padding: CGFloat) -> some View {
        modifier(BottomScrollEdge(padding: padding))
    }
}

private struct TopScrollEdge: ViewModifier {
    let coversStatusBar: Bool

    @State private var isScrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, scrolled in
                isScrolled = scrolled
            }
            .overlay(alignment: .top) {
                // Solid behind the clock, then clear 16 pt under the status bar. Over a list, 24 pt, solid to clear.
                LinearGradient(
                    stops: [
                        .init(color: Color.bgCanvas, location: 0),
                        .init(color: Color.bgCanvas, location: coversStatusBar ? 0.6 : 0),
                        .init(color: Color.bgCanvas.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: coversStatusBar ? .top : [])
                .frame(height: coversStatusBar ? 16 : 24)
                .opacity(isScrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: isScrolled)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

private struct BottomScrollEdge: ViewModifier {
    let padding: CGFloat
    @State private var hasMore = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { [padding] geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - padding - 1
            } action: { _, more in
                hasMore = more
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [Color.bgCanvas.opacity(0), Color.bgCanvas], startPoint: .top, endPoint: .bottom
                )
                .frame(height: 24)
                .opacity(hasMore ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: hasMore)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}
