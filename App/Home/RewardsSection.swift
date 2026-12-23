import DesignSystem
import SwiftUI
import TradingCore

/// The rewards, on thick clear glass. The light behind the page is pinned to the screen, so the glass bends something
/// else each time the cards or the page pass over it.
struct RewardsSection: View {
    let rewards: [HomeOverview.Reward]
    /// Opens a market's detail by its ticker, paid or not.
    let open: (String) -> Void
    @State private var width: CGFloat = 402

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            SectionTitle(title: "Your rewards")
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s12) {
                    ForEach(rewards) { reward in
                        Button {
                            open(reward.ticker)
                        } label: {
                            RewardCard(reward: reward, screenWidth: width)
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
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

struct RewardCard: View {
    let reward: HomeOverview.Reward
    let screenWidth: CGFloat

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
        .modifier(LensGlass(shape: shape, screenWidth: screenWidth))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.xl, style: .continuous) }
}

/// Thick clear glass (Figma Glass: refraction 95, depth 100, dispersion 100, frost 0). The system glass does not say
/// how much it bends, so the card draws Home's light itself, through a lens, from where it stands on the screen. A
/// light ink stands only under the words, and the rim catches a light from each side. Solid with Reduce Transparency.
private struct LensGlass: ViewModifier {
    let shape: RoundedRectangle
    let screenWidth: CGFloat
    @Environment(\.displayPreferences) private var preferences

    /// How far past its edge the glass reaches for light, in points.
    nonisolated private static let bend: CGFloat = 140
    /// How far apart red and blue bend.
    nonisolated private static let dispersion: CGFloat = 0.3
    /// How much light the glass gathers, over the light of the page.
    private static let gain: CGFloat = 2.3

    func body(content: Content) -> some View {
        if preferences.reduceTransparency {
            content
                .background(Color.bgRaised, in: shape)
                .overlay(shape.strokeBorder(Color.borderStrongOpaque, lineWidth: 1))
        } else {
            content
                .background { ink }
                .background { lens.clipShape(shape) }
                .overlay {
                    if preferences.increaseContrast {
                        shape.strokeBorder(Color.borderStrong, lineWidth: 1)
                    } else {
                        shape.strokeBorder(rim, lineWidth: 1)
                    }
                }
        }
    }

    private var lens: some View {
        let gain = preferences.increaseContrast ? 1 : Self.gain
        return Rectangle().fill(Color.bgCanvas).visualEffect { [screenWidth] lens, proxy in
            let origin = proxy.frame(in: .global).origin
            return lens.colorEffect(
                ShaderLibrary.homeLens(
                    .float2(proxy.size), .float2(origin), .float(screenWidth), .float(Self.bend),
                    .float(Self.dispersion), .float(gain), .color(.bgCanvas), .image(Image("Home/field-top"))))
        }
    }

    private var ink: some View {
        let ink = Color.bgCanvas.opacity(preferences.increaseContrast ? 0.72 : 0.5)
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0.15), .init(color: ink, location: 0.42),
                .init(color: ink, location: 0.86), .init(color: .clear, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
        .clipShape(shape)
    }

    private var rim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0.12), location: 0.16),
                .init(color: .white.opacity(0.12), location: 0.84), .init(color: .white.opacity(0.7), location: 1),
            ],
            startPoint: .leading, endPoint: .trailing)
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
