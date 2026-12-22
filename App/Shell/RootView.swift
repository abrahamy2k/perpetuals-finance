import DesignSystem
import SwiftUI
import TradingCore

/// Registers Archivo once per process, for the app and for previews.
enum BundledFonts {
    static let registered = Archivo.register()
}

struct RootView: View {
    let configuration: LaunchConfiguration

    @State var model: HomeModel
    @State var selection = AppTab.home
    @State private var send: SendModel?
    @State private var result: SendResult?
    @State private var resultAfterSheet: SendResult?
    @State var path: [TradeRoute] = []
    /// The result of an opening, over the whole app, and whether Review has left so it may be drawn.
    @State var opened: OrderOutcome?
    @State var mayDraw = false
    @State private var picking = false
    @State private var pickedAfterSheet: String?
    @State private var addingFunds = false
    @State private var dockHeight: CGFloat = 0
    @State private var bannerHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var deviceReducesMotion
    @Environment(\.colorSchemeContrast) private var contrast

    init(configuration: LaunchConfiguration) {
        _ = BundledFonts.registered
        self.configuration = configuration
        let model = HomeModel(
            scenario: configuration.scenario,
            holdsPrices: configuration.scenario != nil,
            feed: configuration.feed,
            marks: configuration.marks,
            whileAway: configuration.whileAway
        )
        model.resolveOutcome = configuration.resolveOutcome
        model.resolveAfter = configuration.resolveAfter
        model.writeAnswer = configuration.orderAnswer
        _model = State(initialValue: model)
    }

