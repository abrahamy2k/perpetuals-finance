import SwiftUI

/// The accessibility display settings the screens adapt to: the system's, or forced on at launch.
struct DisplayPreferences: Equatable {
    var increaseContrast = false
    var reduceTransparency = false
}

extension EnvironmentValues {
    @Entry var displayPreferences = DisplayPreferences()
    /// True while prices are Stale or the feed failed: every write reads it, including open sheets.
    @Entry var pricesStale = false
    /// Scroll space under the content while a confirmation banner shows: banner height plus 8 pt, else 0.
    /// Applied to scroll content only, so nothing on the screen moves when a banner comes or goes (v2.4).
    @Entry var bannerSpace: CGFloat = 0
}

/// Reads the system settings and merges them with what the launch configuration forces on.
struct DisplayPreferencesReader<Content: View>: View {
    let forced: DisplayPreferences
    @ViewBuilder let content: Content

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency

    var body: some View {
        content.environment(
            \.displayPreferences,
            DisplayPreferences(
                increaseContrast: forced.increaseContrast || contrast == .increased,
                reduceTransparency: forced.reduceTransparency || systemReduceTransparency
            )
        )
    }
}

extension View {
    /// Adds the banner's scroll space to this scroll view's content, never to the screen around it.
    func bannerScrollSpace() -> some View {
        modifier(BannerScrollSpace())
    }
}

private struct BannerScrollSpace: ViewModifier {
    @Environment(\.bannerSpace) private var space

    func body(content: Content) -> some View {
        content.contentMargins(.bottom, space, for: .scrollContent)
    }
}
