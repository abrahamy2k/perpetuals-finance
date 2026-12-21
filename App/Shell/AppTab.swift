import Foundation

/// The four destinations of the dock, in their order.
enum AppTab: String, CaseIterable, Identifiable {
    case home
    case markets
    case positions
    case wallet

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .markets: "Markets"
        case .positions: "Positions"
        case .wallet: "Wallet"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .markets: "chart.bar"
        case .positions: "clock.arrow.circlepath"
        case .wallet: "wallet.bifold"
        }
    }
}
