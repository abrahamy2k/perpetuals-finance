import DesignSystem
import SwiftUI
import TradingCore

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
    @State private var presenter = NoticePresenter()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        model.addFundsAnswer = configuration.addFundsAnswer
        _model = State(initialValue: model)
    }

    var body: some View {
        tracked(withBanners(screens))
            .opensWithSplash(configuration.showsSplash)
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
            withSheets(stack)
        }
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            tabContent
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
    }

    private func withSheets(_ content: some View) -> some View {
        content
            .sheet(isPresented: $picking, onDismiss: openPicked) {
                MarketPickerSheet(
                    markets: model.allMarkets,
                    recent: model.memory.recent,
                    close: { picking = false },
                    pick: { ticker in
                        pickedAfterSheet = ticker
                        picking = false
                    }
                )
            }
            .sheet(item: $send, onDismiss: showResult) { send in
                SendSheet(model: send, session: model, close: { self.send = nil }, finished: finish)
            }
            .fullScreenCover(item: $result) { result in
                SendResultView(
                    outcome: result.outcome,
                    quote: result.quote,
                    available: model.account.available,
                    done: { self.result = nil },
                    retry: { sendAgain(result.quote) },
                    viewWallet: showWallet
                )
            }
            .addFundsSheet(isPresented: $addingFunds, session: model)
            .onChange(of: model.walletRequests) { showWallet() }
    }

    private func withBanners(_ content: some View) -> some View {
        content
            // A confirmation floats at the bottom, 8 pt above the dock (or a pinned bar), over the content: it covers
            // no heading and moves nothing (flows.md §6 v2.4). Status banners stay at the top of their screens.
            .overlay(alignment: .bottom) { banners }
            // The banners sit outside the preferences reader, so they take the contrast's danger colour here.
            .environment(\.dangerColor, overlayDanger)
            .animation(.easeOut(duration: 0.2), value: model.notices.current)
            .animation(.easeOut(duration: 0.2), value: presenter.isCovered)
            .task(id: model.notices.current) {
                await presenter.follow(model.notices.current, danger: overlayDanger) { model.dismissNotice($0) }
            }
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
            send = makeSend(outcome: configuration.sendOutcome)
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
                    recent: model.memory.recent,
                    feed: model.feed,
                    lastUpdate: model.lastUpdate,
                    retry: model.retry,
                    open: { path.append(.market($0)) }
                )
            case .positions:
                PositionsView(
                    model: model, openPosition: { path.append(.position($0)) },
                    openPending: { path.append(.order(.pending($0))) },
                    openOrder: { path.append(.order(.resting($0))) },
                    browseMarkets: { selection = .markets }
                )
            case .wallet:
                WalletView(
                    model: model, addFunds: { addingFunds = true }, send: { perform(.send) },
                    isHidden: $model.isBalanceHidden)
            }
        }
    }

    private var homeView: some View {
        HomeView(
            overview: model.overview, perform: perform,
            openPosition: { id, addsMargin in
                path.append(.position(id, addsMargin: addsMargin && model.pendingWrite(onPosition: id) == nil))
            },
            slot: model.homeSlot, feed: model.feed, isDelayed: model.isDelayed,
            lastUpdate: model.lastUpdate, retry: model.retry,
            viewAway: { viewAway($0) },
            whileAway: model.whileAway, viewWhileAway: viewWhileAway,
            openMarket: { path.append(.market($0)) }, viewAllMarkets: { selection = .markets },
            isBalanceHidden: $model.isBalanceHidden
        )
    }

    /// It rises 8 pt as it fades in over 200 ms, and only fades as it leaves, over 160.
    private var bannerTransition: AnyTransition {
        .asymmetric(
            insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Spacing.s8)),
            removal: .opacity.animation(.easeIn(duration: 0.16)))
    }

    @ViewBuilder private var banners: some View {
        if let notice = model.notices.current, !presenter.isCovered {
            NoticeBanner(
                notice: notice,
                open: { id in
                    model.markSeen(id)
                    path.append(.position(id))
                },
                dismiss: { model.dismissNotice(notice.id) }
            )
            // A new identity per notice, so a replacing one is announced again.
            .id(notice.id)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
            .padding(.bottom, bannerBottom)
            .transition(bannerTransition)
        }
    }

    /// The pinned bar under the top screen of the stack, or nil on a tab root where the dock is.
    private var bannerClearance: CGFloat? {
        switch path.last {
        case nil: nil
        case .market(let ticker)?: model.bannerClearances["market.\(ticker)"] ?? 0
        case .ticket?: model.bannerClearances["ticket"] ?? 0
        case .position(let id, _)?: model.bannerClearances["position.\(id)"] ?? 0
        case .order?: 0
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
                    finished: { outcome, id, view in
                        path.removeAll()
                        selection = .positions
                        guard view, !outcome.isLimit else { return }
                        path.append(.position(id))
                    }
                )
            }
        case .order(let order):
            OrderDetailView(model: model, order: order, back: { path.removeLast() })
        case .position(let id, let addsMargin):
            PositionDetailView(
                model: model, positionID: id, back: { path.removeLast() }, answer: configuration.orderAnswer,
                addsMargin: addsMargin)
        }
    }

    /// A Send flow that knows the account's pending sends, so the same send is blocked while one is checked.
    private func makeSend(outcome: SendOutcome) -> SendModel {
        let send = SendModel(available: { [model] in model.account.available }, outcome: outcome)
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

    /// The same send, on Review and on its way at once. A second try always goes through.
    private func sendAgain(_ quote: SendQuote) {
        result = nil
        let retry = makeSend(outcome: .sent)
        retry.restore(from: quote)
        send = retry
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
    private func tabChanged(_ tab: AppTab) {
        model.isOnHome = tab == .home && path.isEmpty
    }

    private func pathChanged(_ new: [TradeRoute]) {
        if case .ticket(let ticker, _)? = new.last { model.memory.traded(ticker) }
        model.isOnHome = selection == .home && new.isEmpty
        if case .position(let id, _)? = new.last {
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
        send = nil
        result = nil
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
        let showing: Bool = model.notices.current != nil
        return showing ? bannerHeight + Spacing.s8 : 0
    }
}
