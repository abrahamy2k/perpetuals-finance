import DesignSystem
import SwiftUI
import UIKit

/// A coin's mark: its icon where the asset catalog has one, otherwise its first letter on a quiet disc.
struct CoinMark: View {
    let ticker: String
    var size: CGFloat = 40

    private static let fileNames = ["RENDER": "rndr"]

    private var assetName: String {
        "coin-" + (Self.fileNames[ticker] ?? ticker.lowercased())
    }

    var body: some View {
        Group {
            if UIImage(named: assetName) != nil {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
            } else {
                Circle()
                    .fill(Color.surfaceGlassStrong)
                    .overlay {
                        Text(String(ticker.prefix(1)))
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
