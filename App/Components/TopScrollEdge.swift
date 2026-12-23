import DesignSystem
import SwiftUI

extension View {
    /// The top scroll edge of a screen with no navigation bar: content that scrolls under the status bar fades into
    /// the canvas, so it never prints over the clock. At rest nothing is drawn and the screen keeps its background.
    func topScrollEdge() -> some View {
        modifier(TopScrollEdge())
    }

    /// The top edge of a tab with a large title. Once the title has scrolled away the same word shows small and centred
    /// over the edge. It is drawn, not read: the large title stays the only heading.
    func titleScrollEdge(_ title: String, isQuiet: Bool = false) -> some View {
        modifier(TitleScrollEdge(title: title, isQuiet: isQuiet))
    }

    /// The bottom edge over a pinned bar: while more content waits below, it fades out over 24 pt. At the end of the
    /// content, or when only its bottom padding is left, nothing is drawn.
    func bottomScrollEdge(padding: CGFloat) -> some View {
        modifier(BottomScrollEdge(padding: padding))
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

/// The large title of a tab's own screen, on the margin. It wraps at large text sizes and scrolls with the content.
struct ScreenTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .textStyle(.titleLevelOne)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            // The small one over the edge has the same words.
            .accessibilityIdentifier("screen.title")
    }
}

private struct TitleScrollEdge: ViewModifier {
    let title: String
    let isQuiet: Bool

    @State private var isGone = false
    @ScaledMetric(relativeTo: .title) private var titleHeight: CGFloat = 34
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // The title starts 8 pt down and its style stops growing at 60 pt of line.
        let end = Spacing.s8 + min(titleHeight, 60)
        let isShown = isGone && !isQuiet
        content
            .topScrollEdge()
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > end
            } action: { _, gone in
                isGone = gone
            }
            .overlay(alignment: .top) {
                Text(title)
                    .textStyle(.titleSheet)
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(alignment: .top) { band }
                    .opacity(isShown ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isShown)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }

    private var band: some View {
        LinearGradient(
            stops: [
                .init(color: Color.bgCanvas, location: 0),
                .init(color: Color.bgCanvas, location: 0.85),
                .init(color: Color.bgCanvas.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea(edges: .top)
        .frame(height: 60)
    }
}
