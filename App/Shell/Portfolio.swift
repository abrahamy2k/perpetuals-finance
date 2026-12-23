import Foundation
import Observation
import TradingCore

/// The demo account's open positions for this launch: opening an order adds one, closing removes it.
@MainActor
@Observable
final class Portfolio {
    private(set) var positions: [Position] = DemoData.positions
    /// Limit orders waiting for their price. Their margin is held out of available.
    private(set) var openOrders: [OrderPreview] = []
    private(set) var available: Decimal = DemoData.account.available

    var summary: AccountSummary {
        AccountSummary(available: available + openOrders.reduce(0) { $0 + $1.margin }, snapshots: snapshots)
    }

    var snapshots: [PositionSnapshot] {
        positions.compactMap { position in
            DemoData.market(position.marketSymbol).map { position.snapshot(markPrice: $0.price, rules: DemoData.rules) }
        }
    }

    /// Places an order: a market order opens a position at once, a limit order waits.
    func place(_ preview: OrderPreview) {
        if case .limit = preview.kind {
            openOrders.insert(preview, at: 0)
            available -= preview.margin
        } else {
            open(preview)
            available -= preview.margin + preview.fee
        }
    }

    func cancel(_ order: OrderPreview) {
        guard let index = openOrders.firstIndex(of: order) else { return }
        openOrders.remove(at: index)
        available += order.margin
    }

    private func open(_ preview: OrderPreview) {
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
        guard let snapshot = snapshots.first(where: { $0.position.id == position.id }) else { return }
        available += snapshot.closeEstimate(share: 1, rules: DemoData.rules).returnedToAvailable
        positions.removeAll { $0.id == position.id }
    }
}
