import DesignSystem
import SwiftUI
import TradingCore

/// Home: equity, quick actions, rewards, movers, the banner and the first markets.
struct HomeView: View {
    let onTab: (AppTab) -> Void
    let onTrade: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                EquityHeader(onTrade: onTrade)
                    .padding(.horizontal, Spacing.s16)
                section("Your rewards") { RewardsCarousel() }
                section("Top gainers") { MoversRow(movers: HomeContent.gainers) }
                section("Top losers") { MoversRow(movers: HomeContent.losers) }
                PromoBanner(action: onTrade)
                    .padding(.horizontal, Spacing.s16)
                marketsSection
            }
            .padding(.top, Spacing.s24)
        }
        .scrollIndicators(.hidden)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text(title)
                .textStyle(.bodyStrong)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, Spacing.s16)
            content()
        }
    }

    private var marketsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack {
                Text("Markets")
                    .textStyle(.bodyStrong)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Button("View all") { onTab(.markets) }
                    .textStyle(.bodyDefault)
                    .foregroundStyle(Color.textAccent)
                    .frame(minHeight: 44)
                    .accessibilityLabel("View all markets")
            }
            .padding(.horizontal, Spacing.s16)
            ForEach(HomeContent.markets) { market in
                MarketLink(market: market)
            }
        }
    }
}

/// Total equity and the three quick actions.
private struct EquityHeader: View {
    @Environment(Portfolio.self) private var portfolio
    let onTrade: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            VStack(alignment: .leading, spacing: Spacing.s4) {
                Text("Total equity (USDC)")
                    .textStyle(.bodyDefault)
                    .foregroundStyle(Color.textSecondary)
                Text(NumberFormat.dollars(portfolio.summary.equity))
                    .textStyle(.displayBalance)
                    .foregroundStyle(Color.textPrimary)
                    .contentTransition(.numericText())
            }
            GlassEffectContainer(spacing: Spacing.s24) {
                HStack(spacing: Spacing.s24) {
                    QuickAction(title: "Add funds", symbol: "plus") {}
                    QuickAction(title: "Send", symbol: "paperplane") {}
                    QuickAction(title: "Trade", symbol: "arrow.left.arrow.right", action: onTrade)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct QuickAction: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.s8) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 52, height: 52)
                    .glassEffect(.regular.interactive(), in: .circle)
                Text(title)
                    .textStyle(.bodyDefault)
                    .foregroundStyle(Color.textSecondary)
            }
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
