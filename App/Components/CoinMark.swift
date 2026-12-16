import DesignSystem
import SwiftUI

/// A market's coin mark on its plate. Decorative: the ticker beside it carries the name.
struct CoinMark: View {
    let ticker: String
    var size: CGFloat = 36

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = min(size * scale, size * 1.5)
        Circle()
            .fill(Color.surfaceTintStrongOpaque)
            .frame(width: side, height: side)
            .overlay {
                Image("Coin/\(ticker.lowercased())")
                    .resizable()
                    .scaledToFit()
                    .padding(side * 0.14)
            }
            .accessibilityHidden(true)
    }
}
