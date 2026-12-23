import DesignSystem
import SwiftUI
import TradingCore

/// The rewards, on thick clear glass. The light behind the page is pinned to the screen, so the glass bends something
/// else each time the cards or the page pass over it.
struct RewardsSection: View {
    let rewards: [HomeOverview.Reward]
    /// Opens a market's detail by its ticker, paid or not.
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            SectionTitle(title: "Your rewards")
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s12) {
                    ForEach(rewards) { reward in
                        Button {
                            open(reward.ticker)
                        } label: {
                            RewardCard(reward: reward)
                        }
                        .buttonStyle(.press)
                        // From the core: a paid card reads "Paid" on screen and keeps its market here.
                        .accessibilityLabel(reward.accessibilityLabel)
                        .accessibilityHint("Opens \(reward.ticker)-USD")
                        .accessibilityIdentifier("home.reward.\(reward.ticker)")
                    }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.vertical, Spacing.s8)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}

struct RewardCard: View {
    let reward: HomeOverview.Reward

    var body: some View {
        HStack(spacing: Spacing.s4) {
            RewardArt(ticker: reward.ticker)
            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text(reward.amountText)
                    .textStyle(.wideCardTitle)
                    .foregroundStyle(Color.textPrimary)
                // "Paid" is shorter than "Trade XRP": the card keeps the width of its condition at every text size,
                // so neither it nor its neighbours move when a reward is paid.
                Text(reward.condition)
                    .hidden()
                    .overlay(alignment: .leading) { Text(reward.title).fixedSize() }
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
            }
            .fixedSize()
        }
        .padding(.leading, Spacing.s4)
        .padding(.trailing, Spacing.s16)
        .padding(.vertical, Spacing.s8)
        .contentShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .lensGlass(cornerRadius: Radius.xl, words: .trailing)
    }
}

/// The 3D render for a reward when the design has one, the coin mark otherwise.
struct RewardArt: View {
    let ticker: String

    var body: some View {
        Group {
            switch ticker {
            case "XRP": Image("Home/reward-xrp").resizable().scaledToFit()
            case "JUP": Image("Home/reward-jup").resizable().scaledToFit()
            case "ETH": Image("Home/render-eth").resizable().scaledToFit()
            case "DOT": Image("Home/reward-dot").resizable().scaledToFit()
            default: CoinMark(ticker: ticker, size: 48)
            }
        }
        .frame(width: 72, height: 72)
        .accessibilityHidden(true)
    }
}
