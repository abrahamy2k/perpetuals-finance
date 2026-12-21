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

    @State private var isBalanceHidden = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                VStack(alignment: .leading, spacing: 0) {
                    BalanceHeader(
                        equityText: overview.equityText, availableText: overview.availableText,
                        isHidden: $isBalanceHidden
                    )
                    ActionRow(actions: overview.actions, perform: perform)
                    if let line = overview.safetyLine {
                        SafetyLineView(line: line) { openPosition(line.positionID) }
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

// MARK: - Safety line (Danger only)

private struct SafetyLineView: View {
    let line: HomeOverview.SafetyLine
    let addMargin: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s8))
            : AnyLayout(HStackLayout(spacing: Spacing.s8))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                // Danger: triangle and colour. Caution: the same line in grey, no triangle (flows.md v2.2).
                if line.state == .danger {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.riskDanger)
                        .accessibilityHidden(true)
                }
                // Danger (Figma 1473:5272): the ticker in SemiBold. Caution (1737:2541): one Wide/Label run.
                Text(line.ticker)
                    .textStyle(line.state == .danger ? .wideCardTitle : .wideLabel)
                    .foregroundStyle(line.state == .danger ? Color.textPrimary : Color.textSecondary)
                Text(line.distanceText)
                    .textStyle(.wideLabel)
                    .foregroundStyle(line.state == .danger ? Color.textPrimary : Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(line.state == .danger ? "Danger" : "Caution"). \(line.ticker) \(line.distanceText)")
            .accessibilityIdentifier("home.safetyLine.text")
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            Button(line.actionTitle, action: addMargin)
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .buttonStyle(.plain)
                .padding(.horizontal, Spacing.s12)
                .frame(minHeight: 44)
                .accessibilityHint("Opens the \(line.ticker) position")
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s4)
        .padding(.vertical, Spacing.s4)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.safetyLine")
    }
}
