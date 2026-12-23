import DesignSystem
import SwiftUI
import TradingCore

/// The app shell: the selected screen, with the Liquid Glass dock and its trade button over it.
struct RootView: View {
    @State private var tab: AppTab = .home
    @State private var isPickingMarket = false
    @State private var trade: TradeSelection?
    @State private var path = NavigationPath()

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()
            NavigationStack(path: $path) {
                screen
                    .safeAreaPadding(.bottom, 88)
                    .containerBackground(.clear, for: .navigation)
                    .navigationDestination(for: Market.self) { MarketDetailView(market: $0) }
                    .navigationDestination(for: Position.self) { PositionDetailView(position: $0) }
                    .toolbarVisibility(.hidden, for: .navigationBar)
            }
            if path.isEmpty {
                Dock(selection: $tab) { isPickingMarket = true }
                    .padding(.horizontal, Spacing.s16)
                    .padding(.bottom, Spacing.s8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.3), value: path.isEmpty)
        .onAppear(perform: openRequestedScreen)
        .onChange(of: tab) { path = NavigationPath() }
        .sheet(isPresented: $isPickingMarket) {
            MarketPickerView { market in
                isPickingMarket = false
                trade = TradeSelection(market: market)
            }
        }
        .fullScreenCover(item: $trade) { selection in
            TicketView(market: selection.market)
        }
    }

    @ViewBuilder private var screen: some View {
        switch tab {
        case .home:
            HomeView(onTab: { tab = $0 }, onTrade: { isPickingMarket = true })
        case .markets:
            MarketsView()
        case .positions:
            PositionsView()
        case .wallet:
            PlaceholderScreen(title: "Wallet")
        }
    }

    /// Opens a screen named at launch, for screenshots and screen recordings: `-screen markets`,
    /// `positions`, `market`, `position`, `picker` or `ticket`.
    private func openRequestedScreen() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screen"), index + 1 < arguments.count else { return }
        let sol = DemoData.markets.first { $0.baseAsset == "SOL" }
        switch arguments[index + 1] {
        case "markets": tab = .markets
        case "positions": tab = .positions
        case "market": if let sol { path.append(sol) }
        case "position":
            tab = .positions
            Task { @MainActor in
                if let first = DemoData.positions.first { path.append(first) }
            }
        case "picker": isPickingMarket = true
        case "ticket": trade = sol.map { TradeSelection(market: $0) }
        default: break
        }
    }
}

/// The dock: four tabs in one glass capsule and a separate glass trade button that morph as one shape.
struct Dock: View {
    @Binding var selection: AppTab
    let onTrade: () -> Void
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: Spacing.s12) {
            HStack(spacing: Spacing.s12) {
                tabs
                Button(action: onTrade) {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Color.textPrimary)
                        .frame(width: 64, height: 64)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("trade", in: glass)
                .accessibilityLabel("New trade")
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { item in
                Button {
                    withAnimation(.smooth(duration: 0.35)) { selection = item }
                } label: {
                    VStack(spacing: Spacing.s2) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 18, weight: .regular))
                        Text(item.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(selection == item ? Color.textAccent : Color.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background {
                        if selection == item {
                            Capsule()
                                .fill(Color.surfaceGlassStrong)
                                .padding(.horizontal, Spacing.s2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }
        .padding(Spacing.s4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("tabs", in: glass)
    }
}
