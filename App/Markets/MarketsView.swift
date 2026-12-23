import DesignSystem
import SwiftUI
import TradingCore

/// Every demo market.
struct MarketsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text("Markets")
                    .textStyle(.titleScreen)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, Spacing.s16)
                ForEach(DemoData.markets) { market in
                    MarketLink(market: market)
                }
            }
            .padding(.top, Spacing.s24)
        }
        .scrollIndicators(.hidden)
    }
}
