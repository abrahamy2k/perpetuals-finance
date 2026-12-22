import DesignSystem
import SwiftUI
import TradingCore

/// M1 Markets (Figma 1485:1775): search, the Gainers, Losers and 80X chips, and every market.
struct MarketsView: View {
    let markets: [LiveMarket]
    var feed = FeedMode.live
    var lastUpdate = Date()
    var retry: () -> Void = {}
    let open: (String) -> Void

    @State private var filter = MarketFilter()

    var body: some View {
        let shown = filter.apply(markets)
        VStack(spacing: Spacing.s16) {
            Text("Markets")
                .textStyle(.brandSheetTitle)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.s16)
            HStack(spacing: Spacing.s8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                TextField("Search", text: $filter.query)
                    .textStyle(.bodyLarge)
                    .foregroundStyle(Color.textPrimary)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .accessibilityIdentifier("markets.search")
            }
            .padding(.horizontal, Spacing.s16)
            .frame(minHeight: 44)
            .background(Color.surfaceGlass, in: Capsule())
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s8) {
                    chip("Gainers", isOn: $filter.gainers)
                    chip("Losers", isOn: $filter.losers)
                    chip("80X", isOn: $filter.maxLeverage80)
                }
            }
            .scrollIndicators(.hidden)
            if feed == .stale { StaleNote(lastUpdate: lastUpdate) }
            ScrollView {
                // Rows are 36 pt drawn in 44 pt targets: 16 pt here is 24 pt between what is seen.
                LazyVStack(spacing: Spacing.s16) {
                    if feed == .error {
                        FeedErrorNote(retry: retry)
                    } else if shown.isEmpty {
                        VStack(spacing: Spacing.s12) {
                            Text(filter.emptyMessage).textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                            Button("Clear filters") { filter = MarketFilter() }
                                .textStyle(.brandLink)
                                .foregroundStyle(Color.brandAccentSoft)
                                .buttonStyle(.plain)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("markets.clear")
                        }
                        .padding(.top, Spacing.s32)
                    }
                    ForEach(feed == .error ? [] : shown) { market in
                        Button {
                            open(market.listing.baseAsset)
                        } label: {
                            MarketRowView(row: HomeOverview.row(for: market))
                                .padding(.vertical, Spacing.s4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("markets.market.\(market.listing.baseAsset)")
                    }
                }
                .padding(.vertical, Spacing.s4)
            }
            .scrollIndicators(.hidden)
            .bannerScrollSpace()
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, Spacing.s16)
    }

    private func chip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button(title) { isOn.wrappedValue.toggle() }
            .textStyle(.labelChip)
            .foregroundStyle(isOn.wrappedValue ? Color.bgCanvas : Color.textPrimary)
            .padding(.horizontal, Spacing.s16)
            .frame(minHeight: 36)
            .background(Capsule().fill(isOn.wrappedValue ? Color.textPrimary : Color.surfaceTintStrongOpaque))
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: isOn.wrappedValue ? 0 : 0.5))
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
            .accessibilityIdentifier("markets.chip.\(title)")
    }
}
