import DesignSystem
import SwiftUI
import TradingCore

/// M1 Markets (Figma 1485:1775): search, the Gainers, Losers and leverage chips, and every market. Touching the field
/// gives the screen to Recent and Top movers, then to the results, with Cancel.
struct MarketsView: View {
    let markets: [LiveMarket]
    /// The markets as the list is ordered and filtered by, so rows do not jump with every price.
    let ranking: [LiveMarket]
    /// The markets last traded, newest first.
    var recent = TradeDemo.recent
    var feed = FeedMode.live
    var lastUpdate = Date()
    var retry: () -> Void = {}
    let open: (String) -> Void

    @State private var filter = MarketFilter()
    @State private var isSearching = false
    @FocusState private var isFocused: Bool

    private var hasQuery: Bool { !filter.query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let shown = filter.apply(ranking).now(in: markets)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s16) {
                if !isSearching { ScreenTitle(title: "Markets") }
                if feed == .stale { StaleNote(lastUpdate: lastUpdate) }
                search
                if !isSearching { chips }
                if feed == .error {
                    FeedErrorNote(retry: retry)
                } else if isSearching && !hasQuery {
                    RecentAndMovers(
                        markets: markets, ranking: ranking, recent: recent, identifier: "markets", pick: open
                    )
                    .padding(.top, Spacing.s8)
                } else if shown.isEmpty {
                    empty
                } else {
                    if isSearching { count(shown.count) }
                    list(shown)
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s16)
            .padding(.bottom, Spacing.s32)
        }
        .scrollIndicators(.hidden)
        .topScrollEdge(title: isSearching ? nil : "Markets")
        .bannerScrollSpace()
        .scrollDismissesKeyboard(.immediately)
        .fieldBackground(height: 360)
        .onChange(of: isFocused) { _, focused in if focused { isSearching = true } }
    }

    private var search: some View {
        HStack(spacing: Spacing.s12) {
            SearchField(query: $filter.query, identifier: "markets.search").focused($isFocused)
            if isSearching {
                TextLink(title: "Cancel", identifier: "markets.cancel") {
                    filter.query = ""
                    isFocused = false
                    isSearching = false
                }
            }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s8) {
                chip("Gainers", isOn: $filter.gainers)
                chip("Losers", isOn: $filter.losers)
                chip(MarketFilter.leverageChip(markets).label, isOn: $filter.highLeverage)
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func count(_ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Results").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(count == 1 ? "1 market" : "\(count) markets").textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("markets.count")
        }
    }

    private var empty: some View {
        VStack(spacing: Spacing.s12) {
            Text(filter.emptyMessage(markets)).textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            TextLink(title: filter.clearTitle, identifier: "markets.clear") { filter = MarketFilter() }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.s32)
    }

    private func list(_ shown: [LiveMarket]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(shown) { market in
                Button {
                    open(market.listing.baseAsset)
                } label: {
                    MarketRowView(row: HomeOverview.row(for: market), highlight: isSearching ? filter.query : "")
                        .frame(minHeight: 66)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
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
        .buttonStyle(.press)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier("markets.chip.\(title)")
    }
}

/// Before anything is typed, in the picker and in Search: the recent markets, then the ones that moved most.
struct RecentAndMovers: View {
    let markets: [LiveMarket]
    let ranking: [LiveMarket]
    let recent: [String]
    let identifier: String
    let pick: (String) -> Void

    /// Computed from the listing with the core rule web shares, so the label stays true.
    private var movers: [String] {
        TradeDemo.topMovers(ranking.map { (ticker: $0.listing.baseAsset, change: $0.change24h) }, excluding: recent)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s32) {
            MarketGroup(title: "Recent", markets: rows(recent), identifier: identifier, pick: pick)
            MarketGroup(title: "Top movers", markets: rows(movers), identifier: identifier, pick: pick)
        }
    }

    private func rows(_ tickers: [String]) -> [LiveMarket] {
        tickers.compactMap { ticker in markets.first { $0.listing.baseAsset == ticker } }
    }
}

extension [LiveMarket] {
    /// The same markets, in the same order, at the prices of now.
    func now(in markets: [LiveMarket]) -> [LiveMarket] {
        let current = Dictionary(markets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return map { current[$0.id] ?? $0 }
    }
}

struct MarketGroup: View {
    let title: String
    let markets: [LiveMarket]
    let identifier: String
    let pick: (String) -> Void

    var body: some View {
        if !markets.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text(title)
                    .textStyle(.wideSection)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(markets) { market in
                        Button {
                            pick(market.listing.baseAsset)
                        } label: {
                            MarketRowView(row: HomeOverview.row(for: market))
                                .frame(minHeight: 58)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                        .accessibilityIdentifier("\(identifier).market.\(market.listing.baseAsset)")
                    }
                }
            }
        }
    }
}
