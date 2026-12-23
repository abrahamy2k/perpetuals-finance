import DesignSystem
import SwiftUI

extension View {
    /// The card that carries a reading or needs attention (Figma Glass/Card): ink over a light that enters at the top
    /// left and leaves at the bottom right, with the same light on its rim.
    func glassCard() -> some View {
        modifier(GlassCard())
    }

    /// The calm card for groups of Safe rows: raised, with a hairline rim and no light of its own.
    func quietCard() -> some View {
        modifier(QuietCard())
    }

    /// The canvas with the grain glow behind the header of a second level screen (Figma Background, secondary level).
    func glowBackground() -> some View {
        background(alignment: .top) { TopGlow() }
            .background(Color.bgCanvas.ignoresSafeArea())
    }
}

private let cardShape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)

private struct GlassCard: ViewModifier {
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.bgRaised, in: cardShape)
                .overlay(cardShape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .background {
                    cardShape
                        .fill(light(opacity: 0.38))
                        .background(Color.glassCardInk, in: cardShape)
                        .shadow(color: .black.opacity(0.3), radius: 15, y: 10)
                }
                .overlay {
                    if preferences.increaseContrast {
                        cardShape.strokeBorder(Color.borderStrong, lineWidth: 1)
                    } else {
                        cardShape.strokeBorder(light(opacity: 0.8), lineWidth: 1)
                    }
                }
        }
    }

    /// One light for the fill and the rim: strong where it enters, almost gone past the middle, back at the end.
    private func light(opacity: Double) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.8 * opacity), location: 0),
                .init(color: .white.opacity(0.2 * opacity), location: 0.22),
                .init(color: .white.opacity(0.05 * opacity), location: 0.55),
                .init(color: .white.opacity(0.42 * opacity), location: 1),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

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

/// The licensed grain field behind the first third of the screen, faded into the canvas.
private struct TopGlow: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if !preferences.reduceTransparency {
            Color.clear
                .frame(height: 291)
                .overlay(alignment: .top) {
                    Image("Home/bg2").resizable().frame(height: 920).offset(y: -20)
                }
                .clipped()
                .mask { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom) }
                .opacity(preferences.increaseContrast ? 0.24 : 0.42)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
