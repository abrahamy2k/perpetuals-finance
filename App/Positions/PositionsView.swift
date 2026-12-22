import DesignSystem
import SwiftUI
import TradingCore

/// P1 Positions (Figma 1507:2637, 1589:7374 With orders): open positions riskiest first as calm text
/// rows, pending limit orders with Cancel, then history.
struct PositionsView: View {
    let model: HomeModel
    let openPosition: (String) -> Void
    /// Opens P2 Pending order for an order whose outcome is being checked.
    var openPending: (String) -> Void = { _ in }
    /// Opens the Markets tab, from the empty list.
    let browseMarkets: () -> Void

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

                // Pending items first while any order is checked (flows.md §6 v2.5); a header only for two or more.
                let orders = model.account.pending.filter(\.isOrder)
                if !orders.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        if orders.count >= 2 { sectionTitle("Pending") }
                        ForEach(orders) { write in
                            Button {
                                openPending(write.id)
                            } label: {
                                PendingRowView(write: write)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("positions.pending")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.s12) {
                    sectionTitle("Open positions")
                    if snapshots.isEmpty {
                        Text("No open positions. Pick a market to open one.")
                            .textStyle(.wideLabel)
                            .foregroundStyle(Color.textSecondary)
                        Button(action: browseMarkets) {
                            Text("Browse markets")
                                .textStyle(.brandLink)
                                .foregroundStyle(Color.brandAccentSoft)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("positions.browse")
                    } else {
                        Text(PositionRow.summary(snapshots))
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                        ForEach(snapshots, id: \.position.id) { snapshot in
                            let row = PositionRow(snapshot: snapshot, baseAsset: base(snapshot.position.marketSymbol))
                            Button {
                                openPosition(row.id)
                            } label: {
                                PositionRowView(
                                    row: row,
                                    // A pending close or margin takes the third line: "Checking your 50% close".
                                    entryLine: model.pendingWrite(onPosition: row.id).flatMap(PendingCopy.rowLine)
                                        ?? (model.sharesMarket(snapshot.position) ? entryLine(snapshot.position) : nil)
                                )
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
                                ClosedRowView(summary: summary)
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
                            OrderRowView(order: order, checkingCancel: model.isCancelPending(order.id)) {
                                model.cancel(orderID: order.id)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.s12) {
                    sectionTitle("History")
                    if model.history.isEmpty {
                        Text("Nothing yet.").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                            .accessibilityIdentifier("positions.historyEmpty")
                    }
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
        .topScrollEdge()
        .bannerScrollSpace()
    }

    /// Two positions in one market and side read apart: `Entry $182.40 · 2h ago`.
    private func entryLine(_ position: Position) -> String {
        let at = model.account.openedAt[position.id].map { " \u{00B7} " + RelativeTime.text($0, now: Date()) } ?? ""
        return "Entry \(NumberFormat.price(position.entryPrice))" + at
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
    @Environment(\.dangerColor) private var dangerColor
    let row: PositionRow
    /// A third line when another position shares the market and side.
    var entryLine: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            if typeSize.isAccessibilitySize {
                // Every figure on its own line, whole.
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    title
                    pnl
                    distance
                    caption
                }
                .amountLine()
            } else {
                // Row / Position default layout (Figma 1507:2637): two lines below AX1.
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    title
                    Spacer(minLength: Spacing.s4)
                    pnl
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    distance
                    caption
                    Spacer(minLength: 0)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            if let entryLine {
                Text(entryLine).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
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
            Text(row.symbol).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
            Text(row.sideText).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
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

    private var distance: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            if row.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(dangerColor)
                    .font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            Text(row.distanceText).textStyle(.widePrice).foregroundStyle(Color.textPrimary)
            Text("to liquidation").textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
        }
    }

    private var caption: some View {
        let stacks = typeSize.isAccessibilitySize
        let layout =
            stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s4))
        return layout {
            // Line two reads "4.3% to liquidation at $0.2118 · Caution · under 5%" (flows.md v2.3).
            Text(row.priceText).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
            if let word = row.rowLabel {
                Text(stacks ? word : "\u{00B7} " + word)
                    .textStyle(.wideChange)
                    .foregroundStyle(row.state == .danger ? dangerColor : Color.textSecondaryStrong)
                    // The row shows the short label; VoiceOver keeps the full one.
                    .accessibilityLabel(row.stateWord ?? word)
            }
        }
    }
}

/// A position that ended in this session: how, its market and the result.
struct ClosedRowView: View {
    @Environment(\.dangerColor) private var dangerColor
    let summary: ClosedSummary

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: base(summary.marketSymbol))
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(summary.title).textStyle(.wideCardTitle)
                    .foregroundStyle(summary.kind == .liquidated ? dangerColor : Color.textPrimary)
                Text(summary.marketSymbol).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                if typeSize.isAccessibilitySize { result }
            }
            Spacer()
            if !typeSize.isAccessibilitySize { result }
        }
        .contentShape(Rectangle())
    }

    private var result: some View {
        Text(NumberFormat.signedDollars(summary.result)).textStyle(.widePrice).foregroundStyle(Color.textPrimary)
            .amountLine()
    }
}
