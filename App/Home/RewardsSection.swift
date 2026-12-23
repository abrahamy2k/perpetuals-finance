import DesignSystem
import SwiftUI
import TradingCore

/// The rewards, on clear glass over a field of colour. The field moves slower than the page and the cards, so what
/// the edges of the glass bend is always changing.
struct RewardsSection: View {
    let rewards: [HomeOverview.Reward]
    /// Opens a market's detail by its ticker, paid or not.
    let open: (String) -> Void

    @State private var travel: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            SectionTitle(title: "Your rewards")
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
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentOffset.x
            } action: {
                travel = $1
            }
        }
        .background { RewardsField(travel: travel) }
    }
}

/// The colour behind the rewards: the licensed grain, brighter here than on the rest of the page.
private struct RewardsField: View {
    let travel: CGFloat
    @Environment(\.displayPreferences) private var preferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !preferences.reduceTransparency {
            let still = reduceMotion
            let shift = still ? 0 : -travel * 0.18
            Color.clear
                .overlay {
                    ZStack {
                        Image("Home/bg1").resizable().scaledToFill().frame(width: 640, height: 434)
                        // Hard-edged light is what the glass can bend: it breaks where it enters a card.
                        beam.offset(x: -70, y: 30)
                        beam.offset(x: 190, y: -10)
                        beam.offset(x: 420, y: 40)
                    }
                    .visualEffect { image, proxy in
                        let page = proxy.frame(in: .scrollView(axis: .vertical)).midY
                        return image.offset(x: shift, y: still ? 0 : (320 - page) * 0.14)
                    }
                }
                .frame(height: 270)
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0), .init(color: .black.opacity(0.18), location: 0.16),
                            // Held back behind the title, so its words keep AA contrast.
                            .init(color: .black.opacity(0.5), location: 0.34),
                            .init(color: .black, location: 0.44), .init(color: .black, location: 0.62),
                            .init(color: .black.opacity(0.18), location: 0.86), .init(color: .clear, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom)
                }
                .opacity(preferences.increaseContrast ? 0.4 : 0.9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The narrow end of the light in bg2.
    private var beam: some View {
        Image("Home/bg2")
            .resizable()
            .frame(width: 210, height: 455)
            // Feathered, so the edge of the picture never shows.
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                        .init(color: .black, location: 0.72), .init(color: .clear, location: 0.95),
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                        .init(color: .black, location: 0.7), .init(color: .clear, location: 0.95),
                    ],
                    startPoint: .leading, endPoint: .trailing)
            }
            .rotationEffect(.degrees(14))
            .offset(y: -80)
            .blendMode(.screen)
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
