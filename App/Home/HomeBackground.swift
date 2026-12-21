import DesignSystem
import SwiftUI

/// Abraham's licensed backgrounds: Bg2 behind the header, bg1 behind the middle of the page,
/// faded into the canvas, with the scrims that keep text above them at AA contrast. Positions follow
/// the Figma frame, measured from the top of the scroll content (62 pt below the screen top).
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

            Image("Home/bg1")
                .resizable()
                .scaledToFill()
                .frame(height: 305)
                .clipped()
                .overlay(Color.bgCanvas.opacity(0.5))
                .mask { fade(solidUntil: 0.35, fadesIn: true) }
                .offset(y: 942)

            scrim
                .frame(height: 413)
                .offset(y: 71)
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

    private func fade(solidUntil location: CGFloat, fadesIn: Bool = false) -> LinearGradient {
        var stops: [Gradient.Stop] = []
        if fadesIn { stops.append(.init(color: .clear, location: 0)) }
        stops.append(.init(color: .black, location: fadesIn ? location : 0))
        stops.append(.init(color: .black, location: fadesIn ? 1 - location : location))
        stops.append(.init(color: .clear, location: 1))
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }
}

/// The grain field (Figma bg1 1441:8716) behind a full screen such as the trade result: Abraham's bg1 under a
/// canvas scrim that keeps text at AA contrast; stronger under Increase Contrast, solid under Reduce Transparency.
struct GrainField: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        ZStack {
            Color.bgCanvas
            if !preferences.reduceTransparency {
                Image("Home/bg1")
                    .resizable()
                    .scaledToFill()
                    .overlay(Color.bgCanvas.opacity(preferences.increaseContrast ? 0.8 : 0.6))
                    .clipped()
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
