import DesignSystem
import SwiftUI

extension View {
    /// The one glass of Home's cards, the rewards and the banner. `words` says which side of the card they are on.
    /// `isBelowLight` is for a card that rests under the end of Home's light, where there is nothing left to bend.
    func lensGlass(cornerRadius: CGFloat, words: LensWords, isBelowLight: Bool = false) -> some View {
        modifier(
            LensGlass(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), words: words,
                isBelowLight: isBelowLight))
    }
}

/// The side of a card its words are on: the ink lies under them, and the glass is clear around the picture and at the
/// edges. It is what keeps the words over 4.5 to 1 wherever the card stops, up to the brightest part of the light.
enum LensWords {
    case leading
    case trailing
    /// Over all of it, on a card with no picture.
    case across

    fileprivate struct Ink {
        let location: CGFloat
        let opacity: Double
        /// With Increase Contrast.
        var strong: Double { opacity == 0 ? 0 : 0.76 }
    }

    fileprivate var ink: [Ink] {
        switch self {
        case .leading:
            [
                Ink(location: 0, opacity: 0), Ink(location: 0.04, opacity: 0), Ink(location: 0.14, opacity: 0.55),
                Ink(location: 0.62, opacity: 0.55), Ink(location: 0.78, opacity: 0), Ink(location: 1, opacity: 0),
            ]
        case .across:
            [
                Ink(location: 0, opacity: 0), Ink(location: 0.04, opacity: 0.55), Ink(location: 0.96, opacity: 0.55),
                Ink(location: 1, opacity: 0),
            ]
        case .trailing:
            [
                Ink(location: 0.15, opacity: 0), Ink(location: 0.42, opacity: 0.62),
                Ink(location: 0.9, opacity: 0.62), Ink(location: 1, opacity: 0),
            ]
        }
    }
}

/// Thick clear glass (Figma Glass: refraction 95, depth 100, dispersion 100, frost 0). The system glass does not say
/// how much it bends, so the card draws Home's light itself, through a lens, from where it stands on the screen. A
/// light ink stands only under the words, and the rim catches a light from each side. Solid with Reduce Transparency.
private struct LensGlass: ViewModifier {
    let shape: RoundedRectangle
    let words: LensWords
    let isBelowLight: Bool
    @Environment(\.screenWidth) private var screenWidth
    @Environment(\.displayPreferences) private var preferences

    /// How far past its edge the glass reaches for light, in points.
    nonisolated private static let bend: CGFloat = 140
    /// How far apart red and blue bend.
    nonisolated private static let dispersion: CGFloat = 0.3
    /// How much light the glass gathers, over the light of the page.
    nonisolated private static let gain: CGFloat = 2.3
    /// A card below the light looks up into it: it reads the light at half its height on the screen, less this. It
    /// rests in the same bright band as the rewards, and what it bends still changes as it scrolls.
    nonisolated private static let lift: CGFloat = 60

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.bgRaised, in: shape)
                .overlay(shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .background { ink }
                .background { lens.clipShape(shape) }
                .overlay {
                    if preferences.increaseContrast {
                        shape.strokeBorder(Color.borderStrong, lineWidth: 1)
                    } else {
                        shape.strokeBorder(rim, lineWidth: 1)
                    }
                }
        }
    }

    private var lens: some View {
        let gain = preferences.increaseContrast ? 1 : Self.gain
        return Rectangle().fill(Color.bgCanvas).visualEffect { [screenWidth, isBelowLight] lens, proxy in
            var origin = proxy.frame(in: .global).origin
            if isBelowLight { origin.y = origin.y / 2 - Self.lift }
            return lens.colorEffect(
                ShaderLibrary.homeLens(
                    .float2(proxy.size), .float2(origin), .float(screenWidth), .float(Self.bend),
                    .float(Self.dispersion), .float(gain), .color(.bgCanvas), .image(Image("Home/field-top"))))
        }
    }

    private var ink: some View {
        LinearGradient(
            stops: words.ink.map { stop in
                Gradient.Stop(
                    color: .bgCanvas.opacity(preferences.increaseContrast ? stop.strong : stop.opacity),
                    location: stop.location)
            },
            startPoint: .leading, endPoint: .trailing
        )
        .clipShape(shape)
    }

    private var rim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0.12), location: 0.16),
                .init(color: .white.opacity(0.12), location: 0.84), .init(color: .white.opacity(0.7), location: 1),
            ],
            startPoint: .leading, endPoint: .trailing)
    }
}
