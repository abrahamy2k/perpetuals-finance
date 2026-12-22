import DesignSystem
import SwiftUI
import TradingCore

/// P1 Positions (Figma 1507:2637, 1589:7374 With orders): open positions riskiest first,
/// pending limit orders with Cancel, then history.
struct PositionsView: View {
    let model: HomeModel
    let openPosition: (String) -> Void
    /// Opens P2 Pending order for an order whose outcome is being checked.
    var openPending: (String) -> Void = { _ in }
    /// Opens the Markets tab, from the empty list.
    let browseMarkets: () -> Void

    /// The opening whose row has come in.
    @State private var arrivedID: String?
    /// Forms and order as they are on screen.
    @State private var held = HeldPositions()
    @State private var isPressed = false
    @State private var release: Task<Void, Never>?
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        let snapshots = model.snapshots
        ScrollViewReader { reader in
            list(snapshots)
                .onChange(of: model.landing?.positionID, initial: true) { _, _ in arrive(reader) }
        }
    }

    private func list(_ snapshots: [PositionSnapshot]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s24) {
                titleBlock(snapshots)
                if model.isStale { StaleNote(lastUpdate: model.lastUpdate) }

                // Pending items first while any order is checked (flows.md §6 v2.5); a header only for two or more.
                let orders = model.account.pending.filter(\.isOrder)
                if !orders.isEmpty { pendingOrders(orders) }

                if !snapshots.isEmpty { openPositions(snapshots) }

                if !model.account.closed.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s12) {
                        sectionTitle("Closed this session")
                        ForEach(model.account.closed.sorted { $0.key < $1.key }, id: \.key) { id, summary in
                            Button {
                                openPosition(id)
                            } label: {
                                ClosedRowView(summary: summary)
                            }
                            .buttonStyle(PressStyle())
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
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s32)
            .animation(settle, value: shown(snapshots).map(\.form))
        }
        .onScrollPhaseChange { _, phase in touched(phase == .tracking || phase == .interacting) }
        .onChange(of: snapshots, initial: true) { _, new in
            if !isPressed { held = held.next(new) }
        }
        .scrollIndicators(.hidden)
        .titleScrollEdge("Positions")
        .bannerScrollSpace()
    }

    private func pendingOrders(_ orders: [PendingWrite]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            if orders.count >= 2 { sectionTitle("Pending") }
            ForEach(orders) { write in
                Button {
                    openPending(write.id)
                } label: {
                    PendingRowView(write: write)
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("positions.pending")
            }
        }
    }

    /// The title, then what it holds: the summary of the open positions, or the way to a first one.
    private func titleBlock(_ snapshots: [PositionSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s4) {
            ScreenTitle("Positions")
            Text(snapshots.isEmpty ? "No open positions. Pick a market to open one." : PositionRow.summary(snapshots))
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("positions.summary")
            if snapshots.isEmpty {
                TextLink(title: "Browse markets", identifier: "positions.browse", action: browseMarkets)
            }
        }
    }

    /// The state decides the form: Caution and Danger are cards with the distance at their head, Safe positions are
    /// quiet rows in one group under them. All of them are one list, riskiest first, so a position that changes form
    /// stays the same button.
    private func openPositions(_ snapshots: [PositionSnapshot]) -> some View {
        let shown = shown(snapshots)
        let cards = shown.filter(\.row.isCard).count
        return VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.row.id) { index, item in
                link(item.snapshot) { row in
                    if item.row.isCard {
                        PositionCardView(row: row, note: note(item.snapshot))
                    } else {
                        PositionQuietRow(row: row, note: note(item.snapshot))
                            .quietGroupRow(isFirst: index == cards, isLast: index == shown.count - 1)
                    }
                }
                .padding(.top, index > 0 && index <= cards ? Spacing.s12 : 0)
            }
        }
    }

    /// The rows on screen with their readings now. While a finger is down only the readings follow.
    private func shown(_ snapshots: [PositionSnapshot]) -> [ShownPosition] {
        let list = isPressed ? held : held.next(snapshots)
        return list.rows.compactMap { row in
            snapshots.first { $0.position.id == row.id }.map { ShownPosition(row: row, snapshot: $0) }
        }
    }

    /// One step for a change of form or order.
    private var settle: Animation? {
        reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24)
    }

    /// Forms and order hold still while a finger is on the list and for one step after, so a tap lands on what was
    /// under it.
    private func touched(_ isDown: Bool) {
        release?.cancel()
        if isDown {
            isPressed = true
        } else if isPressed {
            release = Task {
                try? await Task.sleep(for: .milliseconds(240))
                guard !Task.isCancelled else { return }
                isPressed = false
                held = held.next(model.snapshots)
            }
        }
    }

    /// A position that has just opened: its place is kept, the list shows it, and it comes in last.
    private func arrive(_ reader: ScrollViewProxy) {
        guard let landing = model.landing, landing.exit == .done else { return }
        let id = landing.positionID
        // Once the list is laid out, so the row has a place to scroll to.
        Task { reader.scrollTo(id) }
        let seconds = Double(LeaveMoment.row) / 1_000
        withAnimation(.easeOut(duration: seconds).delay(Double(LeaveMoment.rowDelay) / 1_000)) { arrivedID = id }
    }

    private func link(
        _ snapshot: PositionSnapshot, @ViewBuilder label: (PositionRow) -> some View
    ) -> some View {
        let row = PositionRow(snapshot: snapshot, baseAsset: base(snapshot.position.marketSymbol))
        return Button {
            openPosition(row.id)
        } label: {
            label(row)
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier("positions.row.\(row.ticker)")
        .opacity(model.landing?.isArriving(at: row.id) == true && arrivedID != row.id ? 0 : 1)
        .id(row.id)
    }

    /// The last line, when there is one: a pending close or margin, or what tells two positions of a market apart.
    private func note(_ snapshot: PositionSnapshot) -> String? {
        model.pendingWrite(onPosition: snapshot.position.id).flatMap(PendingCopy.rowLine)
            ?? (model.sharesMarket(snapshot.position) ? entryLine(snapshot.position) : nil)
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

/// A row of the list and its reading now.
private struct ShownPosition {
    let row: HeldPositions.Row
    let snapshot: PositionSnapshot

    var form: String { row.form }
}

func base(_ symbol: String) -> String {
    String(symbol.prefix { $0 != "-" })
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
