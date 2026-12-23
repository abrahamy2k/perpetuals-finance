import DesignSystem
import SwiftUI
import TradingCore

/// Reward cards that snap to the centre, with the side cards receding a little as they scroll.
struct RewardsCarousel: View {
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Spacing.s12) {
                ForEach(HomeContent.rewards) { reward in
                    RewardCard(reward: reward)
                        .scrollTransition(.interactive, axis: .horizontal) { card, phase in
                            card
                                .scaleEffect(phase.isIdentity ? 1 : 0.96)
                                .opacity(phase.isIdentity ? 1 : 0.8)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, Spacing.s16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}

private struct RewardCard: View {
    let reward: HomeContent.Reward

    var body: some View {
        HStack(spacing: Spacing.s4) {
            Image(reward.image)
                .resizable()
                .scaledToFit()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(reward.amount)
                    .textStyle(.labelTicker)
                    .foregroundStyle(Color.textPrimary)
                Text("Trade \(reward.ticker)")
                    .textStyle(.bodyDefault)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .padding(.vertical, Spacing.s8)
        .padding(.leading, Spacing.s4)
        .padding(.trailing, Spacing.s16)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.xl))
    }
}

/// Three movers side by side.
struct MoversRow: View {
    let movers: [HomeContent.Mover]

    var body: some View {
        HStack(spacing: Spacing.s8) {
            ForEach(movers) { mover in
                HStack(spacing: Spacing.s4) {
                    CoinMark(ticker: mover.ticker, size: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(mover.ticker)
                            .textStyle(.labelTicker)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(NumberFormat.signedPercent(mover.change))
                            .textStyle(.captionDefault)
                            .foregroundStyle(mover.change < 0 ? Color.textLoss : Color.textGain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Spacing.s16)
    }
}

/// The ETH perpetuals banner.
struct PromoBanner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    Text("Trade ETH perpetuals")
                        .textStyle(.labelTicker)
                        .foregroundStyle(Color.textPrimary)
                    Text("Long or short ETH-USD from $10 of margin.")
                        .textStyle(.bodyDefault)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: Spacing.s8)
                Image("bannerEth")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 104, height: 104)
                    .accessibilityHidden(true)
            }
            .padding(.leading, Spacing.s16)
            .padding(.vertical, Spacing.s4)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.xl))
    }
}

/// A market row that opens the market.
struct MarketLink: View {
    let market: Market

    var body: some View {
        NavigationLink(value: market) { MarketRow(market: market) }
            .buttonStyle(.plain)
    }
}

/// One market: mark, ticker with its leverage, name, price and change.
struct MarketRow: View {
    let market: Market

    var body: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: market.baseAsset, size: 40)
            VStack(alignment: .leading, spacing: Spacing.s2) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
                    Text(market.baseAsset)
                        .textStyle(.labelTicker)
                    Text(NumberFormat.leverage(market.maxLeverage))
                        .textStyle(.captionDefault)
                        .foregroundStyle(Color.textSecondary)
                }
                Text(market.name)
                    .textStyle(.captionDefault)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Spacing.s2) {
                Text(NumberFormat.price(market.price))
                    .textStyle(.numericDefault)
                Text(NumberFormat.signedPercent(market.change24h))
                    .textStyle(.captionDefault)
                    .foregroundStyle(market.change24h < 0 ? Color.textLoss : Color.textGain)
            }
        }
        .foregroundStyle(Color.textPrimary)
        .padding(.horizontal, Spacing.s16)
        .frame(minHeight: 64)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
