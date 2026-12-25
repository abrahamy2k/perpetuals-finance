import DesignSystem
import SwiftUI
import TradingCore

/// P2 Position detail (Figma 1506:2564 Safe, 1506:2758 Caution, 1506:2955 Danger): the distance as the
/// display figure on its card, PnL before fees, the chart, the position's figures, Auto close, recent
/// activity, then Add margin and Close.
struct PositionDetailView: View {
    let model: HomeModel
    let positionID: String
    let back: () -> Void
    let answer: OrderAnswer

    @State private var sheet: Sheet?

    init(
        model: HomeModel,
        positionID: String,
        back: @escaping () -> Void,
        answer: OrderAnswer = .filled,
        addsMargin: Bool = false
    ) {
        self.model = model
        self.positionID = positionID
        self.back = back
        self.answer = answer
        _sheet = State(initialValue: addsMargin ? .addMargin : nil)
    }

    enum Sheet: String, Identifiable {
        case close
        case addMargin
        case autoClose
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let snapshot = model.snapshot(positionID),
                let market = model.market(symbol: snapshot.position.marketSymbol)
            {
                content(snapshot, market: market)
            } else if let summary = model.account.closed[positionID] {
                // An ending has its own title, and Done goes where Back would.
                EndingView(
                    words: summary.words, done: EndingAction(title: "Done", identifier: "closed.done", action: back)
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("position.closed")
                .toolbar(.hidden, for: .navigationBar)
                .transition(.opacity)
            }
        }
        // What is left of a position that ends takes its place, without a jump.
        .animation(.easeOut(duration: 0.2), value: model.snapshot(positionID) == nil)
        .environment(\.pricesStale, isStale)
    }

