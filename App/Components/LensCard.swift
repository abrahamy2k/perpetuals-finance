import DesignSystem
import SwiftUI

/// How thick a card of glass is and how much light its edges gather.
struct Lens: Sendable {
    /// How wide the curved edge is, and how far the very edge looks, in points.
    let edge: CGFloat
    let reach: CGFloat
    /// The light of the field its middle shows, and what the two sides add to it. The page behind shows 1.
    let shows: CGFloat
    let gathers: CGFloat

    /// The rewards and the banner of Home: brighter than the page, so the light is seen to break where it enters.
    static let bright = Lens(edge: 34, reach: 150, shows: 1.25, gathers: 3.6)
    /// The cards that hold a reading. Darker, for the red and the orange on them.
    static let reading = Lens(edge: 26, reach: 130, shows: 0.56, gathers: 3.2)

    /// The page shows 15% of the field's light, and so does a card that shows 1.
    private static let fieldLight: CGFloat = 0.15

    func shader(card: CGRect, radius: CGFloat, field: CGRect) -> Shader {
        ShaderLibrary.fieldLens(
            .float2(card.size),
            .float(radius),
            .float4(card.minX - field.minX, card.minY - field.minY, field.width, field.height),
            .float4(edge, reach, CGFloat(0.18), CGFloat(0.8)),
            .float4(shows * Self.fieldLight, gathers * Self.fieldLight, CGFloat(0.06), CGFloat(1.7)),
            .color(.glassBody),
            .image(Image("Home/bg2"))
        )
    }
}

extension View {
    /// A card of clear glass that bends the screen's field at its edges. The field stays and the card moves, so what
    /// runs along its sides is always changing.
    func lensCard(_ lens: Lens, cornerRadius: CGFloat) -> some View {
        modifier(LensCard(lens: lens, radius: cornerRadius))
    }
}

private struct LensCard: ViewModifier {
    let lens: Lens
    let radius: CGFloat
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        content
            .background {
                if preferences.reduceTransparency {
                    shape.fill(Color.bgRaised)
                } else {
                    LensPane(lens: lens, radius: radius)
                        .clipShape(shape)
                        .background {
                            shape.fill(Color.glassBody).shadow(color: .black.opacity(0.45), radius: 12, y: 8)
                        }
                }
            }
            .overlay {
                if preferences.increaseContrast {
                    shape.strokeBorder(Color.borderStrong, lineWidth: 1).allowsHitTesting(false)
                } else if preferences.reduceTransparency {
                    shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1).allowsHitTesting(false)
                }
            }
    }
}

/// The glass itself. It is worked out as it is drawn and not through state, so a scroll lays nothing out again.
private struct LensPane: View {
    let lens: Lens
    let radius: CGFloat
    @Environment(\.fieldFrame) private var field

    var body: some View {
        Rectangle()
            .fill(Color.glassBody)
            .visualEffect { [lens, radius, field] pane, proxy in
                pane.colorEffect(
                    lens.shader(card: proxy.frame(in: .named(FieldSpace.name)), radius: radius, field: field),
                    isEnabled: !field.isEmpty)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
