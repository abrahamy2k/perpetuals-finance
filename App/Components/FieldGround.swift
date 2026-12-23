import DesignSystem
import SwiftUI

/// The light of the brand that every screen stands on. It fills what it is given, from the clock to the foot, under one
/// veil: any text may pass over any part of it.
struct FieldGround: View {
    /// The canvas alone.
    var isSolid = false

    @Environment(\.displayPreferences) private var preferences

    /// How much of the canvas lies over the image.
    private static let veil = 0.72

    var body: some View {
        Color.bgCanvas
            .overlay { if !isSolid { light } }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var light: some View {
        Color.clear
            .overlay(alignment: .top) { Image("Home/bg2").resizable().scaledToFill() }
            .clipped()
            .overlay(Color.bgCanvas.opacity(Self.veil))
            .opacity(preferences.increaseContrast ? 0.55 : 1)
    }
}

/// Where the field of a screen is, for what has to look like a piece of it.
struct FieldPlace: Equatable {
    static let space = "field"

    var frame = CGRect.zero
    var isSolid = false
}

/// The piece of the screen's field that lies here. Painted over content with a mask, it lets that content fade into the
/// field instead of into a flat colour, and leaves the content itself unmasked, as glass needs.
struct FieldSlice: View {
    @Environment(\.fieldPlace) private var place

    var body: some View {
        GeometryReader { proxy in
            if place.frame.isEmpty {
                Color.bgCanvas
            } else {
                let own = proxy.frame(in: .named(FieldPlace.space))
                FieldGround(isSolid: place.isSolid)
                    .frame(width: place.frame.width, height: place.frame.height)
                    .offset(x: place.frame.minX - own.minX, y: place.frame.minY - own.minY)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
