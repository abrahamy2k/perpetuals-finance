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

    @State private var isBalanceHidden = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                VStack(alignment: .leading, spacing: 0) {
                    // Status banners sit in the layout, first, 8 pt above the header (design-system.md §18.6).
                    if feed == .stale {
                        HomeStatusBanner(text: HomeDelayed.staleBanner).padding(.bottom, Spacing.s8)
                    } else if feed == .error {
                        HomeStatusBanner(text: HomeDelayed.errorBanner, retry: retry).padding(.bottom, Spacing.s8)
                    }
                    BalanceHeader(
                        equityText: overview.equityText, availableText: overview.availableText,
                        lastUpdate: feed == .live ? nil : lastUpdate, isHidden: $isBalanceHidden
                    )
                    ActionRow(actions: overview.actions, perform: perform)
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
                .padding(.horizontal, Spacing.s16)

                RewardsSection(rewards: overview.rewards)
                MoversSection(title: "Top gainers", movers: overview.gainers)
                MoversSection(title: "Top losers", movers: overview.losers)
                    .padding(.top, Spacing.s16)
                TradeBanner(banner: overview.banner)
                    .padding(.horizontal, Spacing.s16)
                MarketsSection(rows: overview.markets)
            }
            .padding(.top, Spacing.s40)
            .padding(.bottom, Spacing.s32)
            .background(alignment: .top) { HomeBackground() }
        }
        .scrollIndicators(.hidden)
        .bannerScrollSpace()
    }
}

// MARK: - Header

private struct BalanceHeader: View {
    let equityText: String
    /// `$1,950.14 available`, under the equity while the balance is above zero (Abraham, 21 Dec 2026).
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
                .buttonStyle(.plain)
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.action.\(action.rawValue)")
    }
}

// MARK: - Risk slot

/// Home's risk line (design-system.md §17 and §18.2): Danger and Caution share one geometry, 44 pt, text in
/// Wide/Label; Danger adds the 16 pt triangle in risk colour and the ticker in Wide/Card Title. The label names
/// the state; the line is not a live region. While prices are delayed it says so and the whole line opens P2.
private struct SafetyLineView: View {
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
            .buttonStyle(.plain)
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
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(line.accessibilityLabel())
                .accessibilityIdentifier("home.safetyLine.text")
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            Button(line.actionTitle, action: open)
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .buttonStyle(.plain)
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 44)
                .accessibilityLabel(line.actionAccessibilityLabel)
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s4)
        .padding(.vertical, Spacing.s4)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.safetyLine")
    }

    private func text(delayed: Bool) -> some View {
        let danger = line.state == .danger
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            if danger {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.riskDanger)
                    .accessibilityHidden(true)
            }
            // Danger (Figma 1473:5272): the ticker in Wide/Card Title through the axes. Caution: one Wide/Label run.
            Text(line.ticker)
                .textStyle(danger ? .wideCardTitle : .wideLabel)
                .foregroundStyle(danger ? Color.textPrimary : Color.textSecondary)
            Text(line.distanceText + (delayed ? ", delayed" : ""))
                .textStyle(.wideLabel)
                .foregroundStyle(danger ? Color.textPrimary : Color.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
        }
    }
}

/// Home's away event line (design-system.md §18.5): liquidated keeps the Danger triangle in risk colour; take
/// profit and stop loss have no glyph and read in text/secondary. Trailing View; it stays until View or 24 h.
private struct AwayLineView: View {
    let slot: HomeSlot
    let view: () -> Void

    private var isLiquidation: Bool {
        if case .away(let event) = slot { return event.kind == .liquidated }
        return false
    }

    var body: some View {
        HStack(spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                if isLiquidation {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.riskDanger)
                        .accessibilityHidden(true)
                }
                Text(slot.text)
                    .textStyle(.wideLabel)
                    .foregroundStyle(isLiquidation ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            Spacer(minLength: Spacing.s8)
            Button("View", action: view)
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .buttonStyle(.plain)
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 44)
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s4)
        .padding(.vertical, Spacing.s4)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.awayLine")
    }

    private var accessibilityText: String {
        if case .away(let event) = slot { return event.bannerText }
        return slot.text + "."
    }
}

/// A status banner in Home's layout (design-system.md §18.6): Prices delayed, or not updating with Try again.
private struct HomeStatusBanner: View {
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.s8) {
            Label(text, systemImage: "clock")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.s8)
            if let retry {
                Button("Try again", action: retry)
                    .textStyle(.brandLink)
                    .foregroundStyle(Color.brandAccentSoft)
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("feed.retry")
            }
        }
        .padding(.horizontal, Spacing.s12)
        .padding(.vertical, Spacing.s4)
        .frame(minHeight: 44)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.status")
    }
}
