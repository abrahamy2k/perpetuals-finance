import DesignSystem
import SwiftUI
import TradingCore

/// The splash: one image in two layers of the same box, the field first and then the mark over it. The field comes
/// in from the canvas colour over 300 ms; the mark eases in over 600, 150 ms later, and rests 400. Then the splash
/// leaves over 320 while Home's blocks come in. Under Reduce Motion it is simply there, and rests.
struct SplashView: View {
    /// What the splash waits for, and what it says.
    enum Stage {
        /// The mark, alone.
        case resting
        /// Live prices are taking long: one line under the mark.
        case slow
        /// Live prices did not answer: the choice.
        case failed
    }

    let stage: Stage
    let retry: () -> Void
    let openExample: () -> Void

    @State private var isLit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let leave = 0.32
    private static let delay = 0.15
    private static let mark = 0.6
    private static let rest = 0.4

    /// Returns once the mark is in and has rested.
    static func rested(reduceMotion: Bool) async {
        try? await Task.sleep(for: .seconds(reduceMotion ? rest : delay + mark + rest))
    }

    var body: some View {
        let isShown = isLit || reduceMotion
        ZStack {
            Color.bgCanvas
            layer("Splash/field")
                .opacity(isShown ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: isLit)
            layer("Splash/logo")
                .opacity(isShown ? 1 : 0)
                .animation(.timingCurve(0.42, 0, 1, 1, duration: Self.mark).delay(Self.delay), value: isLit)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Perpetuals Finance")
        .accessibilityIdentifier("splash")
        .overlay { words }
        .task { isLit = true }
    }

    /// Under the mark, on the app's ink, so the words read on any part of the field.
    private var words: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                // The mark ends 60.2% down the image. At large text sizes this gives way before the words do.
                Spacer(minLength: 0).frame(maxHeight: proxy.size.height * 0.602 + Spacing.s24)
                switch stage {
                case .resting: EmptyView()
                case .slow:
                    Text("Getting live prices")
                        .textStyle(.wideLabel)
                        .foregroundStyle(Color.textPrimary)
                        .padding(.horizontal, Spacing.s16)
                        .padding(.vertical, Spacing.s8)
                        .background(Color.bgCanvas.opacity(0.85), in: Capsule())
                        .accessibilityIdentifier("splash.slow")
                        .transition(.opacity)
                case .failed: choice.transition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.s24)
        .padding(.bottom, Spacing.s16)
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            VStack(alignment: .leading, spacing: Spacing.s12) {
                Text("Live prices did not answer.").textStyle(.wideLabel).foregroundStyle(Color.textPrimary)
                Text(
                    "The example prices are from \(SavedMarkets.day), moved by a script. "
                        + "Open the app again for live prices."
                )
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("splash.failed")
            VStack(spacing: Spacing.s8) {
                Button("Try again", action: retry)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("splash.retry")
                TextLink(title: "Open with example prices", identifier: "splash.example", action: openExample)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(Spacing.s16)
        .background(Color.bgCanvas.opacity(0.85), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }

    private func layer(_ name: String) -> some View {
        Color.clear.overlay { Image(name).resizable().scaledToFill() }.clipped()
    }
}

/// Home's entrance from the splash: its blocks come in one after another, once.
enum Entrance {
    /// Home is simply there.
    case none
    case waiting
    case playing

    /// Every block has landed.
    static let all = 0.8
}

extension EnvironmentValues {
    @Entry var entrance = Entrance.none
}

extension View {
    /// A block of Home at its turn: it rises 8 pt as it comes in, 50 ms after the one before.
    func enters(_ turn: Int) -> some View {
        modifier(Enters(turn: turn))
    }
}

private struct Enters: ViewModifier {
    let turn: Int
    @Environment(\.entrance) private var entrance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isWaiting = entrance == .waiting
        content
            .opacity(isWaiting ? 0 : 1)
            .offset(y: isWaiting && !reduceMotion ? Spacing.s8 : 0)
            .animation(
                .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.36).delay(Double(turn) * 0.05), value: isWaiting)
    }
}
