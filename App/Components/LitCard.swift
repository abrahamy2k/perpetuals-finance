import DesignSystem
import SwiftUI

extension View {
    /// The card of a position, a reward or the banner: lit from its top left corner, with a rim that catches the light.
    /// It is painted and not glass, so what is under it never shows. Under Increase Contrast and Reduce Transparency
    /// it is one flat colour with a plain edge.
    func litCard(cornerRadius: CGFloat) -> some View {
        modifier(LitCard(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
    }
}

private struct LitCard: ViewModifier {
    let shape: RoundedRectangle
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.increaseContrast || preferences.reduceTransparency {
            content
                .background(Color.bgRaised, in: shape)
                .overlay(shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .background { GeometryReader { ground(LightLine(in: $0.size, toCorner: true)) } }
                .overlay { GeometryReader { rim(LightLine(in: $0.size, toCorner: false)) }.allowsHitTesting(false) }
        }
    }

    private func ground(_ line: LightLine) -> some View {
        shape.fill(LinearGradient(stops: CardLight.ground, startPoint: line.start, endPoint: line.end))
    }

    private func rim(_ line: LightLine) -> some View {
        shape.strokeBorder(
            LinearGradient(stops: CardLight.rim, startPoint: line.start, endPoint: line.end), lineWidth: 1)
    }
}

/// Where the light starts and ends on a card, so it falls the same on a low one and on a tall one.
private struct LightLine {
    let start: UnitPoint
    let end: UnitPoint

    /// - Parameter toCorner: from the top left corner to the bottom right one, with the middle of the light on the
    ///   other two, so the words at the foot of the card stay on its quiet part. If not, at 155 degrees, almost
    ///   straight down.
    init(in size: CGSize, toCorner: Bool) {
        let width = max(1, size.width)
        let height = max(1, size.height)
        let x = toCorner ? height : 0.4226
        let y = toCorner ? width : 0.9063
        let reach = (x * width + y * height) / 2 / (x * x + y * y)
        start = UnitPoint(x: 0.5 - x * reach / width, y: 0.5 - y * reach / height)
        end = UnitPoint(x: 0.5 + x * reach / width, y: 0.5 + y * reach / height)
    }
}
