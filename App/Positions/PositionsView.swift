import DesignSystem
import SwiftUI
import TradingCore

/// P1 Positions (Figma 1507:2637, 1589:7374 With orders): open positions riskiest first as calm text
/// rows, pending limit orders with Cancel, then history.
struct PositionsView: View {
    @Environment(\.dangerColor) private var dangerColor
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
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    Text("Positions")
                        .textStyle(.wideTitle)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if !snapshots.isEmpty {
                        Text(PositionRow.summary(snapshots))
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondaryStrong)
                    }
                }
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
                        // The state decides the form: a glass card for Caution and Danger, one quiet group for Safe.
                        ForEach(snapshots.filter { $0.assessment.state != .safe }, id: \.position.id) { snapshot in
                            openRow(snapshot).glassCard()
                        }
                        let safe = snapshots.filter { $0.assessment.state == .safe }
                        if !safe.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(safe, id: \.position.id) { snapshot in
                                    if snapshot.position.id != safe.first?.position.id {
                                        Rectangle().fill(Color.borderSubtle).frame(height: 0.5)
                                    }
                                    openRow(snapshot)
                                }
                            }
                            .quietCard()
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
                                                summary.kind == .liquidated ? dangerColor : Color.textPrimary)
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
        .glowBackground()
    }

    private func openRow(_ snapshot: PositionSnapshot) -> some View {
        let row = PositionRow(snapshot: snapshot, baseAsset: base(snapshot.position.marketSymbol))
        return Button {
            openPosition(row.id)
        } label: {
            PositionRowView(
                row: row,
                // A pending close or margin takes the last line: "Checking your 50% close".
                entryLine: model.pendingWrite(onPosition: row.id).flatMap(PendingCopy.rowLine)
                    ?? (model.sharesMarket(snapshot.position) ? entryLine(snapshot.position) : nil)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("positions.row.\(row.ticker)")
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

/// Row / Position (Figma 1394:2143). Caution and Danger lead with the distance as a figure; Safe is one quiet line.
/// Caution is a grey word; only Danger takes colour and the triangle.
struct PositionRowView: View {
    @Environment(\.dangerColor) private var dangerColor
    let row: PositionRow
    /// A last line when another position shares the market and side, or while a write is checked.
    var entryLine: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if row.state == .safe { quiet } else { card }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var stacked: Bool { typeSize.isAccessibilitySize }

    private var card: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            split(alignment: .top) {
                HStack(spacing: Spacing.s8) {
                    CoinMark(ticker: row.ticker, size: 24)
                    title(.wideTicker)
                }
            }
            HStack(spacing: Spacing.s12) {
                Text(row.distanceText).textStyle(.wideFigure).foregroundStyle(Color.textPrimary)
                VStack(alignment: .leading, spacing: 0) {
                    Text("to liquidation")
                    Text(row.priceText)
                }
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
            }
            if let word = row.rowLabel {
                HStack(spacing: Spacing.s4) {
                    if row.state == .danger {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    // The row shows the short label; VoiceOver keeps the full one.
                    Text(word).textStyle(.wideCaption).accessibilityLabel(row.stateWord ?? word)
                }
                .foregroundStyle(row.state == .danger ? dangerColor : Color.textSecondaryStrong)
            }
            note
        }
        .padding(Spacing.s16)
    }

    private var quiet: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: row.ticker, size: 36)
            split(alignment: .center) {
                VStack(alignment: .leading, spacing: Spacing.s2) {
                    title(.wideCardTitle)
                    Text("\(Text(row.distanceText).foregroundStyle(Color.textPrimary)) to liquidation")
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                    note
                }
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.vertical, 14)
    }

    /// The result to the right, or under the rest at accessibility sizes.
    @ViewBuilder
    private func split(alignment: VerticalAlignment, @ViewBuilder _ leading: () -> some View) -> some View {
        if stacked {
            VStack(alignment: .leading, spacing: Spacing.s4) {
                leading()
                result(.leading)
            }
        } else {
            HStack(alignment: alignment, spacing: Spacing.s8) {
                leading()
                Spacer(minLength: Spacing.s4)
                result(.trailing)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
    }

    @ViewBuilder
    private func title(_ style: TextStyleToken) -> some View {
        let words = Group {
            Text(row.symbol).textStyle(style).foregroundStyle(Color.textPrimary)
            Text(row.sideText).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
        }
        if stacked {
            VStack(alignment: .leading, spacing: 0) { words }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) { words }
        }
    }

    private func result(_ alignment: HorizontalAlignment) -> some View {
        let color: Color = row.isGain == true ? .textGain : (row.isGain == false ? .textLoss : .textSecondary)
        return VStack(alignment: alignment, spacing: 0) {
            Text(row.pnlText).textStyle(.widePrice)
            Text(row.returnText).textStyle(.wideChange)
        }
        .foregroundStyle(color)
    }

    @ViewBuilder private var note: some View {
        if let entryLine {
            Text(entryLine).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
        }
    }
}

/// Row / Pending (design-system.md §18.4): two text lines, no glyph, no meter, no colour.
struct PendingRowView: View {
    let write: PendingWrite

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                if case .open(let preview) = write.kind {
                    Text(PendingCopy.itemTitle(preview)).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                }
                Spacer(minLength: Spacing.s4)
                Text("Pending").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
            }
            Text(PendingCopy.itemDetail(write))
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised.opacity(0.8), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// `SOL long 5X, pending. Checking this order, $70.18 held.`
    private var accessibilityText: String {
        guard case .open(let preview) = write.kind else { return "Pending." }
        let base = preview.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        return "\(base) \(preview.direction.rawValue) \(preview.leverage)X, pending. "
            + PendingCopy.itemDetail(write).replacingOccurrences(of: " \u{00B7}", with: ",") + "."
    }
}

/// A pending limit order with Cancel. Its margin is reserved from available until it fills or is cancelled.
struct OrderRowView: View {
    let order: LimitOrder
    /// Set while a cancel of this order is being checked: the order stays until it is confirmed.
    var checkingCancel = false
    let cancel: () -> Void

    @State private var confirming = false

    var body: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: base(order.marketSymbol))
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(order.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                Text(checkingCancel ? PendingCopy.cancelLine : order.detail)
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Spacing.s8)
            TextLink(title: "Cancel", identifier: "positions.order.cancel") { confirming = true }
                .disabled(checkingCancel)
                .accessibilityLabel("Cancel \(order.title)")
        }
        .alert("Cancel this order?", isPresented: $confirming) {
            Button("Cancel order", role: .destructive, action: cancel)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(NumberFormat.dollars(order.margin)) margin returns to available.")
        }
    }
}
