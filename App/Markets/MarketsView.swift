import DesignSystem
import SwiftUI
import TradingCore

/// M1 Markets (Figma 1485:1775): search, the Gainers, Losers and highest leverage chips, and every market.
struct MarketsView: View {
    let markets: [LiveMarket]
    /// What the order of Gainers and Losers goes by.
    var ranking: [LiveMarket]?
    var feed = FeedMode.live
    var lastUpdate = Date()
    var retry: () -> Void = {}
    let open: (String) -> Void

    @State private var filter = MarketFilter()
    @FocusState private var isTyping: Bool

    /// While a search is on, the title gives it the room.
    private var isSearching: Bool { isTyping || !filter.query.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s16) {
                if !isSearching { ScreenTitle("Markets") }
                if feed == .stale { StaleNote(lastUpdate: lastUpdate) }
                search
                chips
                if feed == .error {
                    FeedErrorNote(retry: retry)
                } else {
                    list
                }
            }
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s32)
            .padding(.horizontal, Spacing.s16)
        }
        .scrollIndicators(.hidden)
        .titleScrollEdge("Markets", isQuiet: isSearching)
        .bannerScrollSpace()
        .scrollDismissesKeyboard(.immediately)
    }

    private var search: some View {
        HStack(spacing: Spacing.s8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            TextField("Search", text: $filter.query)
                .textStyle(.bodyLarge)
                .foregroundStyle(Color.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($isTyping)
                .accessibilityIdentifier("markets.search")
        }
        .padding(.horizontal, Spacing.s16)
        .frame(minHeight: 44)
        .background(Color.surfaceGlass, in: Capsule())
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s8) {
                chip("Gainers", isOn: $filter.gainers)
                chip("Losers", isOn: $filter.losers)
                chip(MarketFilter.leverage(in: markets).title, isOn: $filter.highLeverage)
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var list: some View {
        let shown = filter.apply(markets, ranking: ranking)
        if shown.isEmpty {
            VStack(spacing: Spacing.s12) {
                Text(filter.emptyMessage(in: markets)).textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                TextLink(title: "Clear filters", identifier: "markets.clear") { filter = MarketFilter() }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.s32)
        }
        // Rows are 36 pt drawn in 44 pt targets: 16 pt here is 24 pt between what is seen.
        LazyVStack(spacing: Spacing.s16) {
            ForEach(shown) { market in
                Button {
                    open(market.listing.baseAsset)
                } label: {
                    MarketRowView(row: HomeOverview.row(for: market))
                        .padding(.vertical, Spacing.s4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("markets.market.\(market.listing.baseAsset)")
            }
        }
    }

    private func chip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(title)
                .textStyle(.labelChip)
                .foregroundStyle(isOn.wrappedValue ? Color.bgCanvas : Color.textPrimary)
                .padding(.horizontal, Spacing.s16)
                .frame(minHeight: 36)
                .background(Capsule().fill(isOn.wrappedValue ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                .overlay(Capsule().stroke(Color.borderGlass, lineWidth: isOn.wrappedValue ? 0 : 0.5))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier("markets.chip.\(title)")
    }
}
