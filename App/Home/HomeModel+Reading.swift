import TradingCore

/// What the screens look up in the session.
extension HomeModel {
    var allMarkets: [LiveMarket] { markets }

    func market(_ ticker: String) -> LiveMarket? {
        markets.first { $0.listing.baseAsset == ticker }
    }

    func market(symbol: String) -> LiveMarket? {
        markets.first { $0.listing.symbol == symbol }
    }

    /// The leverage last chosen on a market, or that of its open position: what the ticket starts from.
    func lastLeverage(on symbol: String) -> Int? {
        memory.leverage[symbol] ?? account.positions.first { $0.marketSymbol == symbol }?.leverage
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
}
