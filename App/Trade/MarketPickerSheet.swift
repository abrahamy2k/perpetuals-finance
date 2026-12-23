import DesignSystem
import SwiftUI
import TradingCore

/// New trade: the market picker, the only resizable sheet (medium and large, with a grabber).
struct MarketPickerSheet: View {
    let markets: [LiveMarket]
    let ranking: [LiveMarket]
    /// The markets last traded, newest first.
    var recent = TradeDemo.recent
    let close: () -> Void
    let pick: (String) -> Void

    @State private var query = ""

    private var results: [LiveMarket] { MarketFilter(query: query).apply(ranking).now(in: markets) }

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "New trade", close: close)
                .padding(.horizontal, Spacing.s16)
            SearchField(query: $query, identifier: "picker.search").padding(.horizontal, Spacing.s16)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.s20) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        RecentAndMovers(
                            markets: markets, ranking: ranking, recent: recent, identifier: "picker", pick: pick)
                    } else if results.isEmpty {
                        Text("No markets match \u{201C}\(query)\u{201D}.")
                            .textStyle(.wideLabel)
                            .foregroundStyle(Color.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Spacing.s24)
                    } else {
                        MarketGroup(title: "Results", markets: results, identifier: "picker", pick: pick)
                    }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s8)
                .padding(.bottom, Spacing.s24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.top, Spacing.s16)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }
}
