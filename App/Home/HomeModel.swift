import Observation
import TradingCore

/// Home's state, fed by the demo market session. A scripted scenario holds prices still so the
/// state stays exactly as designed; otherwise every new mark recomputes equity, risk and movers.
@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview

    private let session: DemoMarketData
    private let holdsPrices: Bool
    @ObservationIgnored private var markets: [LiveMarket]

    init(scenario: HomeOverview.Scenario?) {
        let markets = HomeOverview.demoMarkets(scenario ?? .standard)
        self.markets = markets
        holdsPrices = scenario != nil
        session = DemoMarketData(seed: 20_261_216, markets: markets.map(\.market))
        overview = Self.overview(markets)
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
            overview = Self.overview(markets)
        }
    }

    private static func overview(_ markets: [LiveMarket]) -> HomeOverview {
        HomeOverview(account: DemoData.account, positions: DemoData.positions, markets: markets, rules: DemoData.rules)
    }
}
