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
                            RewardCard(reward: reward).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
    let open: (String) -> Void

    var body: some View {
        // 16 pt to the 44 pt targets is 20 pt to the 36 pt coins and text inside them.
        VStack(alignment: .leading, spacing: Spacing.s16) {
            SectionTitle(title: title)
            // Three across, spread over the width with at least 8 pt between them; one under the other when the text
            // is too large for that, so no change is ever cut.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    ForEach(movers) { mover in
                        if mover.id != movers.first?.id { Spacer(minLength: Spacing.s8) }
                        button(mover)
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.s16) {
                    ForEach(movers) { button($0) }
                }
            }
            .padding(.horizontal, Spacing.s16)
        }
        .padding(.bottom, -Spacing.s4)
    }

    private func button(_ mover: HomeOverview.Mover) -> some View {
        Button {
            open(mover.ticker)
        } label: {
            MoverView(mover: mover).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mover.ticker)-USD, \(mover.changeText) in 24 hours")
        .accessibilityIdentifier("home.mover.\(mover.ticker)")
    }
}

struct MoverView: View {
    let mover: HomeOverview.Mover

    var body: some View {
        HStack(spacing: Spacing.s8) {
            CoinMark(ticker: mover.ticker, size: 32)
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
        .contentShape(Rectangle())
    }
}

struct MarketsSection: View {
    let rows: [HomeOverview.MarketRow]
    let open: (String) -> Void
    /// Opens the Markets tab.
    let viewAll: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The rows are 36 pt drawn in 44 pt targets, so 28 and 24 pt here keep 32 pt between what is seen.
        VStack(alignment: .leading, spacing: Spacing.s28) {
            HStack(spacing: Spacing.s8) {
                SectionTitle(title: "Markets")
                Spacer(minLength: 0)
                Button(action: viewAll) {
                    Text("View all")
                        .textStyle(.brandLink)
                        .foregroundStyle(Color.brandAccentSoft)
                        .padding(.horizontal, Spacing.s16)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View all markets")
                .accessibilityIdentifier("home.viewAll")
            }
            // The 44 pt target reaches past the 20 pt title without moving the rows.
            .padding(.vertical, typeSize.isAccessibilitySize ? 0 : -Spacing.s12)
            VStack(spacing: Spacing.s24) {
                ForEach(rows) { row in
                    Button {
                        open(row.ticker)
                    } label: {
                        MarketRowView(row: row).padding(.vertical, Spacing.s4).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.market.\(row.ticker)")
                }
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
    }
}

// MARK: - Content surface

extension View {
    /// The surface of content cards: clear enough to show the backdrop, with light caught on both sides. It is drawn,
    /// not native glass, which stays on the dock and the + only.
    fileprivate func contentCard(cornerRadius: CGFloat, increaseContrast: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            shape
                .fill(Color.bgCanvas.opacity(increaseContrast ? 0.72 : 0.4))
                .overlay(
                    shape.fill(
                        LinearGradient(
                            colors: [.clear, Color.glassWash], startPoint: .leading, endPoint: .trailing)))
        }
        .overlay {
            if increaseContrast {
                shape.stroke(Color.borderStrong, lineWidth: 1)
            } else {
                shape.strokeBorder(Color.surfaceGlass, lineWidth: 0.5)
                shape.strokeBorder(Color.glassEdge, lineWidth: 1).mask { SideLight(reach: cornerRadius) }
            }
        }
    }
}

/// Keeps a card's edge on its two sides and fades it out around the corners.
private struct SideLight: View {
    let reach: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: reach)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: reach)
        }
    }
}
