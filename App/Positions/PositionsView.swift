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
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    title
                    pnl
                    distance
                    caption
                }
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
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            // Line two reads "4.3% to liquidation at $0.2118 · Caution · under 5%" (flows.md v2.3).
            Text(row.priceText).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
            if let word = row.rowLabel {
                Text("\u{00B7} " + word)
                    .textStyle(.wideChange)
                    .foregroundStyle(row.state == .danger ? dangerColor : Color.textSecondaryStrong)
                    // The row shows the short label; VoiceOver keeps the full one.
                    .accessibilityLabel(row.stateWord ?? word)
            }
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
            Button("Cancel") { confirming = true }
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .buttonStyle(.plain)
                .frame(minWidth: 44, minHeight: 44)
                .disabled(checkingCancel)
                .accessibilityLabel("Cancel \(order.title)")
                .accessibilityIdentifier("positions.order.cancel")
        }
        .alert("Cancel this order?", isPresented: $confirming) {
            Button("Cancel order", role: .destructive, action: cancel)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(NumberFormat.dollars(order.margin)) margin returns to available.")
        }
    }
}

/// A history row: what happened, the market, and the dollar effect in neutral text.
struct HistoryRowView: View {
    let entry: ActivityEntry

    var body: some View {
        LedgerRowView(
            symbol: entry.marketSymbol,
            row: LedgerRow(
                title: ActivityText.title(entry), detail: "", value: ActivityText.amount(entry), note: entry.note
            ),
            entry: entry
        )
    }
}

/// A history or cash row: mark, title and detail with its time, then the value and its note.
struct LedgerRowView: View {
    let symbol: String?
    let row: LedgerRow
    let entry: ActivityEntry
    /// Wallet rows use the row's own detail; history rows build theirs with market, leverage and time.
    var usesRowDetail = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s8) {
            if let symbol {
                CoinMark(ticker: base(symbol))
            } else {
                // Cash rows lead with the USDC mark, the only collateral.
                CoinMark(ticker: "USDC")
            }
            VStack(alignment: .leading, spacing: Spacing.s2) {
                // The event word comes first and is never truncated; it wraps if needed (flows.md §7).
                Text(row.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                // "{market} {leverage} · {time}": the market part truncates first, the time is never cut (v2.3).
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    HStack(spacing: 0) {
                        // The market name truncates first; the leverage and the time always stay whole.
                        Text(placeParts.name).lineLimit(1).truncationMode(.tail)
                        if let leverage = placeParts.leverage {
                            Text(" " + leverage).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                        if let time = time(now: context.date) {
                            Text(" \u{00B7} " + time).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                    }
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                }
            }
            // The text takes all the room up to 8 pt from the value, so "ETH-USD 10X · 1d ago" stays whole at 402 pt.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Spacing.s4)
            .layoutPriority(1)
            VStack(alignment: .trailing, spacing: Spacing.s2) {
                Text(row.value).textStyle(.widePrice).foregroundStyle(Color.textPrimary)
                if let note = row.note {
                    Text(note).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                }
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var place: String {
        usesRowDetail ? row.detail : ActivityText.place(entry)
    }

    /// `ETH-USD 10X` split into `ETH-USD` and `10X`.
    private var placeParts: (name: String, leverage: String?) {
        let text = place
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        let last = text[text.index(after: space)...]
        guard last.hasSuffix("X"), last.dropLast().allSatisfy(\.isNumber), last.count > 1 else { return (text, nil) }
        return (String(text[..<space]), String(last))
    }

    private func time(now: Date) -> String? {
        entry.at.map { RelativeTime.text($0, now: now) }
    }
}
