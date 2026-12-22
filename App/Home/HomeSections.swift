import DesignSystem
import SwiftUI
import TradingCore

// MARK: - Sections

struct SectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .textStyle(.wideSection)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Spacing.s16)
    }
}

struct RewardsSection: View {
    let rewards: [HomeOverview.Reward]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            SectionTitle(title: "Your rewards")
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s12) {
                    ForEach(rewards) { RewardCard(reward: $0) }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.vertical, Spacing.s8)
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct RewardCard: View {
    let reward: HomeOverview.Reward

    @Environment(\.displayPreferences) private var preferences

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
                    .foregroundStyle(Color.textSecondary)
            }
            .fixedSize()
        }
        .padding(.leading, Spacing.s4)
        .padding(.trailing, Spacing.s16)
        .padding(.vertical, Spacing.s8)
        .contentCard(cornerRadius: Radius.xl, increaseContrast: preferences.increaseContrast)
        // The label comes from the core: a paid card reads "Paid" on screen and keeps its market here.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reward.accessibilityLabel)
        .accessibilityIdentifier("home.reward.\(reward.ticker)")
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
            default: CoinMark(ticker: ticker, size: 48)
            }
        }
        .frame(width: 72, height: 72)
        .accessibilityHidden(true)
    }
}

struct MoversSection: View {
    let title: String
    let movers: [HomeOverview.Mover]

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s20) {
            SectionTitle(title: title)
            let layout =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s16))
                : AnyLayout(HStackLayout(spacing: Spacing.s32))
            layout {
                ForEach(movers) { MoverView(mover: $0) }
            }
            .padding(.horizontal, Spacing.s16)
        }
    }
}

struct MoverView: View {
    let mover: HomeOverview.Mover

    var body: some View {
        HStack(spacing: Spacing.s8) {
            CoinMark(ticker: mover.ticker)
            VStack(alignment: .leading, spacing: 0) {
                Text(mover.ticker)
                    .textStyle(.wideTicker)
                    .foregroundStyle(Color.textPrimary)
                Text(mover.changeText)
                    .textStyle(.wideChange)
                    .foregroundStyle(mover.isGain ? Color.textGain : Color.textLoss)
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

struct TradeBanner: View {
    let banner: HomeOverview.Banner

    @Environment(\.displayPreferences) private var preferences
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s8) {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text(banner.title)
                    .textStyle(.wideBanner)
                    .foregroundStyle(Color.textPrimary)
                Text(banner.body)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                Image("Home/render-eth")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 95, height: 105)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s20)
        .padding(.vertical, Spacing.s4)
        .frame(minHeight: 116)
        .contentCard(cornerRadius: Radius.xl, increaseContrast: preferences.increaseContrast)
        .accessibilityElement(children: .combine)
    }
}

struct MarketsSection: View {
    let rows: [HomeOverview.MarketRow]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s32) {
            SectionTitle(title: "Markets")
            VStack(spacing: Spacing.s32) {
                ForEach(rows) { MarketRowView(row: $0) }
            }
            .padding(.horizontal, Spacing.s16)
        }
    }
}

struct MarketRowView: View {
    let row: HomeOverview.MarketRow

    @Environment(\.dynamicTypeSize) private var typeSize

    private var changeColor: Color {
        switch row.isGain {
        case true?: .textGain
        case false?: .textLoss
        case nil: .textSecondary
        }
    }

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s8))
            : AnyLayout(HStackLayout(spacing: Spacing.s12))
        layout {
            HStack(spacing: Spacing.s12) {
                CoinMark(ticker: row.ticker)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: Spacing.s4) {
                        Text(row.ticker)
                            .textStyle(.wideTicker)
                            .foregroundStyle(Color.textPrimary)
                        Text(row.leverageText)
                            .textStyle(.labelTag)
                            .foregroundStyle(Color.textPrimary)
                    }
                    Text(row.name)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                Text(row.priceText)
                    .textStyle(.widePrice)
                    .foregroundStyle(Color.textPrimary)
                Text(row.changeText)
                    .textStyle(.wideChange)
                    .foregroundStyle(changeColor)
            }
            .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name), \(row.ticker), up to \(row.leverageText)")
        .accessibilityValue("\(row.priceText), \(row.changeText) in 24 hours")
        .accessibilityIdentifier("home.market.\(row.ticker)")
    }
}

// MARK: - Content surface

extension View {
    /// The calm surface of content cards. Content never uses glass; glass is for the dock and the + only.
    fileprivate func contentCard(cornerRadius: CGFloat, increaseContrast: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(Color.bgRaised.opacity(0.72), in: shape)
            .overlay(
                shape.stroke(
                    increaseContrast ? Color.borderStrong : Color.borderGlass, lineWidth: increaseContrast ? 1 : 0.5)
            )
    }
}
