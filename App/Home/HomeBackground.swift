import DesignSystem
import SwiftUI

extension View {
    /// Home's light, pinned to the screen: the page and the rewards pass over it and nothing moves it.
    /// - Parameter rewardsTop: Where the rewards rest under the safe area before any scroll, so the light sits
    ///   behind them with or without a line above.
    func homeBackground(rewardsTop: CGFloat) -> some View {
        background(alignment: .top) {
            ZStack(alignment: .top) {
                HeaderLight().ignoresSafeArea()
                // At large text the rewards start under the fold: the light stays on the screen.
                RewardsLight().offset(y: min(rewardsTop, 440) - 66)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// Words with no card of their own: a halo of the canvas travels with them, so they keep AA contrast as they pass
    /// over the light. On the canvas it cannot be seen.
    func readableOverLight() -> some View {
        shadow(color: .bgCanvas, radius: 2).shadow(color: .bgCanvas, radius: 3).shadow(color: .bgCanvas, radius: 5)
            .shadow(color: .bgCanvas, radius: 8)
    }
}

/// The licensed light behind the header (bg2), faded into the canvas, with the scrim that keeps text above it at AA
/// contrast. Positions follow the Figma frame, measured from the top of the screen.
private struct HeaderLight: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        ZStack(alignment: .top) {
            Image("Home/bg2")
                .resizable()
                .scaledToFill()
                .frame(height: 650)
                .clipped()
                .overlay(Color.bgCanvas.opacity(0.72))
                .mask {
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                        startPoint: .top, endPoint: .bottom)
                }

            scrim
                .frame(height: 413)
                .offset(y: 133)
        }
        .opacity(preferences.increaseContrast ? 0.55 : 1)
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var scrim: some View {
        LinearGradient(
            stops: [
                .init(color: Color.bgCanvas.opacity(0), location: 0),
                .init(color: Color.bgCanvas.opacity(0.35), location: 0.25),
                .init(color: Color.bgCanvas.opacity(0.35), location: 0.75),
                .init(color: Color.bgCanvas.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The colour the glass of the rewards bends: the licensed grain, brighter here than on the rest of the page, where the
/// cards rest when Home opens.
private struct RewardsLight: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if !preferences.reduceTransparency {
            Color.clear
                .overlay {
                    ZStack {
                        Image("Home/bg1").resizable().scaledToFill().frame(width: 640, height: 434)
                        // Hard-edged light is what the glass can bend: it breaks where it enters a card.
                        beam.offset(x: -70, y: 30)
                        beam.offset(x: 190, y: -10)
                        beam.offset(x: 420, y: 40)
                    }
                    .offset(y: -13)
                }
                .frame(height: 270)
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0), .init(color: .black.opacity(0.18), location: 0.16),
                            // Held back behind the title, so its words keep AA contrast.
                            .init(color: .black.opacity(0.5), location: 0.34),
                            .init(color: .black, location: 0.44), .init(color: .black, location: 0.62),
                            .init(color: .black.opacity(0.18), location: 0.86), .init(color: .clear, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom)
                }
                .opacity(preferences.increaseContrast ? 0.4 : 0.78)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The narrow end of the light in bg2.
    private var beam: some View {
        Image("Home/bg2")
            .resizable()
            .frame(width: 210, height: 455)
            // Feathered, so the edge of the picture never shows.
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                        .init(color: .black, location: 0.72), .init(color: .clear, location: 0.95),
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                        .init(color: .black, location: 0.7), .init(color: .clear, location: 0.95),
                    ],
                    startPoint: .leading, endPoint: .trailing)
            }
            .rotationEffect(.degrees(14))
            .offset(y: -80)
            .blendMode(.screen)
    }
}

/// The light of Home's header behind a full screen such as the trade result; fainter under Increase Contrast, solid
/// under Reduce Transparency.
struct GrainField: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        ZStack(alignment: .top) {
            Color.bgCanvas
            if !preferences.reduceTransparency { HeaderLight().offset(y: -62) }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
