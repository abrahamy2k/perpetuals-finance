import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case markets
    case positions
    case wallet

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .markets: "Markets"
        case .positions: "Positions"
        case .wallet: "Wallet"
        }
    }

    /// Asset name of the tab icon (Abraham's Tabler set), swappable in one place.
    var icon: String {
        switch self {
        case .home: "UI/home"
        case .markets: "UI/markets"
        case .positions: "UI/stack-2"
        case .wallet: "UI/wallet"
        }
    }
}
