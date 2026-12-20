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
                Image("Coin/\(Self.assetName(ticker))")
                    .resizable()
                    .scaledToFit()
                    .padding(side * 0.14)
            }
            .accessibilityHidden(true)
    }

    /// The icon file for a ticker. RENDER uses the package's art under the token's earlier ticker, RNDR.
    static func assetName(_ ticker: String) -> String {
        ticker == "RENDER" ? "rndr" : ticker.lowercased()
    }
}
