import DesignSystem
import SwiftUI

extension View {
    /// A card of glass: the screen's field seen through it, brighter than around it and still while the card moves,
    /// lit from its top left corner, with a rim that catches the light. It is painted and not the system's glass, so
    /// its text keeps a contrast that has been measured.
    func litCard(_ glass: CardGlass, cornerRadius: CGFloat) -> some View {
        modifier(LitCard(glass: glass, shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
    }
}

private struct LitCard: ViewModifier {
    let glass: CardGlass
    let shape: RoundedRectangle
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        content
            .background { if preferences.reduceTransparency { shape.fill(Color.bgSheet) } else { ground } }
            .overlay { rim.allowsHitTesting(false) }
    }

    private var ground: some View {
        ZStack {
            shape.fill(glass.base)
                .shadow(color: .black.opacity(glass.hasShadow ? 0.28 : 0), radius: 15, y: 10)
            FieldWindow { FieldImage(saturation: CardLight.saturation).opacity(glass.light) }
                .clipShape(shape)
            if glass.hasWash {
                GeometryReader { proxy in
                    let line = LightLine(in: proxy.size)
                    shape.fill(LinearGradient(stops: CardLight.wash, startPoint: line.start, endPoint: line.end))
                }
            }
        }
    }

    @ViewBuilder private var rim: some View {
        if preferences.increaseContrast {
            shape.strokeBorder(Color.white.opacity(CardLight.strongRim), lineWidth: 1)
        } else if preferences.reduceTransparency {
            shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1)
        } else {
            GeometryReader { proxy in
                let line = LightLine(in: proxy.size)
                shape.strokeBorder(
                    LinearGradient(stops: CardLight.rim, startPoint: line.start, endPoint: line.end), lineWidth: 1)
            }
            .opacity(glass.rimOpacity)
        }
    }
}

/// Where the light starts and ends on a card, at 155 degrees, almost straight down, so it falls the same on a low one
/// and on a tall one.
private struct LightLine {
    let start: UnitPoint
    let end: UnitPoint

    init(in size: CGSize) {
        let width = max(1, size.width)
        let height = max(1, size.height)
        let (x, y): (CGFloat, CGFloat) = (0.4226, 0.9063)
        let reach = (x * width + y * height) / 2
        start = UnitPoint(x: 0.5 - x * reach / width, y: 0.5 - y * reach / height)
        end = UnitPoint(x: 0.5 + x * reach / width, y: 0.5 + y * reach / height)
    }
}
