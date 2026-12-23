import DesignSystem
import SwiftUI

extension View {
    /// The top scroll edge of a screen with no navigation bar: content that scrolls under the status bar fades into
    /// the canvas, so it never prints over the clock. At rest nothing is drawn and the screen keeps its background.
    /// With a title, the same word shows small and centred once the large one has gone; it is drawn, not read.
    func topScrollEdge(title: String? = nil) -> some View {
        modifier(TopScrollEdge(coversStatusBar: true, title: title))
    }

    /// The same edge for a list under fixed controls: rows fade out under them instead of being cut.
    func topListEdge() -> some View {
        modifier(TopScrollEdge(coversStatusBar: false, title: nil))
    }
}

private struct TopScrollEdge: ViewModifier {
    let coversStatusBar: Bool
    let title: String?

    @State private var isScrolled = false
    @State private var isTitleGone = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, scrolled in
                isScrolled = scrolled
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 50
            } action: { _, gone in
                isTitleGone = gone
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
                .frame(height: !coversStatusBar ? 24 : isTitleGone && title != nil ? 44 : 16)
                .opacity(isScrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: isScrolled)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                if let title {
                    Text(title).textStyle(.titleSheet).foregroundStyle(Color.textPrimary)
                        .opacity(isTitleGone ? 1 : 0)
                        .animation(.easeOut(duration: 0.18), value: isTitleGone)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}
