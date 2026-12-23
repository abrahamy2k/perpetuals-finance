import DesignSystem
import SwiftUI
import TradingCore

/// New trade: the market picker, the only resizable sheet (medium and large, with a grabber).
struct MarketPickerSheet: View {
    let markets: [LiveMarket]
    let close: () -> Void
    let pick: (String) -> Void

    @State private var query = ""

    private func rows(_ tickers: [String]) -> [LiveMarket] {
        tickers.compactMap { ticker in markets.first { $0.listing.baseAsset == ticker } }
    }

    /// Computed from the listing with the core rule web shares, so the label stays true.
    private var movers: [String] {
        TradeDemo.topMovers(
            markets.map { (ticker: $0.listing.baseAsset, change: $0.change24h) }, excluding: TradeDemo.recent)
    }

    private var results: [LiveMarket] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return markets.filter {
            $0.listing.baseAsset.localizedCaseInsensitiveContains(text)
                || $0.listing.name.localizedCaseInsensitiveContains(text)
        }
    }

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "New trade", close: close)
                .padding(.horizontal, Spacing.s16)
            HStack(spacing: Spacing.s8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityHidden(true)
                TextField("Search", text: $query, prompt: Text("Search").foregroundStyle(Color.textSecondary))
                    .textStyle(.bodyLarge)
                    .foregroundStyle(Color.textPrimary)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .accessibilityIdentifier("picker.search")
            }
            .padding(.horizontal, Spacing.s16)
            .frame(minHeight: 44)
            .background(Color.surfaceGlass, in: Capsule())
            .padding(.horizontal, Spacing.s16)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.s20) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        section("Recent", rows(TradeDemo.recent))
                        section("Top movers", rows(movers))
                    } else if results.isEmpty {
                        Text("No markets match \u{201C}\(query)\u{201D}.")
                            .textStyle(.wideLabel)
                            .foregroundStyle(Color.textSecondary)
                            .padding(.horizontal, Spacing.s16)
                    } else {
                        section("Results", results)
                    }
                }
                .padding(.bottom, Spacing.s24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.top, Spacing.s16)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetMaterial(scrolls: true)
        .presentationCornerRadius(Radius.sheet)
    }

    private func section(_ title: String, _ markets: [LiveMarket]) -> some View {
        // Rows are 36 pt drawn in 44 pt targets: 12, 8 and the list's 20 pt keep 16, 16 and 24 between what is seen.
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text(title)
                .textStyle(.wideSection)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Spacing.s8) {
                ForEach(markets) { market in
                    Button {
                        pick(market.listing.baseAsset)
                    } label: {
                        MarketRowView(row: HomeOverview.row(for: market))
                            .padding(.vertical, Spacing.s4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("picker.market.\(market.listing.baseAsset)")
                }
            }
        }
        .padding(.horizontal, Spacing.s16)
    }
}
