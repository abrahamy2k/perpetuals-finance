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
    /// Opens a resting order: what it would open, and where that would be liquidated.
    var openOrder: (String) -> Void = { _ in }
    /// Opens the Markets tab, from the empty list.
    let browseMarkets: () -> Void

    /// The list on screen, whose forms hold while a price wobbles on a threshold.
    @State private var rows: [HeldRow] = []

    var body: some View {
        let snapshots = model.snapshots
        let held = HeldRow.rows(after: rows, snapshots)
        let byID = Dictionary(snapshots.map { ($0.position.id, $0) }, uniquingKeysWith: { first, _ in first })
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    Text("Positions")
                        .textStyle(.wideTitle)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if !snapshots.isEmpty {
                        // The sign never ends a line without its figure.
                        Text(PositionRow.summary(snapshots).replacingOccurrences(of: "$", with: "\u{2060}$"))
                            .accessibilityLabel(PositionRow.summary(snapshots))
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondaryStrong)
                    }
                }
                if model.accountFeed != .live { StaleNote(lastUpdate: model.oldestUpdate) }

                // Pending items first while any order is checked (flows.md §6 v2.5); a header only for two or more.
                let orders = model.account.pending.filter(\.isOrder)
                if !orders.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        if orders.count >= 2 { sectionTitle("Pending") }
                        VStack(spacing: 0) {
                            ForEach(orders) { write in
                                Button {
                                    openPending(write.id)
                                } label: {
                                    PendingRowView(write: write)
                                }
                                .buttonStyle(.press)
                                .overlay(alignment: .top) {
                                    if write.id != orders.first?.id {
                                        Rectangle().fill(Color.borderSubtle).frame(height: 0.5)
                                    }
                                }
                                .accessibilityIdentifier("positions.pending")
                            }
                        }
                        .quietCard()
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
                        .buttonStyle(.press)
                        .accessibilityIdentifier("positions.browse")
                    } else {
                        // The state decides the form: a glass card for Caution and Danger, one quiet group for Safe.
                        ForEach(held.filter { $0.state != .safe }) { row in
                            if let snapshot = byID[row.id] { openRow(snapshot, held: row.state).glassCard() }
                        }
                        let safe = held.filter { $0.state == .safe }
                        if !safe.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(safe) { row in
                                    if row.id != safe.first?.id {
                                        Rectangle().fill(Color.borderSubtle).frame(height: 0.5)
                                    }
                                    if let snapshot = byID[row.id] { openRow(snapshot, held: row.state) }
                                }
                            }
                            .quietCard()
                        }
                    }
                }

                if !model.account.orders.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        sectionTitle("Orders")
                        ForEach(model.account.orders) { order in
                            OrderRowView(
                                order: order, checkingCancel: model.isCancelPending(order.id),
                                open: { openOrder(order.id) }, cancel: { model.cancel(orderID: order.id) })
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.s12) {
                    sectionTitle("History")
                    if model.history.isEmpty {
                        Text("No activity yet.").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                            .accessibilityIdentifier("positions.historyEmpty")
                    }
                    VStack(spacing: Spacing.s16) { ForEach(model.history) { HistoryRowView(entry: $0) } }
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s16)
            .padding(.bottom, Spacing.s32)
        }
        .scrollIndicators(.hidden)
        .topScrollEdge(title: "Positions")
        .bannerScrollSpace()
        .glowBackground()
        .onChange(of: held, initial: true) { rows = held }
    }

    private func openRow(_ snapshot: PositionSnapshot, held: RiskState) -> some View {
        let row = PositionRow(snapshot: snapshot, baseAsset: base(snapshot.position.marketSymbol), held: held)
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
        .buttonStyle(.press)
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
            if row.isCard { card } else { quiet }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var stacked: Bool { typeSize.isAccessibilitySize }

    /// The price under the distance would break inside its digits beside it at accessibility sizes: it goes below.
    private var distanceLayout: AnyLayout {
        stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.s12))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            split(alignment: .top) {
                HStack(spacing: Spacing.s8) {
                    CoinMark(ticker: row.ticker, size: 24)
                    title(.wideTicker)
                }
            }
            distanceLayout {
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
                        TablerIcon(name: "alert-triangle", size: 12)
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
            // The side goes under the market before either is cut.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) { words }
                VStack(alignment: .leading, spacing: 0) { words }
            }
        }
    }

    private func result(_ alignment: HorizontalAlignment) -> some View {
        let color: Color = row.isGain == true ? .textGain : (row.isGain == false ? .textLoss : .textSecondary)
        return VStack(alignment: alignment, spacing: 0) {
            Text(row.pnlText).textStyle(.widePrice)
            Text(row.returnText).textStyle(.wideChange)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Unrealised PnL \(row.pnlText), \(row.returnText)")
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
                    Text(PendingCopy.itemTitle(preview)).textStyle(.wideLabel).foregroundStyle(Color.textPrimary)
                }
                Spacer(minLength: Spacing.s4)
                Text("Pending").textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
            }
            Text(PendingCopy.itemDetail(write))
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondaryStrong)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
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
    let open: () -> Void
    let cancel: () -> Void

    @State private var confirming = false

    var body: some View {
        HStack(spacing: Spacing.s8) {
            Button(action: open) {
                HStack(spacing: Spacing.s12) {
                    CoinMark(ticker: base(order.marketSymbol))
                    VStack(alignment: .leading, spacing: Spacing.s2) {
                        Text(order.title).textStyle(.wideLabel).foregroundStyle(Color.textPrimary)
                        Text(checkingCancel ? PendingCopy.cancelLine : order.detail)
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondaryStrong)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("positions.order")
            TextLink(title: "Cancel", identifier: "positions.order.cancel") { confirming = true }
                .disabled(checkingCancel)
                .accessibilityLabel("Cancel \(order.title)")
        }
        .cancelOrderQuestion(order, isPresented: $confirming, cancel: cancel)
    }
}

extension View {
    /// The question before a resting order is cancelled, from its row or from its own screen.
    func cancelOrderQuestion(
        _ order: LimitOrder, isPresented: Binding<Bool>, cancel: @escaping () -> Void
    ) -> some View {
        alert("Cancel this order?", isPresented: isPresented) {
            Button("Cancel order", role: .destructive, action: cancel)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(NumberFormat.dollars(order.margin)) margin returns to available.")
        }
    }
}
