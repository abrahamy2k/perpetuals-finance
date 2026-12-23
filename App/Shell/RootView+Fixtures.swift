import SwiftUI
import TradingCore

/// The scripted moments of a visit, from its launch arguments.
extension RootView {
    func playFixtures() async {
        guard let move = configuration.fixtureMove else { return }
        try? await Task.sleep(for: .seconds(configuration.fixtureAfter))
        model.prices.move(move.ticker, to: move.price)
    }

    func playLateLiquidation() async {
        guard let ticker = configuration.lateLiquidation else { return }
        try? await Task.sleep(for: .seconds(configuration.lateLiquidationAfter ?? configuration.fixtureAfter))
        guard let snapshot = model.snapshots.first(where: { $0.position.marketSymbol == "\(ticker)-USD" }) else {
            return
        }
        model.liquidateLate(
            snapshot.position.id, price: snapshot.liquidationPrice, at: Date().addingTimeInterval(-60))
    }
}
