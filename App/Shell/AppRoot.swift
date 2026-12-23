import DesignSystem
import SwiftUI
import TradingCore

/// Registers Archivo once per process, for the app and for previews.
enum BundledFonts {
    static let registered = Archivo.register()
}

/// What is under the splash. Every normal opening asks for live prices at once; when they are in, and the mark has
/// rested, the splash leaves while Home's blocks come in. If they do not answer the person chooses: try again, or
/// example prices. A visit never moves from live prices to example ones, or back, by itself.
struct AppRoot: View {
    let configuration: LaunchConfiguration

    @State private var model: HomeModel?
    @State private var entrance: Entrance
    @State private var splash: SplashView.Stage?
    /// One per try at live prices.
    @State private var attempt = 0
    @State private var sheetRoom = CGFloat.infinity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: LaunchConfiguration) {
        _ = BundledFonts.registered
        self.configuration = configuration
        let opensAtOnce = configuration.prices == .table && !configuration.showsSplash
        _model = State(initialValue: opensAtOnce ? HomeModel(configuration) : nil)
        _entrance = State(initialValue: opensAtOnce ? .none : .waiting)
        _splash = State(initialValue: opensAtOnce ? nil : .resting)
    }

    var body: some View {
        ZStack {
            Color.bgCanvas.ignoresSafeArea()
            if let model {
                RootView(configuration: configuration, model: model)
                    .environment(\.entrance, entrance)
                    .environment(\.sheetRoom, sheetRoom)
                    .accessibilityHidden(splash != nil)
            }
            if let splash {
                SplashView(stage: splash, retry: retry, openExample: { open(.example) })
                    .task(id: attempt) { await start() }
                    // Outermost, or the splash would cut away instead of fading, and over Home while it leaves.
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .background {
            // The screen between its safe areas, less the gap a full sheet leaves over it.
            Color.clear
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height - Spacing.s12
                } action: {
                    sheetRoom = $0
                }
                .ignoresSafeArea(.keyboard)
        }
        .preferredColorScheme(.dark)
    }

    private func retry() {
        withAnimation(.easeOut(duration: 0.2)) { splash = .resting }
        attempt += 1
    }

    /// Never before the mark is in and has rested.
    private func start() async {
        let reduceMotion = reduceMotion
        let rested = Task { await SplashView.rested(reduceMotion: reduceMotion) }
        switch configuration.prices {
        case .live:
            await startLive(rested)
        case .failed:
            await rested.value
            fail()
        case .table, .example:
            await rested.value
            guard !Task.isCancelled else { return }
            open(configuration.prices)
        }
    }

    private func startLive(_ rested: Task<Void, Never>) async {
        let feed = LiveFeed()
        // Seen only if it takes long, so a quick start shows the mark alone.
        let line = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { splash = .slow }
            AccessibilityNotification.Announcement("Getting live prices").post()
        }
        let started = await feed.start()
        line.cancel()
        guard started else { return fail() }
        await rested.value
        // The positions are placed around the price of the moment Home appears.
        guard !Task.isCancelled, let account = feed.opening() else { return feed.stop() }
        handOver(HomeModel(live: feed, account: account))
    }

    private func fail() {
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.2)) { splash = .failed }
        AccessibilityNotification.ScreenChanged().post()
    }

    private func open(_ prices: PriceSource) {
        let example = prices == .example ? HomeModel(example: SavedMarkets.load()) : nil
        handOver(example ?? HomeModel(configuration))
    }

    /// The splash leaves and the app arrives under it, together.
    private func handOver(_ opened: HomeModel) {
        opened.answer(as: configuration)
        model = opened
        Task {
            // Home is laid out under the splash before it starts to leave.
            try? await Task.sleep(for: .milliseconds(50))
            entrance = reduceMotion ? .none : .playing
            withAnimation(reduceMotion ? nil : .easeOut(duration: SplashView.leave)) { splash = nil }
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(Entrance.all))
            entrance = .none
        }
    }
}

extension HomeModel {
    /// The example table, in the state the launch arguments ask for.
    convenience init(_ configuration: LaunchConfiguration) {
        self.init(
            scenario: configuration.scenario,
            holdsPrices: configuration.scenario != nil,
            feed: configuration.feed,
            marks: configuration.marks,
            whileAway: configuration.whileAway
        )
        answer(as: configuration)
    }

    /// How the simulated venue answers in this visit. Orders and money are simulated on live prices too.
    func answer(as configuration: LaunchConfiguration) {
        resolveOutcome = configuration.resolveOutcome
        resolveAfter = configuration.resolveAfter
        writeAnswer = configuration.orderAnswer
        addFundsAnswer = configuration.addFundsAnswer
    }
}