    var body: some View {
        tracked(withBanners(Opening(isOn: configuration.showsSplash, holds: configuration.holdsSplash) { screens }))
            .environment(\.reducesMotion, reduceMotion)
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
                    try? await Task.sleep(for: .seconds(configuration.fixtureAfter))
                    model.move(move.ticker, to: move.price)
                }
            }
    }

    private var screens: some View {
        DisplayPreferencesReader(
            forced: DisplayPreferences(
                increaseContrast: configuration.increaseContrast,
                reduceTransparency: configuration.reduceTransparency
            )
        ) {
            withSheets(withOpening(stack))
        }
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            tabContent
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Dock(selection: $selection) { picking = true }
                        .enters(.dock)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            dockHeight = $0
                        }
                }
                .navigationDestination(for: TradeRoute.self, destination: destination)
        }
    }

    private func withSheets(_ content: some View) -> some View {
        content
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
                    available: model.account.available,
                    done: { self.result = nil },
                    primary: { primary(for: result) }
                )
            }
            .sheet(isPresented: $addingFunds) {
                AddFundsSheet(
                    available: model.account.available,
                    fails: configuration.addFundsFails,
                    add: { amount in
                        if model.addFunds(amount) { addingFunds = false }
                    },
                    close: { addingFunds = false },
                    viewWallet: showWallet,
                    unknown: configuration.addFundsUnknown,
                    pending: { model.beginPending(.addFunds(amount: $0)) }
                )
            }
    }

    private func withBanners(_ content: some View) -> some View {
        content
            // A confirmation floats at the bottom, 8 pt above the dock (or a pinned bar), over the content: it covers
            // no heading and moves nothing (flows.md §6 v2.4). Status banners stay at the top of their screens.
            .overlay(alignment: .bottom) { banners }
            // The banners sit outside the preferences reader, so they take the contrast's danger colour here.
            .environment(\.dangerColor, overlayDanger)
            .animation(.snappy, value: model.banner)
            .animation(.snappy, value: model.eventBanner)
            .environment(\.pricesStale, model.isStale)
            .environment(\.bannerSpace, bannerSpaceHeight)
    }

    private func tracked(_ content: some View) -> some View {
        content
            .onChange(of: selection, initial: true) { _, tab in tabChanged(tab) }
            .onChange(of: path) { _, new in pathChanged(new) }
    }

    private func perform(_ action: HomeOverview.ActionKind) {
        switch action {
        case .send:
            send = makeSend()
        case .trade:
            picking = true
        case .addFunds:
            addingFunds = true
        }
    }

    private func openPicked() {
        guard let ticker = pickedAfterSheet else { return }
        pickedAfterSheet = nil
        // + and Home Trade go straight to the ticket, Long preselected and switchable.
        path.append(.ticket(ticker, .long))
    }

    private var tabContent: some View {
        ZStack {
            Color.bgCanvas.ignoresSafeArea()
            switch selection {
            case .home:
                homeView
            case .markets:
                MarketsView(
                    markets: model.allMarkets,
                    feed: model.feed,
                    lastUpdate: model.lastUpdate,
                    retry: model.retry,
                    open: { path.append(.market($0)) }
                )
            case .positions:
                PositionsView(
                    model: model, openPosition: { path.append(.position($0)) },
                    openPending: { path.append(.pending($0)) },
                    browseMarkets: { selection = .markets }
                )
            case .wallet:
                WalletView(model: model, addFunds: { addingFunds = true }, send: { perform(.send) })
            }
        }
    }

    private var homeView: some View {
        HomeView(
            overview: model.overview, perform: perform,
            openPosition: { path.append(.position($0)) },
            slot: model.homeSlot, feed: model.feed, isDelayed: model.isDelayed,
            lastUpdate: model.lastUpdate, retry: model.retry,
            viewAway: { viewAway($0) },
            whileAway: model.whileAway, viewWhileAway: viewWhileAway,
            openMarket: { path.append(.market($0)) }, viewAllMarkets: { selection = .markets }
        )
    }

    @ViewBuilder private var banners: some View {
        if let event = model.eventBanner {
            EventBannerView(
                event: event,
                open: {
                    model.markSeen(event.id)
                    path.append(.position(event.id))
                },
                dismiss: model.dismissEvent
            )
            .id(event.id)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
            .padding(.bottom, bannerBottom)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Spacing.s8)))
        } else if let banner = model.banner {
            ConfirmationBannerView(text: banner.text, dismiss: model.dismissBanner, isOutcome: banner.isOutcome)
                // A new identity per confirmation, so a replacing banner is announced again.
                .id(model.bannerSerial)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
                .padding(.bottom, bannerBottom)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Spacing.s8)))
        }
    }

    /// The pinned bar under the top screen of the stack, or nil on a tab root where the dock is.
    private var bannerClearance: CGFloat? {
        switch path.last {
        case nil: nil
        case .market(let ticker)?: model.bannerClearances["market.\(ticker)"] ?? 0
        case .ticket?: model.bannerClearances["ticket"] ?? 0
        case .position(let id)?: model.bannerClearances["position.\(id)"] ?? 0
        case .pending?: 0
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
                    priceHistory: model.priceHistory[market.listing.symbol],
                    activity: model.history,
                    positions: model.snapshots.filter { $0.position.marketSymbol == market.listing.symbol },
                    openPosition: { path.append(.position($0)) },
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
                    opened: { opened = $0 },
                    reviewClosed: { mayDraw = opened != nil },
                    finished: { outcome, view in
                        model.apply(outcome)
                        path.removeAll()
                        // A placed limit has opened nothing: Done goes home, View order to where it waits.
                        selection = view ? .positions : .home
                    }
                )
            }
        case .pending(let id):
            PendingOrderView(model: model, pendingID: id, back: { path.removeLast() })
        case .position(let id):
            PositionDetailView(
                model: model, positionID: id, back: { path.removeLast() }, answer: configuration.orderAnswer,
                browseMarkets: {
                    path.removeAll()
                    selection = .markets
                }
            )
        }
    }

    /// A Send flow that knows the account's pending sends, so the same send is blocked while one is checked.
    private func makeSend() -> SendModel {
        let send = SendModel(available: { [model] in model.account.available }, outcome: configuration.sendOutcome)
        send.pendingDuplicate = { [model] amount, address in
            model.account.pendingSendDuplicate(amount: amount, address: address)
        }
        return send
    }

    private func finish(_ outcome: SendOutcome, _ quote: SendQuote) {
        resultAfterSheet = SendResult(outcome: model.settle(outcome, quote), quote: quote)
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
            let retry = makeSend()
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

/// Small reactions and measures of the root, kept apart so the view type stays short.
extension RootView {
    private var reduceMotion: Bool { configuration.reduceMotion || deviceReducesMotion }

    private func tabChanged(_ tab: AppTab) {
        model.isOnHome = tab == .home && path.isEmpty
    }

    private func pathChanged(_ new: [TradeRoute]) {
        model.isOnHome = selection == .home && new.isEmpty
        if case .position(let id)? = new.last {
            model.visiblePositionID = id
        } else {
            model.visiblePositionID = nil
        }
    }

    private func viewAway(_ slot: HomeSlot) {
        if case .away(let event) = slot {
            model.markSeen(event.id)
            path.append(.position(event.id))
        } else {
            model.markSeen()
            selection = .positions
        }
    }

    /// View on While you were away: the card goes, and one event opens its position, two or more open Positions.
    private func viewWhileAway() {
        let events = model.whileAway
        model.dismissWhileAway()
        if events.count == 1, let event = events.first {
            path.append(.position(event.id))
        } else {
            selection = .positions
        }
    }

    /// The Wallet tab from any screen, for funds still being checked.
    private func showWallet() {
        addingFunds = false
        path.removeAll()
        selection = .wallet
    }

    private var bannerBottom: CGFloat {
        let clearance: CGFloat = bannerClearance ?? dockHeight
        return clearance + Spacing.s8
    }

    private var overlayDanger: Color {
        let increased: Bool = configuration.increaseContrast || contrast == .increased
        return increased ? .riskDangerIncreasedContrast : .riskDanger
    }

    private var bannerSpaceHeight: CGFloat {
        let showing: Bool = model.banner != nil || model.eventBanner != nil
        return showing ? bannerHeight + Spacing.s8 : 0
    }
}
