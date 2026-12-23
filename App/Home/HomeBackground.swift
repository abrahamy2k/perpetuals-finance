import DesignSystem
import SwiftUI

/// The licensed background behind the header, faded into the canvas, with the scrim that keeps text above it at AA
/// contrast. It follows the Figma frame, measured from the top of the scroll content (62 pt below the screen top).
struct HomeBackground: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        ZStack(alignment: .top) {
            Image("Home/bg2")
                .resizable()
                .scaledToFill()
                .frame(height: 650)
                .clipped()
                .overlay(Color.bgCanvas.opacity(0.72))
                .mask { fade(solidUntil: 0.55) }
                .offset(y: -62)

            scrim
                .frame(height: 413)
                .offset(y: 39)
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

    private func fade(solidUntil location: CGFloat) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: location),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The second light of Home, behind its markets: it goes where that section goes. A price that falls keeps 4.5 to 1
/// on its brightest part.
struct HomeMarketsLight: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        Image("Home/bg1")
            .resizable()
            .scaledToFill()
            .frame(height: 305)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(Color.bgCanvas.opacity(0.72))
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.35),
                        .init(color: .black, location: 0.65),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .opacity(preferences.increaseContrast ? 0.55 : 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// The grain field (Figma bg1 1441:8716) behind a full screen such as the trade result: bg1 under a
/// canvas scrim that keeps text at AA contrast; stronger under Increase Contrast, solid under Reduce Transparency.
struct GrainField: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        // The same field as Home (bg2 under the canvas tint), so every full screen matches its tone.
        ZStack(alignment: .top) {
            Color.bgCanvas
            if !preferences.reduceTransparency { HomeBackground() }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
