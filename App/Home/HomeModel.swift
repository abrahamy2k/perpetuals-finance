import Foundation
import Observation
import TradingCore

/// The session's state, fed by the demo market session and the demo account. A scripted scenario
/// holds prices still so the state stays exactly as designed; otherwise every new mark recomputes
/// equity, risk and movers.
@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview
    private(set) var account: DemoAccount
    /// Observed, so a ticket, its Review and the positions follow the demo tick.
    private(set) var markets: [LiveMarket]

    private let session: DemoMarketData
    private let holdsPrices: Bool

    init(scenario: HomeOverview.Scenario?, holdsPrices: Bool? = nil) {
        let scenario = scenario ?? .standard
        let markets = HomeOverview.demoMarkets(scenario)
        let account = DemoAccount(
            available: HomeOverview.demoAccount(scenario).available,
            positions: HomeOverview.demoPositions(scenario),
            history: scenario == .zeroBalance ? [] : DemoData.history
        )
        self.markets = markets
        self.account = account
        self.holdsPrices = holdsPrices ?? true
        // One walk step every 3 s, so a normal review does not open on a moved price. The walk itself is shared.
        session = DemoMarketData(seed: 20_261_216, markets: markets.map(\.market), stepSeconds: 3)
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, rules: DemoData.rules
        )
    }

    var allMarkets: [LiveMarket] { markets }

    func market(_ ticker: String) -> LiveMarket? {
        markets.first { $0.listing.baseAsset == ticker }
    }

    func market(symbol: String) -> LiveMarket? {
        markets.first { $0.listing.symbol == symbol }
    }

    /// The leverage of the open position on a market, the ticket's remembered leverage.
    func lastLeverage(on symbol: String) -> Int? {
        account.positions.first { $0.marketSymbol == symbol }?.leverage
    }

    var history: [ActivityEntry] { account.history }

    /// Open positions at the latest marks, riskiest first.
    var snapshots: [PositionSnapshot] {
        account.positions.compactMap { position in
            market(symbol: position.marketSymbol).map {
                position.snapshot(markPrice: $0.markPrice, rules: DemoData.rules)
            }
        }
        .sortedByRisk()
    }

    func snapshot(_ positionID: String) -> PositionSnapshot? {
        snapshots.first { $0.position.id == positionID }
    }

    /// Applies an order outcome. Returns the new position's or order's identifier.
    @discardableResult
    func apply(_ outcome: OrderOutcome) -> String {
        defer { refresh() }
        switch outcome {
        case .positionOpened(let preview), .openedAfterDelay(let preview): return account.open(preview).id
        case .limitOrderPlaced(let preview): return account.place(preview).id
        }
    }

    func addFunds(_ amount: Decimal) {
        account.addFunds(amount)
        refresh()
    }

    func apply(_ quote: SendQuote) {
        account.apply(quote)
        refresh()
    }

    func cancel(orderID: String) {
        account.cancel(orderID: orderID)
        refresh()
    }

    @discardableResult
    func close(positionID: String, share: Decimal) -> CloseEstimate? {
        guard let position = account.positions.first(where: { $0.id == positionID }),
            let mark = market(symbol: position.marketSymbol)?.markPrice
        else { return nil }
        defer { refresh() }
        return account.close(positionID: positionID, share: share, markPrice: mark)
    }

    func addMargin(positionID: String, amount: Decimal) {
        account.addMargin(positionID: positionID, amount: amount)
        refresh()
    }

    func setAutoClose(_ autoClose: AutoClose, positionID: String) {
        account.setAutoClose(autoClose, positionID: positionID)
        refresh()
    }

    /// Follows the session's prices until the view goes away.
    func follow() async {
        guard !holdsPrices else { return }
        for await event in session.events() {
            switch event {
            case .markets(let current):
                markets = current
            case .price(let market, _):
                guard let index = markets.firstIndex(where: { $0.id == market.id }) else { continue }
                markets[index] = market
            default:
                continue
            }
            refresh()
        }
    }

    private func refresh() {
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, rules: DemoData.rules
        )
    }
}
