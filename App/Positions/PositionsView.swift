import DesignSystem
import SwiftUI
import TradingCore

/// P1 Positions (Figma 1507:2637, 1589:7374 With orders): open positions riskiest first as calm text
/// rows, pending limit orders with Cancel, then history.
struct PositionsView: View {
    let model: HomeModel
    let openPosition: (String) -> Void

    var body: some View {
        let snapshots = model.snapshots
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s24) {
                Text("Positions")
                    .textStyle(.brandSheetTitle)
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                if model.isStale { StaleNote(lastUpdate: model.lastUpdate) }

                VStack(alignment: .leading, spacing: Spacing.s12) {
                    sectionTitle("Open positions")
                    if snapshots.isEmpty {
                        Text("No open positions. Your history is below.")
                            .textStyle(.wideLabel)
                            .foregroundStyle(Color.textSecondary)
                    } else {
                        Text(PositionRow.summary(snapshots))
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                        ForEach(snapshots, id: \.position.id) { snapshot in
                            let row = PositionRow(snapshot: snapshot, baseAsset: base(snapshot.position.marketSymbol))
                            Button {
                                openPosition(row.id)
                            } label: {
                                PositionRowView(row: row)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("positions.row.\(row.ticker)")
                        }
                    }
                }

                if !model.account.closed.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        sectionTitle("Closed this session")
                        ForEach(model.account.closed.sorted { $0.key < $1.key }, id: \.key) { id, summary in
                            Button {
                                openPosition(id)
                            } label: {
                                HStack(spacing: Spacing.s12) {
                                    CoinMark(ticker: base(summary.marketSymbol))
                                    VStack(alignment: .leading, spacing: Spacing.s2) {
                                        Text(summary.title).textStyle(.wideCardTitle)
                                            .foregroundStyle(
                                                summary.kind == .liquidated ? Color.riskDanger : Color.textPrimary)
                                        Text(summary.marketSymbol).textStyle(.wideCaption).foregroundStyle(
                                            Color.textSecondary)
                                    }
                                    Spacer()
                                    Text(NumberFormat.signedDollars(summary.result))
                                        .textStyle(.widePrice)
                                        .foregroundStyle(Color.textPrimary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("positions.closed.\(base(summary.marketSymbol))")
                        }
                    }
                }

                if !model.account.orders.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        sectionTitle("Orders")
                        ForEach(model.account.orders) { order in
                            OrderRowView(order: order) { model.cancel(orderID: order.id) }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.s12) {
                    sectionTitle("History")
                    ForEach(model.history) { entry in
                        HistoryRowView(entry: entry)
                    }
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s16)
            .padding(.bottom, Spacing.s32)
        }
        .scrollIndicators(.hidden)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
    }
}

func base(_ symbol: String) -> String {
    String(symbol.prefix { $0 != "-" })
}

/// A calm text row: market, side and leverage, PnL and return, then the distance and liquidation price.
/// Caution is a grey word; only Danger takes colour and the triangle.
struct PositionRowView: View {
    let row: PositionRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    title
                    Spacer(minLength: Spacing.s8)
                    pnl
                }
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    title
                    pnl
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) { reading }
                VStack(alignment: .leading, spacing: Spacing.s4) { reading }
            }
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised.opacity(0.8), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(row.symbol).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
            Text(row.sideText).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
        }
    }

    private var pnl: some View {
        let color: Color = row.isGain == true ? .textGain : (row.isGain == false ? .textLoss : .textSecondary)
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(row.pnlText).textStyle(.widePrice)
            Text(row.returnText).textStyle(.wideChange)
        }
        .foregroundStyle(color)
    }

    @ViewBuilder private var reading: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            if row.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.riskDanger)
                    .font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            Text(row.distanceText).textStyle(.widePrice).foregroundStyle(Color.textPrimary)
            Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
        }
        Text(row.liquidationText).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
        if let word = row.stateWord {
            Text(word)
                .textStyle(.wideCaption)
                .foregroundStyle(row.state == .danger ? Color.riskDanger : Color.textSecondaryStrong)
        }
    }
}

/// A pending limit order with Cancel. Its margin is reserved from available until it fills or is cancelled.
struct OrderRowView: View {
    let order: LimitOrder
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: base(order.marketSymbol))
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(order.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                Text(order.detail).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Spacing.s8)
            Button("Cancel", action: cancel)
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .buttonStyle(.plain)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Cancel \(order.title)")
                .accessibilityIdentifier("positions.order.cancel")
        }
    }
}

/// A history row: what happened, the market, and the dollar effect in neutral text.
struct HistoryRowView: View {
    let entry: ActivityEntry

    var body: some View {
        HStack(spacing: Spacing.s12) {
            if let symbol = entry.marketSymbol {
                CoinMark(ticker: base(symbol))
            } else {
                Image(systemName: "dollarsign")
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 36, height: 36)
                    .background(Color.surfaceTintStrongOpaque, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(ActivityText.title(entry)).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(ActivityText.detail(entry, now: context.date))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                }
            }
            Spacer(minLength: Spacing.s8)
            Text(ActivityText.amount(entry))
                .textStyle(.widePrice)
                .foregroundStyle(Color.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}
