import DesignSystem
import SwiftUI

extension View {
    /// The ground of a screen: the light of the brand at the top, over the canvas.
    func screenField() -> some View {
        background(alignment: .top) { ScreenField() }
            .background(Color.bgCanvas.ignoresSafeArea())
    }
}

/// 360 pt from the top of the screen, quiet under the canvas and gone at its foot.
private struct ScreenField: View {
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        Color.clear
            .frame(height: 360)
            .overlay {
                Image("Home/bg2")
                    .resizable()
                    .scaledToFill()
            }
            .overlay(Color.bgCanvas.opacity(0.7))
            .clipped()
            .mask { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom) }
            .opacity(preferences.increaseContrast ? 0.55 : 1)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
