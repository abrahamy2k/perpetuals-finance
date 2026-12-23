import DesignSystem
import SwiftUI

/// The light of the brand that every screen stands on. It fills what it is given, from the clock to the foot, under one
/// veil: any text may pass over any part of it and keeps 4.5 to 1.
struct FieldGround: View {
    @Environment(\.displayPreferences) private var preferences

    /// How much of the canvas lies over the image. Under this, loss in red falls below 4.5 to 1.
    private static let veil = 0.85

    var body: some View {
        Color.bgCanvas
            .overlay {
                FieldImage(saturation: 1.3)
                    .overlay(Color.bgCanvas.opacity(Self.veil))
                    .opacity(preferences.increaseContrast ? 0.55 : 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The image of the field, from the top, over all it is given.
struct FieldImage: View {
    let saturation: Double

    var body: some View {
        Color.clear
            .overlay(alignment: .top) { Image("Home/bg2").resizable().scaledToFill() }
            .clipped()
            .saturation(saturation)
    }
}

/// What it is given as large as the screen's field and in its place, seen through this view: it stays still while this
/// moves, up or sideways. Nothing on a view with no field, such as a sheet.
struct FieldWindow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.fieldFrame) private var field

    var body: some View {
        Color.clear
            .overlay(alignment: .topLeading) {
                if !field.isEmpty {
                    content
                        .frame(width: field.width, height: field.height)
                        // Moved as it is drawn and not through state: a scroll lays nothing out again.
                        .visualEffect { [field] effect, proxy in
                            let own = proxy.frame(in: .named(FieldSpace.name))
                            return effect.offset(x: field.minX - own.minX, y: field.minY - own.minY)
                        }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The coordinates of a screen, which its field is measured in.
enum FieldSpace {
    static let name = "field"
}

/// The piece of the screen's field that lies here. Painted over content with a mask, it lets that content fade into the
/// field instead of into a flat colour.
struct FieldSlice: View {
    var body: some View {
        FieldWindow { FieldGround() }
            .background(Color.bgCanvas)
    }
}

/// Under words on a chart, so the price passes behind them. With Reduce Transparency it is solid.
struct FieldPlate: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if preferences.reduceTransparency {
            Color.bgCanvas
        } else {
            FieldSlice().opacity(0.9)
        }
    }
}
