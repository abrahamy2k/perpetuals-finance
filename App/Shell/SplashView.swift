import DesignSystem
import SwiftUI

/// The splash: one image in two layers of the same box, the field first and then the mark over it. The field comes
/// in from the canvas colour over 300 ms; the mark eases in over 600, 150 ms later, and rests 400. Then the splash
/// leaves over 320 while Home's blocks come in. Under Reduce Motion it is simply there, and rests.
struct SplashView: View {
    /// The mark is in and has rested.
    let done: () -> Void

    @State private var isLit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let leave = 0.32
    private static let delay = 0.15
    private static let mark = 0.6
    private static let rest = 0.4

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
        .task {
            isLit = true
            let wait = reduceMotion ? Self.rest : Self.delay + Self.mark + Self.rest
            try? await Task.sleep(for: .seconds(wait))
            done()
        }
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

    func body(content: Content) -> some View {
        let isWaiting = entrance == .waiting
        content
            .opacity(isWaiting ? 0 : 1)
            .offset(y: isWaiting ? Spacing.s8 : 0)
            .animation(
                .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.36).delay(Double(turn) * 0.05), value: isWaiting)
    }
}

extension View {
    /// The splash over everything, on a normal opening. It leaves while Home's blocks come in.
    func opensWithSplash(_ shows: Bool) -> some View {
        modifier(Opening(shows: shows))
    }
}

private struct Opening: ViewModifier {
    @State private var entrance: Entrance
    @State private var isSplashOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(shows: Bool) {
        _entrance = State(initialValue: shows ? .waiting : .none)
        _isSplashOn = State(initialValue: shows)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.entrance, entrance)
            .accessibilityHidden(isSplashOn)
            .overlay {
                if isSplashOn { SplashView(done: handOver).transition(.opacity) }
            }
    }

    private func handOver() {
        entrance = reduceMotion ? .none : .playing
        withAnimation(reduceMotion ? nil : .easeOut(duration: SplashView.leave)) { isSplashOn = false }
        guard !reduceMotion else { return }
        Task {
            try? await Task.sleep(for: .seconds(Entrance.all))
            entrance = .none
        }
    }
}
