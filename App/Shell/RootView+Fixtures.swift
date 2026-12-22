import SwiftUI
import TradingCore

/// The scripted moments of a visit, from its launch arguments.
extension RootView {
    func playFixtures() async {
        guard configuration.fixtureMove != nil || configuration.lateLiquidation != nil else { return }
        try? await Task.sleep(for: .seconds(configuration.fixtureAfter))
        if let move = configuration.fixtureMove { model.prices.move(move.ticker, to: move.price) }
        if let ticker = configuration.lateLiquidation {
            guard let snapshot = model.snapshots.first(where: { $0.position.marketSymbol == "\(ticker)-USD" }) else {
                return
            }
            model.liquidateLate(
                snapshot.position.id, price: snapshot.liquidationPrice, at: Date().addingTimeInterval(-60))
        }
    }
}
