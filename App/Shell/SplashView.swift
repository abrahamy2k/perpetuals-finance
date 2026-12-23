import DesignSystem
import SwiftUI
import TradingCore

/// Where the opening is: the splash on screen, leaving, or over.
enum SplashPhase {
    case on
    case leaving
    case over
}

/// The splash: the field the system already shows while the app starts, then the mark over it. Both are one size in
/// one box, so they never drift. Opacity only. It is also the ground for what can happen before Home: a slow network,
/// which gets one line under the mark, and prices that do not answer, which get the choice.
struct SplashView: View {
    let isSlow: Bool
    let hasFailed: Bool
    let tryAgain: () -> Void
    let openExamples: () -> Void

    @State private var isMarkIn = false
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        Color.bgCanvas
            .overlay { Image("SplashField").resizable().scaledToFill() }
            .overlay { Image("SplashMark").resizable().scaledToFill().opacity(isMarkIn || reduceMotion ? 1 : 0) }
            .clipped()
            .ignoresSafeArea()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isSlow && !hasFailed ? "Perpetuals Finance. Getting live prices" : "Perpetuals Finance")
            .accessibilityIdentifier("splash")
            .overlay { GeometryReader { words(in: $0.size) } }
            .onAppear {
                let seconds = Double(SplashTimeline.mark) / 1_000
                let delay = Double(SplashTimeline.markDelay) / 1_000
                withAnimation(.timingCurve(0.42, 0, 1, 1, duration: seconds).delay(delay)) { isMarkIn = true }
            }
            .onChange(of: isSlow) { _, slow in
                if slow { AccessibilityNotification.Announcement("Getting live prices").post() }
            }
            .onChange(of: hasFailed) { _, failed in
                if failed { AccessibilityNotification.Announcement("Live prices did not answer.").post() }
            }
    }

    /// Under the mark, which ends 10.2% of the image's height below the middle. On a short screen, or with large text,
    /// that space gives way before the words do.
    private func words(in size: CGSize) -> some View {
        let underMark = size.height / 2 + max(size.height * 0.102, size.width * 0.2218) + Spacing.s24
        return VStack(spacing: 0) {
            // Before the space at the bottom, after the words: without it the two spaces could share what is left.
            Color.clear.frame(maxHeight: underMark).layoutPriority(0.5).accessibilityHidden(true)
            if hasFailed {
                ViewThatFits(in: .vertical) {
                    failure
                    ScrollView { failure }
                }
                .layoutPriority(1)
                .transition(.opacity)
            } else if isSlow {
                Text("Getting live prices")
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.s16)
                    .padding(.vertical, Spacing.s8)
                    .background(Color.bgCanvas.opacity(0.85), in: Capsule())
                    .layoutPriority(1)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            Spacer(minLength: Spacing.s16)
        }
        .padding(.horizontal, Spacing.s24)
        .frame(width: size.width, height: size.height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasFailed)
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            VStack(alignment: .leading, spacing: Spacing.s12) {
                Text("Live prices did not answer.")
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "The example prices are from \(SavedPrices.day), moved by a script. "
                        + "Open the app again for live prices."
                )
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .accessibilityIdentifier("splash.failed")
            }
            VStack(spacing: Spacing.s8) {
                Button("Try again", action: tryAgain)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("splash.tryAgain")
                TextLink(title: "Open with example prices", identifier: "splash.examples", action: openExamples)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(Spacing.s16)
        // Opaque: at large text it lies over the mark.
        .background(Color.bgCanvas, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    /// Comes in at its turn when the splash leaves. Everywhere else, and always after that, it is simply there.
    func enters(_ block: HomeEntrance) -> some View {
        modifier(Entering(block: block))
    }
}

private struct Entering: ViewModifier {
    let block: HomeEntrance

    @Environment(\.hasEntered) private var hasEntered
    @Environment(\.reducesMotion) private var reduceMotion

    private var animation: Animation? {
        guard !reduceMotion else { return nil }
        let seconds = Double(HomeEntrance.rise) / 1_000
        return .timingCurve(0.165, 0.84, 0.44, 1, duration: seconds).delay(Double(block.delay) / 1_000)
    }

    func body(content: Content) -> some View {
        content
            .opacity(hasEntered ? 1 : 0)
            .offset(y: hasEntered || reduceMotion ? 0 : CGFloat(HomeEntrance.distance))
            .animation(animation, value: hasEntered)
    }
}
