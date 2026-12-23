import DesignSystem
import SwiftUI
import TradingCore

/// Wallet (Figma 1513:3048): available, Add funds and Send, the balance, and USDC activity.
struct WalletView: View {
    let model: HomeModel
    let addFunds: () -> Void
    let send: () -> Void

    private var isHidden: Bool { model.isBalanceHidden }

    private static let dots = "\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}"

    /// A line of the balance, hidden with it.
    private func figure(_ label: String, _ value: String) -> some View {
        FigureRow(label: label, value: isHidden ? Self.dots : value)
            .accessibilityLabel(isHidden ? "\(label), hidden" : "\(label), \(value)")
    }

    var body: some View {
        let summary = model.account.account.summary(of: model.snapshots)
        let available = model.account.available
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s24) {
                ScreenTitle("Wallet")
                VStack(alignment: .leading, spacing: Spacing.s8) {
                    Text("Available (USDC)").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                    HStack {
                        Text(
                            isHidden ? Self.dots : NumberFormat.dollars(available)
                        )
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityLabel(
                            isHidden ? "Available, hidden" : "Available, \(NumberFormat.dollars(available))"
                        )
                        .accessibilityIdentifier("wallet.available")
                        Spacer()
                        Button {
                            model.isBalanceHidden.toggle()
                        } label: {
                            Group {
                                if isHidden {
                                    Image(systemName: "eye.slash")
                                } else {
                                    Image("UI/eye").resizable().frame(width: 20, height: 20)
                                }
                            }
                            .foregroundStyle(Color.iconPrimary)
                            .frame(width: 32, height: 32)
                            .background(Color.fillSecondary, in: Circle())
                            .frame(width: 44, height: 44)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(isHidden ? "Show balance" : "Hide balance")
                    }
                }
                if model.feed != .live {
                    FeedStatus(feed: model.feed, lastUpdate: model.lastUpdate, retry: model.prices.retry)
                }
                HStack(spacing: Spacing.s32) {
                    action("Add funds", icon: "UI/plus", enabled: true, run: addFunds)
                        .accessibilityIdentifier("wallet.addFunds")
                    action("Send", icon: "UI/send", enabled: true, run: send)
                        .accessibilityIdentifier("wallet.send")
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: Spacing.s12) {
                    Text("Balance").textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(
                        .isHeader)
                    figure("Available", NumberFormat.dollars(summary.available))
                    if model.account.reserved > 0 {
                        figure("Reserved for orders", NumberFormat.dollars(model.account.reserved))
                    }
                    // Only while a pending write holds funds; equity keeps it.
                    if model.account.held > 0 {
                        figure(PendingCopy.heldRow, NumberFormat.dollars(model.account.held))
                            .accessibilityIdentifier("wallet.held")
                    }
                    figure("In positions", NumberFormat.dollars(summary.marginInPositions))
                    figure("Unrealised PnL", NumberFormat.signedDollars(summary.unrealisedPnL))
                    figure("Total equity", NumberFormat.dollars(model.account.equity(model.snapshots)))
                }
                VStack(alignment: .leading, spacing: Spacing.s12) {
                    Text("USDC activity").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    let cash = model.history.compactMap { entry in entry.cash.map { (entry, $0) } }
                    // Pending sends and add funds sit on top of the activity until they clear.
                    ForEach(model.account.pending.filter(\.isWallet)) { write in
                        if let item = PendingCopy.walletItem(write) {
                            PendingWalletRow(item: item, stillChecking: write.stillChecking)
                        }
                    }
                    if cash.isEmpty && !model.account.pending.contains(where: \.isWallet) {
                        Text("No activity yet.").textStyle(.wideLabel)
                            .foregroundStyle(Color.textSecondary)
                    }
                    // Wallet lists cash moves only: what came in to or went out of available.
                    ForEach(cash, id: \.0.id) { entry, row in
                        LedgerRowView(
                            symbol: entry.kind == .deposit ? nil : entry.marketSymbol,
                            row: row,
                            entry: entry,
                            usesRowDetail: true
                        )
                    }
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s32)
        }
        .scrollIndicators(.hidden)
        .titleScrollEdge("Wallet")
        .bannerScrollSpace()
        .screenField()
    }

    private func action(_ title: String, icon: String, enabled: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: Spacing.s8) {
                Image(icon)
                    .resizable()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 54, height: 54)
                    .background { SecondarySurface(shape: Circle()) }
                Text(title).textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
            }
            .frame(minWidth: 82)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }
}

/// Row / Activity, Pending: `Sending USDC`, `To 0x8f3C…A91e · Checking`, and the amount in
/// text/secondary over Held or Pending.
private struct PendingWalletRow: View {
    let item: PendingWalletItem
    let stillChecking: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s12) {
            CoinMark(ticker: "USDC")
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(item.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                Text(stillChecking ? PendingCopy.stillChecking : item.detail)
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                // As the history rows: the value goes under the text at accessibility sizes.
                if typeSize.isAccessibilitySize { value }
            }
            Spacer(minLength: Spacing.s8)
            if !typeSize.isAccessibilitySize {
                VStack(alignment: .trailing, spacing: Spacing.s2) { value }.fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wallet.pending")
    }

    @ViewBuilder private var value: some View {
        Text(item.value).textStyle(.widePrice).foregroundStyle(Color.textSecondary).amountLine()
        Text(item.note).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
    }
}
