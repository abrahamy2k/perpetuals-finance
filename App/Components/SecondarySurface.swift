import DesignSystem
import SwiftUI

/// What a second button stands on, a round one and a chip that is not chosen: ink under a thin white, with a rim lit
/// from above. Under Reduce Transparency it is opaque.
struct SecondarySurface<S: InsettableShape>: View {
    let shape: S
    var isPressed = false
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if preferences.reduceTransparency {
            shape.fill(isPressed ? Color.bgSheet : Color.surfaceTintStrongOpaque)
                .overlay(shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            shape.fill(Color.glassTint)
                .overlay(shape.fill(isPressed ? Color.surfaceGlassStrong : Color.glassWash))
                .overlay(shape.strokeBorder(rim, lineWidth: 1))
        }
    }

    private var rim: LinearGradient {
        // A stronger edge under Increase Contrast, the same all around.
        let stops: [(Double, CGFloat)] =
            preferences.increaseContrast ? [(0.44, 0), (0.44, 1)] : [(0.44, 0), (0.16, 0.38), (0.12, 0.62), (0.28, 1)]
        return LinearGradient(
            stops: stops.map { Gradient.Stop(color: .white.opacity($0.0), location: $0.1) },
            startPoint: .top, endPoint: .bottom)
    }
}

/// Under a chip: solid with ink words when it is chosen, a second button when it is not.
struct ChipSurface: View {
    let isSelected: Bool
    var chosen = Color.textPrimary

    var body: some View {
        ZStack {
            SecondarySurface(shape: Capsule()).opacity(isSelected ? 0 : 1)
            Capsule().fill(chosen).opacity(isSelected ? 1 : 0)
        }
    }
}
