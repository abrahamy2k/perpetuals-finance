import DesignSystem
import SwiftUI

extension View {
    /// The card that carries a reading or needs attention: the same glass as Home's, quieter.
    func glassCard() -> some View {
        lensCard(.reading, cornerRadius: Radius.card)
    }

    /// The calm card for groups of Safe rows: raised, with a hairline rim and no light of its own.
    func quietCard() -> some View {
        modifier(QuietCard())
    }
}

private let cardShape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)

private struct QuietCard: ViewModifier {
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        content
            .background(Color.bgRaised.opacity(preferences.reduceTransparency ? 1 : 0.62), in: cardShape)
            .background(Color.surfaceQuiet, in: cardShape)
            .overlay(
                cardShape.strokeBorder(
                    preferences.increaseContrast ? Color.borderStrong : Color.glassRim,
                    lineWidth: preferences.increaseContrast ? 1 : 0.5))
    }
}
