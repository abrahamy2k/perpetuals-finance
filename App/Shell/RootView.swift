import DesignSystem
import SwiftUI
import TradingCore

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
        case .positions: "UI/positions"
        case .wallet: "UI/wallet"
        }
    }
}

/// Registers Archivo once per process, for the app and for previews.
enum BundledFonts {
    static let registered = Archivo.register()
}

/// A destination that comes later in the build order. Opened from controls on Home so none of them is dead.
struct PendingDestination: Identifiable, Hashable {
    let title: String
    var id: String { title }
}

struct RootView: View {
    let configuration: LaunchConfiguration

    @State private var model: HomeModel
    @State private var selection = AppTab.home
    @State private var pending: PendingDestination?

    init(configuration: LaunchConfiguration) {
        _ = BundledFonts.registered
        self.configuration = configuration
        _model = State(initialValue: HomeModel(scenario: configuration.scenario))
    }

    var body: some View {
        DisplayPreferencesReader(
            forced: DisplayPreferences(
                increaseContrast: configuration.increaseContrast,
                reduceTransparency: configuration.reduceTransparency
            )
        ) {
            ZStack {
                Color.bgCanvas.ignoresSafeArea()
                switch selection {
                case .home:
                    HomeView(overview: model.overview, open: { pending = $0 })
                default:
                    PendingScreen(title: selection.title)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Dock(selection: $selection) {
                    pending = PendingDestination(title: "New trade")
                }
            }
            .sheet(item: $pending) { destination in
                PendingScreen(title: destination.title)
                    .presentationDetents([.medium])
                    .presentationBackground(Color.bgSheet)
            }
        }
        .preferredColorScheme(.dark)
        .task { await model.follow() }
    }
}

/// Placeholder for a screen that is built next in the build order.
struct PendingScreen: View {
    let title: String

    var body: some View {
        VStack(spacing: Spacing.s8) {
            Text(title)
                .textStyle(.wideSection)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("This screen is next in the build.")
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.s24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
