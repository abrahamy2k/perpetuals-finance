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