    /// The pinned action bar: the paused band while prices are delayed, then Add margin and Close.
    private var actionBar: some View {
        // The action bar (flows.md §5 O, v2.6): while prices are delayed, an opaque band with the paused line
        // sits above the actions, so nothing scrolls under it; disabled actions are hollow and identical.
        VStack(spacing: 0) {
            if isStale {
                Text(WritesPausedLine.screen)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.s12)
                    .padding(.bottom, Spacing.s8)
                    .padding(.horizontal, Spacing.s16)
                    .accessibilityIdentifier("position.pausedBand")
            }
            HStack(spacing: Spacing.s12) {
                Button("Add margin") { sheet = .addMargin }
                    .buttonStyle(PrimaryButtonStyle(hollowWhenDisabled: true))
                    .accessibilityIdentifier("position.addMargin")
                Button("Close") { sheet = .close }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("position.close")
            }
            .disabled(paused)
            .accessibilityHint(isStale ? WritesPausedLine.screen : "")
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s8)
        }
        .background(Color.bgCanvas)
        // 24 pt scroll edge fade above the bar.
        .background(alignment: .top) {
            LinearGradient(
                colors: [Color.bgCanvas.opacity(0), Color.bgCanvas], startPoint: .top, endPoint: .bottom
            )
            .frame(height: 24)
            .offset(y: -24)
            .allowsHitTesting(false)
        }
        // A confirmation floats 8 pt above this pinned bar; the bar itself never moves (v2.4).
        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
            model.bannerClearances["position.\(positionID)"] = $0
        }
    }

    /// Whether the price of this position's market is delayed.
    private var isStale: Bool {
        model.snapshot(positionID).map { model.isStale($0.position.marketSymbol) } ?? false
    }

    /// Writes pause while prices are delayed or a close or margin write on this position is being checked.
    private var paused: Bool {
        isStale || model.pendingWrite(onPosition: positionID) != nil
    }

    private func content(_ snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        let reading = PositionReading(snapshot: snapshot, dayMove: model.dayMove(symbol: position.marketSymbol))
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s24) {
                    header(position)
                    if isStale { StaleNote(lastUpdate: model.lastUpdate(of: position.marketSymbol)) }
                    // A pending close or margin pauses this position's writes (flows.md §6 v2.5).
                    if let pending = model.pendingWrite(onPosition: position.id),
                        let text = PendingCopy.positionBanner(pending)
                    {
                        PendingBanner(text: pending.stillChecking ? PendingCopy.stillChecking : text)
                    }
                    PositionDistanceCard(reading: reading)
                    pnl(snapshot)
                    let chart = model.chart(position.marketSymbol)
                    if let history = chart.history {
                        PriceChartSection(
                            symbol: position.marketSymbol, history: history, snapshot: snapshot,
                            stale: isStale)
                    } else {
                        ChartWait(failed: chart.status == .failed) { model.showChart(position.marketSymbol) }
                    }
                    Divider().overlay(Color.borderSubtle)
                    figures(snapshot, market: market)
                    Divider().overlay(Color.borderSubtle)
                    autoClose(snapshot)
                    recent(position)
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.bottom, Spacing.s24)
            }
            .scrollIndicators(.hidden)
            .topScrollEdge()
            .bannerScrollSpace()
            actionBar
        }
        .glowBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { sheet in sheetContent(sheet, snapshot: snapshot, market: market) }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet, snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        switch sheet {
        case .close:
            CloseSheet(
                latest: snapshot,
                confirm: { share in
                    model.close(positionID: positionID, share: share)
                    self.sheet = nil
                },
                cancel: { self.sheet = nil },
                answer: answer,
                session: model
            )
        case .addMargin:
            AddMarginSheet(
                position: position,
                markPrice: market.markPrice,
                rules: market.rules,
                available: model.account.available,
                confirm: { amount in model.addMargin(positionID: positionID, amount: amount, announce: false) },
                cancel: { self.sheet = nil },
                answer: answer,
                session: model
            )
        case .autoClose:
            AutoCloseSheet(
                basis: AutoCloseBasis(
                    direction: position.direction,
                    referencePrice: market.markPrice,
                    leverage: position.leverage,
                    liquidationPrice: snapshot.liquidationPrice,
                    size: position.size,
                    entryPrice: position.entryPrice,
                    margin: position.margin
                ),
                current: position.autoClose,
                points: model.chart(position.marketSymbol).history?.drawn(in: .oneDay, now: .now) ?? [],
                isDanger: snapshot.assessment.state == .danger
            ) { set in
                if let set { model.setAutoClose(set, positionID: positionID) }
                self.sheet = nil
            }
        }
    }

    private func header(_ position: Position) -> some View {
        ZStack {
            HStack(spacing: Spacing.s8) {
                CoinMark(ticker: base(position.marketSymbol), size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(base(position.marketSymbol)).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                    Text(
                        "\(position.direction == .long ? "Long" : "Short") "
                            + NumberFormat.effectiveLeverage(model.snapshot(positionID)?.effectiveLeverage ?? 1)
                    )
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack {
                BackButton(action: back)
                Spacer()
            }
        }
        .padding(.top, Spacing.s8)
    }

    private func pnl(_ snapshot: PositionSnapshot) -> some View {
        let pnl = snapshot.unrealisedPnL.cents
        let label = Text("Unrealised PnL").textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
            .accessibilityLabel("Unrealised PnL, before fees")
        let result = HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(NumberFormat.signedDollars(pnl)).textStyle(.wideBanner).monospacedDigit()
            Text(NumberFormat.signedPercent(snapshot.returnOnMargin)).textStyle(.wideChange)
        }
        .foregroundStyle(pnl == 0 ? Color.textSecondary : (pnl > 0 ? Color.textGain : Color.textLoss))
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                label
                Spacer(minLength: Spacing.s8)
                result
            }
            VStack(alignment: .leading, spacing: Spacing.s4) {
                label
                result
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func figures(_ snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        return VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Position").textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(
                .isHeader)
            FigureRow(label: "Size", value: NumberFormat.dollars(position.size))
            FigureRow(label: "Margin", value: NumberFormat.dollars(position.margin))
            FigureRow(label: "Entry price", value: NumberFormat.price(position.entryPrice))
            FigureRow(label: "Mark price", value: NumberFormat.price(market.markPrice))
            FigureRow(
                label: "Liquidation price",
                value: NumberFormat.liquidationRow(snapshot.liquidationPrice, direction: position.direction)
            )
            if let funding = market.fundingRatePerHour {
                FigureRow(label: "Funding", value: NumberFormat.fundingPercent(funding) + " per hour")
            }
        }
    }

    private func autoClose(_ snapshot: PositionSnapshot) -> some View {
        let position = snapshot.position
        return VStack(alignment: .leading, spacing: Spacing.s12) {
            HStack {
                Text("Auto close").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    sheet = .autoClose
                } label: {
                    Text(position.autoClose.isEmpty ? "Set" : "Edit").textStyle(.brandLink)
                        .foregroundStyle(Color.brandAccentSoft).frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .disabled(model.pendingWrite(onPosition: position.id) != nil)
                .accessibilityIdentifier("position.autoClose")
            }
            if let tp = position.autoClose.takeProfit {
                FigureRow(label: "Take profit", value: autoCloseValue(tp, snapshot))
            }
            if let sl = position.autoClose.stopLoss {
                FigureRow(label: "Stop loss", value: autoCloseValue(sl, snapshot))
            }
            if position.autoClose.isEmpty {
                Text("No take profit or stop loss.").textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
            }
        }
    }

    /// `$200.62 (+50%)`: the return on the margin of now, as the percent beside the result.
    private func autoCloseValue(_ price: Decimal, _ snapshot: PositionSnapshot) -> String {
        let position = snapshot.position
        let basis = AutoCloseBasis(
            direction: position.direction, referencePrice: snapshot.markPrice, leverage: position.leverage,
            liquidationPrice: snapshot.liquidationPrice, size: position.size, entryPrice: position.entryPrice,
            margin: position.margin)
        let ret = AutoCloseForm.returnText(AutoCloseForm.returnOnMargin(atPrice: price, basis))
        return "\(NumberFormat.price(price)) (\(ret.replacingOccurrences(of: ".00", with: "")))"
    }

    @ViewBuilder private func recent(_ position: Position) -> some View {
        // Only this position's events, by position id, newest first (flows.md §5 J v2.4).
        let activity = model.account.activity(positionID: position.id)
        if !activity.isEmpty {
            Divider().overlay(Color.borderSubtle)
            VStack(alignment: .leading, spacing: Spacing.s12) {
                Text("Recent activity").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: Spacing.s16) { ForEach(activity) { HistoryRowView(entry: $0) } }
            }
        }
    }
}
