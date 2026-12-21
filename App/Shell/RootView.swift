import DesignSystem
import SwiftUI
import TradingCore

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case markets
    case positions
    case wallet

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .markets: "Markets"
        case .positions: "Positions"
        case .wallet: "Wallet"
        }
    }

    /// Asset name of the tab icon (Abraham's Tabler set), swappable in one place.
    var icon: String {
        switch self {
        case .home: "UI/home"
        case .markets: "UI/markets"
        case .positions: "UI/stack-2"
        case .wallet: "UI/wallet"
        }
    }
}

/// Registers Archivo once per process, for the app and for previews.
enum BundledFonts {
    static let registered = Archivo.register()
}

struct RootView: View {
    let configuration: LaunchConfiguration

    @State private var model: HomeModel
    @State private var selection = AppTab.home
    @State private var send: SendModel?
    @State private var result: SendResult?
    @State private var resultAfterSheet: SendResult?
    @State private var path: [TradeRoute] = []
    @State private var picking = false
    @State private var pickedAfterSheet: String?
    @State private var addingFunds = false
    @State private var dockHeight: CGFloat = 0
    @State private var bannerHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: LaunchConfiguration) {
        _ = BundledFonts.registered
        self.configuration = configuration
        _model = State(
            initialValue: HomeModel(
                scenario: configuration.scenario,
                holdsPrices: configuration.scenario != nil,
                feed: configuration.feed,
                marks: configuration.marks
            )
        )
    }

    var body: some View {
        DisplayPreferencesReader(
            forced: DisplayPreferences(
                increaseContrast: configuration.increaseContrast,
                reduceTransparency: configuration.reduceTransparency
            )
        ) {
            NavigationStack(path: $path) {
                ZStack {
                    Color.bgCanvas.ignoresSafeArea()
                    switch selection {
                    case .home:
                        HomeView(overview: model.overview, perform: perform) { path.append(.position($0)) }
                    case .markets:
                        MarketsView(
                            markets: model.allMarkets,
                            feed: model.feed,
                            lastUpdate: model.lastUpdate,
                            retry: model.retry,
                            open: { path.append(.market($0)) }
                        )
                    case .positions:
                        PositionsView(model: model) { path.append(.position($0)) }
                    case .wallet:
                        WalletView(model: model, addFunds: { addingFunds = true }, send: { perform(.send) })
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Dock(selection: $selection) { picking = true }
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            dockHeight = $0
                        }
                }
                .navigationDestination(for: TradeRoute.self, destination: destination)
            }
            .sheet(isPresented: $picking, onDismiss: openPicked) {
                MarketPickerSheet(
                    markets: model.allMarkets,
                    close: { picking = false },
                    pick: { ticker in
                        pickedAfterSheet = ticker
                        picking = false
                    }
                )
            }
            .sheet(item: $send, onDismiss: showResult) { send in
                SendSheet(model: send, close: { self.send = nil }, finished: finish)
            }
            .fullScreenCover(item: $result) { result in
                SendResultView(
                    outcome: result.outcome,
                    quote: result.quote,
                    done: { self.result = nil },
                    primary: { primary(for: result) }
                )
            }
            .sheet(isPresented: $addingFunds) {
                AddFundsSheet(
                    available: model.account.available,
                    fails: configuration.addFundsFails,
                    add: { amount in
                        model.addFunds(amount)
                        addingFunds = false
                    },
                    close: { addingFunds = false }
                )
            }
        }
        // A confirmation floats at the bottom, 8 pt above the dock (or a pinned bar), over the content: it covers
        // no heading and moves nothing (flows.md §6 v2.4). Status banners stay at the top of their screens.
        .overlay(alignment: .bottom) {
            if let banner = model.banner {
                ConfirmationBannerView(text: banner.text, dismiss: model.dismissBanner)
                    // A new identity per confirmation, so a replacing banner is announced again (M1).
                    .id(model.bannerSerial)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
                    .padding(.bottom, (bannerClearance ?? dockHeight) + Spacing.s8)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Spacing.s8)))
            }
        }
        .animation(.snappy, value: model.banner)
        .environment(\.pricesStale, model.isStale)
        .environment(\.bannerSpace, model.banner == nil ? 0 : bannerHeight + Spacing.s8)
        .preferredColorScheme(.dark)
        .task { await model.follow() }
        .task {
            if let seconds = configuration.staleAfter {
                try? await Task.sleep(for: .seconds(seconds))
                model.goStale()
            }
        }
        .task {
            if let move = configuration.fixtureMove {
                try? await Task.sleep(for: .seconds(10))
                model.move(move.ticker, to: move.price)
            }
        }
    }

    private func perform(_ action: HomeOverview.ActionKind) {
        switch action {
        case .send:
            send = SendModel(available: model.overview.available, outcome: configuration.sendOutcome)
        case .trade:
            picking = true
        case .addFunds:
            addingFunds = true
        }
    }

    private func openPicked() {
        guard let ticker = pickedAfterSheet else { return }
        pickedAfterSheet = nil
        path.append(.market(ticker))
    }

    /// The pinned bar under the top screen of the stack, or nil on a tab root where the dock is.
    private var bannerClearance: CGFloat? {
        switch path.last {
        case nil: nil
        case .market(let ticker)?: model.bannerClearances["market.\(ticker)"] ?? 0
        case .ticket?: model.bannerClearances["ticket"] ?? 0
        case .position(let id)?: model.bannerClearances["position.\(id)"] ?? 0
        }
    }

    @ViewBuilder
    private func destination(_ route: TradeRoute) -> some View {
        switch route {
        case .market(let ticker):
            if let market = model.market(ticker) {
                MarketDetailView(
                    market: market,
                    available: model.overview.available,
                    activity: model.history,
                    stale: model.isStale,
                    lastUpdate: model.lastUpdate,
                    back: { path.removeLast() },
                    trade: { path.append(.ticket(ticker, $0)) },
                    reportClearance: { model.bannerClearances["market.\(ticker)"] = $0 }
                )
            }
        case .ticket(let ticker, let direction):
            if let market = model.market(ticker) {
                OrderTicketView(
                    market: market.market,
                    direction: direction,
                    available: model.overview.available,
                    lastLeverage: model.lastLeverage(on: market.listing.symbol),
                    answer: configuration.orderAnswer,
                    session: model,
                    addFunds: { addingFunds = true },
                    back: { path.removeLast() },
                    finished: { outcome, view in
                        let id = model.apply(outcome)
                        path.removeAll()
                        guard view else { return }
                        selection = .positions
                        if case .limitOrderPlaced = outcome { return }
                        path.append(.position(id))
                    }
                )
            }
        case .position(let id):
            PositionDetailView(
                model: model, positionID: id, back: { path.removeLast() }, answer: configuration.orderAnswer
            )
        }
    }

    private func finish(_ outcome: SendOutcome, _ quote: SendQuote) {
        if outcome.movesFunds { model.apply(quote) }
        resultAfterSheet = SendResult(outcome: outcome, quote: quote)
        send = nil
    }

    private func showResult() {
        result = resultAfterSheet
        resultAfterSheet = nil
    }

    private func primary(for result: SendResult) {
        self.result = nil
        switch result.outcome {
        case .sent:
            selection = .positions
        case .unknown:
            selection = .wallet
        case .notSent, .rejected:
            let retry = SendModel(available: model.overview.available, outcome: configuration.sendOutcome)
            retry.restore(from: result.quote)
            send = retry
        }
    }
}

/// A finished send, shown full screen once the sheet has gone.
struct SendResult: Identifiable {
    let outcome: SendOutcome
    let quote: SendQuote
    let id = UUID()
}
