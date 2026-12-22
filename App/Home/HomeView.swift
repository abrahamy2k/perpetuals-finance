import DesignSystem
import SwiftUI
import TradingCore

/// Home v7 (Figma 1473:5024 Default, 1473:5272 Danger): the balance, three actions, a safety line
/// only in Danger, rewards, top movers, the ETH banner and the market list.
struct HomeView: View {
    let overview: HomeOverview
    let perform: (HomeOverview.ActionKind) -> Void
    /// Opens a position's detail, where Add margin lives.
    let openPosition: (String) -> Void
    /// The one risk slot: Danger, then an unseen away event, then Caution (flows.md §5 L).
    var slot: HomeSlot?
    var feed = FeedMode.live
    /// Prices are delayed for a market the account uses: the line says so and opens P2 (flows.md §5 M).
    var isDelayed = false
    var lastUpdate = Date()
    var retry: () -> Void = {}
    /// View on an away event line: one event opens its position, two or more open Positions.
    var viewAway: (HomeSlot) -> Void = { _ in }
    /// What ended while the app was closed: the While you were away card, until View is tapped.
    var whileAway: [AwayEvent] = []
    var viewWhileAway: () -> Void = {}
    /// Opens a market's detail by its ticker: reward cards, movers, the banner and the market rows.
    var openMarket: (String) -> Void = { _ in }
    /// View all: the Markets tab.
    var viewAllMarkets: () -> Void = {}

    @State private var isBalanceHidden = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                VStack(alignment: .leading, spacing: 0) {
                    BalanceHeader(
                        equityText: overview.equityText, availableText: overview.availableText,
                        lastUpdate: feed == .live ? nil : lastUpdate, isHidden: $isBalanceHidden
                    )
                    .enters(.balance)
                    // Status banners sit in the layout, under the title of the screen, which here is the balance.
                    if feed == .stale {
                        HomeStatusBanner(text: HomeDelayed.staleBanner).padding(.top, Spacing.s12)
                    } else if feed == .error {
                        HomeStatusBanner(text: HomeDelayed.errorBanner, retry: retry).padding(.top, Spacing.s12)
                    }
                    ActionRow(actions: overview.actions, perform: perform)
                        .enters(.actions)
                    if !whileAway.isEmpty {
                        WhileAwayCard(events: whileAway, view: viewWhileAway).padding(.bottom, Spacing.s8)
                            .enters(.risk)
                    }
                    riskSlot.enters(.risk)
                }
                .padding(.horizontal, Spacing.s16)

                RewardsSection(rewards: overview.rewards, open: openMarket)
                    .enters(.rewards)
                // On a day when nothing rose, or nothing fell, there is no such list.
                if !overview.gainers.isEmpty {
                    MoversSection(title: "Top gainers", movers: overview.gainers, open: openMarket)
                        .enters(.movers)
                }
                if !overview.losers.isEmpty {
                    MoversSection(title: "Top losers", movers: overview.losers, open: openMarket)
                        .padding(.top, Spacing.s16)
                        .enters(.movers)
                }
                banner(overview.banner)
                    .padding(.horizontal, Spacing.s16)
                    .enters(.banner)
                MarketsSection(rows: overview.markets, open: openMarket, viewAll: viewAllMarkets)
                    .enters(.markets)
            }
            // The first line sits as high as the titles of the other tabs, so changing tab does not jump.
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s32)
            // The content takes the scroll view's width, so the 16 pt insets land on the screen edges.
            .containerRelativeFrame(.horizontal, alignment: .leading)
            .background(alignment: .top) { HomeBackground() }
        }
        .scrollIndicators(.hidden)
        .topScrollEdge()
        .bannerScrollSpace()
    }

    @ViewBuilder private var riskSlot: some View {
        switch slot {
        case .risk(let line)?:
            SafetyLineView(line: line, delayedSince: isDelayed ? lastUpdate : nil) {
                openPosition(line.positionID)
            }
        case let slot?:
            AwayLineView(slot: slot) { viewAway(slot) }
        case nil:
            EmptyView()
        }
    }

    private func banner(_ banner: HomeOverview.Banner) -> some View {
        Button {
            openMarket(banner.ticker)
        } label: {
            TradeBanner(banner: banner)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(banner.title). \(banner.body)")
        .accessibilityHint("Opens \(banner.ticker)-USD")
        .accessibilityIdentifier("home.banner")
    }
}

// MARK: - Header

