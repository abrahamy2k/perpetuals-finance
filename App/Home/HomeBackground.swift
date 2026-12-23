import DesignSystem
import SwiftUI

extension View {
    /// Home's light, pinned to the screen: the page and the rewards pass over it and nothing moves it.
    func homeBackground() -> some View {
        background(alignment: .top) { HomeHeaderLight() }
    }
}

/// The canvas alone under Reduce Transparency, as on the other screens.
private struct HomeHeaderLight: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if !preferences.reduceTransparency { HeaderLight().ignoresSafeArea() }
    }
}

/// The one light of Home (Figma BG / top): the licensed picture at 25%, faded into the canvas by 621 pt, under the
/// scrim that runs from the header to the rewards. Measured from the top of the screen.
private struct HeaderLight: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
                .frame(height: 650)
                .overlay { LightImage.homeTop.resizable().scaledToFill() }
                .clipped()
            scrim
                .frame(height: 439)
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
                .init(color: Color.bgCanvas.opacity(0.35), location: 0.116),
                .init(color: Color.bgCanvas.opacity(0.35), location: 0.884),
                .init(color: Color.bgCanvas.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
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

/// The pictures of light the screens and the glass draw, decoded once and kept. Asked for by name, a compressed picture
/// may be decoded again each time a view that draws it changes, and Home changes with every price and every scroll.
enum LightImage {
    static let homeTop = decoded("Home/field-top")
    static let glow = decoded("Home/bg2")

    private static func decoded(_ name: String) -> Image {
        guard let picture = UIImage(named: name)?.preparingForDisplay() else { return Image(name) }
        return Image(uiImage: picture)
    }
}
