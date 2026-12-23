import DesignSystem
import SwiftUI
import TradingCore

/// The market the trade flow is open on. `nil` while the picker is up or the flow is closed.
struct TradeSelection: Identifiable, Hashable {
    let market: Market
    var direction: Direction = .long

    var id: String { market.symbol }
}

extension RiskState {
    var tint: Color {
        switch self {
        case .safe: .riskSafe
        case .caution: .riskCaution
        case .danger: .riskDanger
        }
    }

    var label: String {
        switch self {
        case .safe: "Safe"
        case .caution: "Caution"
        case .danger: "Danger"
        }
    }
}
