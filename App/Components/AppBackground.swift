import DesignSystem
import SwiftUI

/// The multi-hue grainy backdrop of every screen: the approved photographic background over the canvas colour.
struct AppBackground: View {
    var body: some View {
        Color.bgCanvas
            .overlay(alignment: .top) {
                Image("bgHomeTop")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 520, alignment: .top)
                    .clipped()
                    .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}
