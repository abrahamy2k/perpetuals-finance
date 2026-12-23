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
    /// False only while the splash is on: Home's blocks wait under it and come in when it leaves.
    @Entry var hasEntered = true
    /// Reduce Motion: the system's, or forced on at launch. Every movement reads it.
    @Entry var reducesMotion = false
    /// risk/danger for the current contrast: heat/500, or heat/400 under Increase Contrast. Every Danger glyph,
    /// word, line and track reads this; no view uses the colour directly (scripts/check-danger-colour.sh).
    @Entry var dangerColor = Color.riskDanger
    /// Scroll space under the content while a confirmation banner shows: banner height plus 8 pt, else 0.
    /// Applied to scroll content only, so nothing on the screen moves when a banner comes or goes.
    @Entry var bannerSpace: CGFloat = 0
    /// Where the field of this screen is, in its own coordinates. Empty in a sheet, which stands on its own material.
    @Entry var fieldFrame = CGRect.zero
}

/// Reads the system settings and merges them with what the launch configuration forces on.
struct DisplayPreferencesReader<Content: View>: View {
    let forced: DisplayPreferences
    @ViewBuilder let content: Content

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency

    var body: some View {
        let increaseContrast = forced.increaseContrast || contrast == .increased
        content
            .environment(
                \.displayPreferences,
                DisplayPreferences(
                    increaseContrast: increaseContrast,
                    reduceTransparency: forced.reduceTransparency || systemReduceTransparency
                )
            )
            .environment(\.dangerColor, increaseContrast ? .riskDangerIncreasedContrast : .riskDanger)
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
