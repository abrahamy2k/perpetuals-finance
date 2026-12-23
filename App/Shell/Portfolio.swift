import Foundation
import Observation
import TradingCore

/// The demo account's open positions for this launch: opening an order adds one, closing removes it.
@MainActor
@Observable
final class Portfolio {
    private(set) var positions: [Position] = DemoData.positions

    var snapshots: [PositionSnapshot] {
        positions.compactMap { position in
            DemoData.market(position.marketSymbol).map { position.snapshot(markPrice: $0.price, rules: DemoData.rules) }
        }
    }

    func open(_ preview: OrderPreview) {
        let position = Position(
            id: UUID().uuidString,
            marketSymbol: preview.marketSymbol,
            direction: preview.direction,
            leverage: preview.leverage,
            margin: preview.margin,
            size: preview.size,
            entryPrice: preview.entryPrice,
            autoClose: preview.autoClose
        )
        positions.insert(position, at: 0)
    }

    func close(_ position: Position) {
        positions.removeAll { $0.id == position.id }
    }
}
