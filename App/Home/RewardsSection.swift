import DesignSystem
import SwiftUI
import TradingCore

/// The rewards, on clear glass. The light behind the page is pinned to the screen, so the edges of the glass bend
/// something else each time the cards or the page pass over it.
struct RewardsSection: View {
    let rewards: [HomeOverview.Reward]
    /// Opens a market's detail by its ticker, paid or not.
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            SectionTitle(title: "Your rewards").readableOverLight()
            ScrollView(.horizontal) {
                GlassEffectContainer(spacing: 0) {
                    HStack(spacing: Spacing.s12) {
                        ForEach(rewards) { reward in
                            Button {
                                open(reward.ticker)
                            } label: {
                                RewardCard(reward: reward)
                            }
                            // The glass itself answers the finger.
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
        .contentShape(shape)
        .modifier(ClearGlass(shape: shape))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.xl, style: .continuous) }
}

/// Clear Liquid Glass with no tint: nothing is frosted, the edges bend what passes behind. A light ink stands only
/// under the words, and the rim catches a light that enters at the top left. Solid with Reduce Transparency.
private struct ClearGlass: ViewModifier {
    let shape: RoundedRectangle
    @Environment(\.displayPreferences) private var preferences

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.bgRaised, in: shape)
                .overlay(shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .background {
                    let ink = Color.bgCanvas.opacity(preferences.increaseContrast ? 0.72 : 0.5)
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.15), .init(color: ink, location: 0.42),
                            .init(color: ink, location: 0.86), .init(color: .clear, location: 1),
                        ],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .clipShape(shape)
                }
                .glassEffect(.clear.interactive(), in: .rect(cornerRadius: Radius.xl))
                .overlay {
                    if preferences.increaseContrast {
                        shape.strokeBorder(Color.borderStrong, lineWidth: 1)
                    } else {
                        shape.strokeBorder(rim, lineWidth: 1)
                    }
                }
        }
    }

    private var rim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0.16), location: 0.35),
                .init(color: .white.opacity(0.1), location: 0.65), .init(color: .white.opacity(0.45), location: 1),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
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
