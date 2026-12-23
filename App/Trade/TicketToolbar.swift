import DesignSystem
import SwiftUI
import TradingCore

/// Back, and the coin with its ticker and the mark under it, "SOL / $187.01", the same two line title as P2
/// (flows.md §4 T1 layout, v2.6). Market or Limit lives in the rows card as Order type.
struct TicketToolbar: View {
    let model: TicketModel
    let back: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s8) {
            BackButton(action: back)
            HStack(spacing: Spacing.s8) {
                CoinMark(ticker: model.market.baseAsset, size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.market.baseAsset).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                    Text(NumberFormat.price(model.market.price))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: 44, height: 44)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s8)
    }
}
