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
                if Self.unmarked.contains(ticker) {
                    // Half the plate, as in Figma, with the ticker style's axes.
                    Text(ticker.prefix(1))
                        .font(Font(Archivo.font(size: side / 2, width: 125, weight: 550, tabularFigures: false)))
                        .foregroundStyle(Color.textPrimary)
                } else {
                    Image("Coin/\(Self.assetName(ticker))")
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.14)
                }
            }
            .accessibilityHidden(true)
    }

    /// Markets with no openly licensed mark: their initial in neutral text, never a drawn or borrowed logo.
    private static let unmarked: Set<String> = ["PENGU"]

    /// The icon file for a ticker. RENDER uses the package's art under the token's earlier ticker, RNDR.
    static func assetName(_ ticker: String) -> String {
        ticker == "RENDER" ? "rndr" : ticker.lowercased()
    }
}

/// The title of a screen about one market: the coin, then its ticker with a second line under it.
struct CoinTitle: View {
    let ticker: String
    let subtitle: String

    var body: some View {
        HStack(spacing: Spacing.s8) {
            CoinMark(ticker: ticker, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(ticker).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                Text(subtitle)
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
