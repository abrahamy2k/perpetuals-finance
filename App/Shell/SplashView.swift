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
/// one box, so they never drift. Opacity only.
struct SplashView: View {
    @State private var isMarkIn = false
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        Color.bgCanvas
            .overlay { Image("SplashField").resizable().scaledToFill() }
            .overlay { Image("SplashMark").resizable().scaledToFill().opacity(isMarkIn || reduceMotion ? 1 : 0) }
            .clipped()
            .ignoresSafeArea()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Perpetuals Finance")
            .accessibilityIdentifier("splash")
            .onAppear {
                let seconds = Double(SplashTimeline.mark) / 1_000
                let delay = Double(SplashTimeline.markDelay) / 1_000
                withAnimation(.timingCurve(0.42, 0, 1, 1, duration: seconds).delay(delay)) { isMarkIn = true }
            }
    }
}

/// The app under its splash. Home waits below it, built and final, and comes in when the splash leaves.
struct Opening<Content: View>: View {
    /// Keeps the splash, to look at it.
    let holds: Bool
    let content: Content

    @State private var phase: SplashPhase
    @Environment(\.reducesMotion) private var reduceMotion

    init(isOn: Bool, holds: Bool, @ViewBuilder content: () -> Content) {
        self.holds = holds
        self.content = content()
        _phase = State(initialValue: isOn ? .on : .over)
    }

    var body: some View {
        content
            .environment(\.hasEntered, phase != .on)
            .accessibilityHidden(phase == .on)
            .overlay {
                if phase != .over {
                    SplashView()
                        .opacity(phase == .leaving ? 0 : 1)
                        .allowsHitTesting(phase == .on)
                        .accessibilityHidden(phase == .leaving)
                }
            }
            .task { await openHome() }
    }

    /// The splash goes on to Home by itself, once the mark has been seen at rest.
    private func openHome() async {
        guard phase == .on, !holds else { return }
        try? await Task.sleep(for: .milliseconds(SplashTimeline.seen(reduceMotion: reduceMotion)))
        guard !Task.isCancelled else { return }
        let seconds = reduceMotion ? 0.12 : Double(SplashTimeline.handOver) / 1_000
        withAnimation(.easeOut(duration: seconds)) { phase = .leaving }
        try? await Task.sleep(for: .milliseconds(SplashTimeline.handOver))
        phase = .over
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
