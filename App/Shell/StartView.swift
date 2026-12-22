import DesignSystem
import SwiftUI
import TradingCore
import UIKit

/// Registers Archivo once per process, for the app and for previews.
enum BundledFonts {
    static let registered = Archivo.register()
}

/// The app under its splash. The splash holds until the visit has prices and the mark has been seen at rest; then it
/// leaves while Home's blocks come in.
struct StartView: View {
    let configuration: LaunchConfiguration

    @State private var visit: VisitStart
    @State private var phase: SplashPhase
    /// Live prices are taking long.
    @State private var isSlow = false
    @Environment(\.accessibilityReduceMotion) private var deviceReducesMotion

    private var reduceMotion: Bool { configuration.reduceMotion || deviceReducesMotion }

    init(configuration: LaunchConfiguration) {
        _ = BundledFonts.registered
        self.configuration = configuration
        _visit = State(initialValue: VisitStart(configuration: configuration))
        // Live prices always open on the splash: there is nothing to show until they answer.
        _phase = State(initialValue: configuration.showsSplash || configuration.prices == .live ? .on : .over)
    }

    var body: some View {
        ZStack {
            Color.bgCanvas.ignoresSafeArea()
            if let model = visit.model {
                RootView(configuration: configuration, model: model)
                    .environment(\.hasEntered, phase != .on)
                    .accessibilityHidden(phase == .on)
            }
            if phase != .over { splash }
        }
        .environment(\.reducesMotion, reduceMotion)
        .preferredColorScheme(.dark)
        .task(id: visit.attempt) { await start() }
    }

    private var splash: some View {
        SplashView(
            isSlow: isSlow, hasFailed: visit.hasFailed, tryAgain: visit.tryAgain,
            openExamples: {
                visit.openExamples()
                Task { await handOver() }
            }
        )
        .opacity(phase == .leaving ? 0 : 1)
        .allowsHitTesting(phase == .on)
        .accessibilityHidden(phase == .leaving)
    }

    /// The splash goes on to Home by itself, once there are prices and the mark has been seen at rest.
    private func start() async {
        guard phase == .on, !configuration.holdsSplash else { return }
        isSlow = false
        let seen = Task { await pause(SplashTimeline.seen(reduceMotion: reduceMotion)) }
        let slow = Task {
            try? await Task.sleep(for: .milliseconds(SplashTimeline.slowLine))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { isSlow = true } }
        }
        let isReady = await visit.prepare()
        slow.cancel()
        guard isReady else { return }
        await seen.value
        guard !Task.isCancelled, phase == .on else { return }
        visit.openLive()
        await handOver()
    }

    private func handOver() async {
        // One turn with Home under the splash, final and waiting, so its blocks have a place to come in from.
        await pause(32)
        let seconds = reduceMotion ? 0.12 : Double(SplashTimeline.handOver) / 1_000
        withAnimation(.easeOut(duration: seconds)) { phase = .leaving }
        await pause(SplashTimeline.handOver)
        phase = .over
        // VoiceOver starts from the top of Home.
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private func pause(_ milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}