private struct BalanceHeader: View {
    let equityText: String
    /// `$1,950.14 available`, under the equity while the balance is above zero.
    let availableText: String?
    /// While prices are delayed: `Last updated 2 min ago.` under the caption (the oldest reading used).
    var lastUpdate: Date?
    @Binding var isHidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            Text("Total equity (USDC)")
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondaryStrong)
            HStack(alignment: .center, spacing: Spacing.s8) {
                Text(isHidden ? "••••••" : equityText)
                    .textStyle(.wideBalance)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .accessibilityLabel(isHidden ? "Total equity, hidden" : "Total equity, \(equityText)")
                Spacer(minLength: 0)
                Button {
                    withAnimation(.snappy) { isHidden.toggle() }
                } label: {
                    Group {
                        if isHidden {
                            Image(systemName: "eye.slash").font(.system(size: 15, weight: .medium))
                        } else {
                            Image("UI/eye").resizable().frame(width: 20, height: 20)
                        }
                    }
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 32, height: 32)
                    .background(Color.fillSecondary, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(isHidden ? "Show balance" : "Hide balance")
            }
            if let availableText, !isHidden {
                // Wide/Label in text/secondary (design-system.md §17).
                Text(availableText)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("home.available")
            }
            if let lastUpdate {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(RelativeTime.lastUpdated(lastUpdate, now: context.date))
                        .textStyle(.wideLabel)
                        .foregroundStyle(Color.textSecondary)
                }
                .padding(.top, -Spacing.s4)
                .accessibilityIdentifier("home.lastUpdated")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Actions

private struct ActionRow: View {
    let actions: [HomeOverview.ActionKind]
    let perform: (HomeOverview.ActionKind) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.s12) { buttons }
            } else {
                HStack(alignment: .top, spacing: Spacing.s32) { buttons }
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, Spacing.s20)
    }

    private var buttons: some View {
        ForEach(actions, id: \.self) { action in
            ActionButton(action: action, isStacked: typeSize.isAccessibilitySize) { perform(action) }
        }
    }
}

private struct ActionButton: View {
    let action: HomeOverview.ActionKind
    let isStacked: Bool
    let perform: () -> Void

    @Environment(\.displayPreferences) private var preferences

    private var icon: String {
        switch action {
        case .addFunds: "UI/plus"
        case .send: "UI/send"
        case .trade: "UI/trade"
        }
    }

    var body: some View {
        Button(action: perform) {
            let layout =
                isStacked
                ? AnyLayout(HStackLayout(spacing: Spacing.s12)) : AnyLayout(VStackLayout(spacing: Spacing.s8))
            layout {
                Image(icon)
                    .resizable()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 54, height: 54)
                    .background(Color.fillSecondary, in: Circle())
                    .overlay {
                        if preferences.increaseContrast {
                            Circle().stroke(Color.borderStrong, lineWidth: 1)
                        }
                    }
                Text(action.title)
                    .textStyle(.wideLabel)
                    .foregroundStyle(preferences.increaseContrast ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(minWidth: isStacked ? nil : 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier("home.action.\(action.rawValue)")
    }
}

// MARK: - Risk slot

/// Home's risk line (design-system.md §17 and §18.2): Danger and Caution share one geometry, 44 pt, text in
/// Wide/Label; Danger adds the 16 pt triangle in risk colour and the ticker in Wide/Card Title. The label names
/// the state; the line is not a live region. While prices are delayed it says so and the whole line opens P2.
private struct SafetyLineView: View {
    @Environment(\.dangerColor) private var dangerColor
    let line: HomeOverview.SafetyLine
    /// Set while prices are delayed for the account.
    let delayedSince: Date?
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let delayedSince {
            Button(action: open) {
                HStack(spacing: Spacing.s8) {
                    text(delayed: true)
                    Spacer(minLength: Spacing.s8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.s16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                line.accessibilityLabel(delayedFor: RelativeTime.lastUpdated(delayedSince, now: Date()))
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the \(line.ticker) position")
            .accessibilityIdentifier("home.safetyLine")
        } else {
            withAction
        }
    }

    private var withAction: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s8))
            : AnyLayout(HStackLayout(spacing: Spacing.s8))
        return layout {
            text(delayed: false)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(line.accessibilityLabel())
                .accessibilityIdentifier("home.safetyLine.text")
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            Button(action: open) {
                Text(line.actionTitle)
                    .textStyle(.brandLink)
                    .foregroundStyle(Color.brandAccentSoft)
                    // Under the text at accessibility sizes, it starts where the text does.
                    .padding(.leading, typeSize.isAccessibilitySize ? 0 : Spacing.s12)
                    .padding(.trailing, Spacing.s12)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(line.actionAccessibilityLabel)
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s4)
        .padding(.vertical, Spacing.s4)
        // Stacked at accessibility sizes, the card would hug its text: it fills the column, as the delayed card does.
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.safetyLine")
    }

    @ViewBuilder private func text(delayed: Bool) -> some View {
        let danger = line.state == .danger
        let distance = line.distanceText + (delayed ? ", delayed" : "")
        if typeSize.isAccessibilitySize {
            // At accessibility sizes the triangle sits above, and the ticker and distance are one text that
            // wraps only between words, across the full width.
            VStack(alignment: .leading, spacing: Spacing.s4) {
                if danger { triangle }
                Text(line.ticker + " " + distance)
                    .textStyle(.wideLabel)
                    .foregroundStyle(danger ? Color.textPrimary : Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                if danger { triangle }
                // Danger (Figma 1473:5272): the ticker in Wide/Card Title through the axes. Caution: Wide/Label.
                Text(line.ticker)
                    .textStyle(danger ? .wideCardTitle : .wideLabel)
                    .foregroundStyle(danger ? Color.textPrimary : Color.textSecondary)
                Text(distance)
                    .textStyle(.wideLabel)
                    .foregroundStyle(danger ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
        }
    }

    private var triangle: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(dangerColor)
            .accessibilityHidden(true)
    }
}
