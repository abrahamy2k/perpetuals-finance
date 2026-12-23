import DesignSystem
import SwiftUI
import TradingCore

/// Position detail (Figma 1506:2564 Safe, 1506:2758 Caution, 1506:2955 Danger): the distance as the
/// display figure on its card, the unrealised PnL, the chart, the position's figures, Auto close, recent
/// activity, then Add margin and Close.
struct PositionDetailView: View {
    let model: HomeModel
    let positionID: String
    let back: () -> Void
    var answer = OrderAnswer.filled
    /// The Wallet, for funds added from here whose answer did not come.
    var showWallet: () -> Void = {}

    @State private var sheet: Sheet?
    /// How far the end of a position closed on this screen has gone.
    @State private var end = End.none
    @Environment(\.reducesMotion) private var reduceMotion

    private enum End {
        case none
        case line
        case rest
        case over
    }

    /// The last reading of the position, while its end is drawn here.
    private var ending: PositionSnapshot? {
        guard let ending = model.ending, ending.position.id == positionID, end != .over else { return nil }
        return ending
    }

    enum Sheet: String, Identifiable {
        case close
        case addMargin
        case autoClose
        var id: String { rawValue }
    }

    var body: some View {
        if let snapshot = model.snapshot(positionID) ?? ending,
            let market = model.market(symbol: snapshot.position.marketSymbol)
        {
            content(snapshot, market: market)
                .task(id: ending != nil) { if ending != nil { await playEnd() } }
        } else {
            ended.toolbar(.hidden, for: .navigationBar).transition(.opacity)
        }
    }

    @ViewBuilder private var ended: some View {
        if let summary = model.account.closed[positionID] {
            // Done alone, however it ended: nobody is sent to the next trade.
            EndingScreen(
                ending: Ending(summary), done: EndingButton(title: "Done", identifier: "closed.done", action: back),
                reportFoot: { model.bannerClearances["position.\(positionID)"] = $0 }
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("position.closed")
            // Read here, however the person came: nothing tells it again.
            .onAppear { model.markSeen(positionID) }
        } else {
            VStack(spacing: Spacing.s16) {
                HStack {
                    BackButton(action: back)
                    Spacer()
                }
                Spacer()
                Text("This position is closed.").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                Spacer()
            }
            .padding(.horizontal, Spacing.s16)
            .background(Color.bgCanvas.ignoresSafeArea())
        }
    }

    /// The pinned action bar: the paused band while prices are delayed, then Add margin and Close.
    private var actionBar: some View {
        // The action bar: while prices are delayed, an opaque band with the paused line
        // sits above the actions, so nothing scrolls under it; disabled actions are hollow and identical.
        VStack(spacing: 0) {
            if isDelayed {
                Text(WritesPausedLine.underBanner)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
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
            .accessibilityHint(isDelayed ? WritesPausedLine.underBanner : "")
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
        // A confirmation floats 8 pt above this pinned bar; the bar itself never moves.
        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
            model.bannerClearances["position.\(positionID)"] = $0
        }
    }

    private var symbol: String? { model.account.positions.first { $0.id == positionID }?.marketSymbol }
    private var isDelayed: Bool { symbol.map { model.prices.isDelayed($0) } ?? false }
    private var lastUpdate: Date { symbol.map { model.prices.lastUpdate(of: $0) } ?? Date() }

    /// Writes pause while prices are delayed or a close or margin write on this position is being checked.
    private var paused: Bool {
        isDelayed || ending != nil || model.pendingWrite(onPosition: positionID) != nil
    }

    private func content(_ snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        let reading = PositionReading(snapshot: snapshot)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s24) {
                    header(snapshot)
                    if isDelayed {
                        FeedStatus(
                            feed: model.prices.feed(of: position.marketSymbol), lastUpdate: lastUpdate,
                            retry: model.prices.retry)
                    }
                    // A pending close or margin pauses this position's writes.
                    if let pending = model.pendingWrite(onPosition: position.id),
                        let text = PendingCopy.positionBanner(pending)
                    {
                        PendingBanner(text: text)
                    }
                    PositionDistanceCard(
                        reading: reading, isHidden: model.landing?.isTravelling(to: positionID) == true,
                        hasEnded: end != .none
                    ) { frame in
                        if model.landing?.isTravelling(to: positionID) == true { model.landing?.target = frame }
                    }
                    UnrealisedPnLRow(snapshot: snapshot).showsOnce(position.size)
                    MarketChartView(
                        symbol: position.marketSymbol, chart: model.prices.chart(position.marketSymbol),
                        snapshot: snapshot, height: 160, stale: isDelayed,
                        retry: { model.prices.openChart(position.marketSymbol) })
                    figures(snapshot, market: market)
                    autoClose(position)
                    if !model.account.activity(positionID: position.id).isEmpty { recent(position) }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.bottom, Spacing.s24)
            }
            .scrollIndicators(.hidden)
            .topScrollEdge()
            .bannerScrollSpace()
            actionBar
        }
        .opacity(end == .rest || end == .over ? 0 : 1)
        .allowsHitTesting(ending == nil)
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { sheet in sheetContent(sheet, snapshot: snapshot, market: market) }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet, snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        switch sheet {
        case .close:
            CloseSheet(
                current: snapshot,
                rules: market.rules,
                confirm: { share in
                    Haptics.firm()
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
                session: model,
                showWallet: showWallet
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
                chart: AutoCloseChartSource(
                    points: model.prices.chart(position.marketSymbol).history?.points(in: .oneDay, now: Date()) ?? [],
                    isDanger: snapshot.assessment.state == .danger)
            ) { set in
                if let set { model.setAutoClose(set, positionID: positionID) }
                self.sheet = nil
            }
        }
    }

    private func header(_ snapshot: PositionSnapshot) -> some View {
        let position = snapshot.position
        return ZStack {
            HStack(spacing: Spacing.s8) {
                VStack(spacing: 0) {
                    Text(base(position.marketSymbol)).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                    Text(
                        "\(position.direction == .long ? "Long" : "Short") "
                            + NumberFormat.effectiveLeverage(snapshot.effectiveLeverage)
                    )
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                }
                CoinMark(ticker: base(position.marketSymbol), size: 32)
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

    private func figures(_ snapshot: PositionSnapshot, market: LiveMarket) -> some View {
        let position = snapshot.position
        return VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Position").textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(
                .isHeader)
            FigureRow(label: "Size", value: NumberFormat.dollars(position.size)).showsOnce(position.size)
            FigureRow(label: "Margin", value: NumberFormat.dollars(position.margin)).showsOnce(position.size)
            FigureRow(label: "Entry price", value: NumberFormat.price(position.entryPrice))
            FigureRow(label: "Mark price", value: NumberFormat.price(market.markPrice))
            FigureRow(
                label: "Liquidation price",
                value: NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction)
            )
            if let funding = market.fundingRatePerHour {
                FigureRow(label: "Funding", value: NumberFormat.fundingPercent(funding) + " per hour")
            }
        }
    }

    private func autoClose(_ position: Position) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            HStack {
                Text("Auto close").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    sheet = .autoClose
                } label: {
                    Text(position.autoClose.isEmpty ? "Set" : "Edit").textStyle(.brandLink)
                        .foregroundStyle(Color.brandAccentSoft).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .disabled(model.pendingWrite(onPosition: position.id) != nil)
                .accessibilityIdentifier("position.autoClose")
            }
            if let tp = position.autoClose.takeProfit {
                FigureRow(label: "Take profit", value: NumberFormat.price(tp))
            }
            if let sl = position.autoClose.stopLoss {
                FigureRow(label: "Stop loss", value: NumberFormat.price(sl))
            }
            if position.autoClose.isEmpty {
                Text("No take profit or stop loss.").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
            }
        }
    }

    private func recent(_ position: Position) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Recent activity").textStyle(.wideSection).foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            // Only this position's events, by position id, newest first.
            ForEach(model.account.activity(positionID: position.id)) { HistoryRowView(entry: $0) }
        }
    }
}

/// How a position that was closed on this screen ends.
extension PositionDetailView {
    /// The line of the distance fades as the sheet leaves, then the rest, and the summary takes its place.
    private func playEnd() async {
        guard !reduceMotion else {
            end = .over
            return
        }
        func wait(_ from: Int, _ to: Int) async {
            try? await Task.sleep(for: .milliseconds(to - from))
        }
        await wait(0, ClosedMoment.lineDelay)
        withAnimation(.easeOut(duration: Double(ClosedMoment.line) / 1_000)) { end = .line }
        await wait(ClosedMoment.lineDelay, ClosedMoment.restDelay)
        withAnimation(.easeOut(duration: Double(ClosedMoment.rest) / 1_000)) { end = .rest }
        await wait(ClosedMoment.restDelay, ClosedMoment.summaryDelay)
        withAnimation(.easeOut(duration: Double(ClosedMoment.summary) / 1_000)) { end = .over }
    }
}

/// The result of the position now, on one row.
private struct UnrealisedPnLRow: View {
    let snapshot: PositionSnapshot

    var body: some View {
        let pnl = snapshot.unrealisedPnL.cents
        let amount = NumberFormat.signedDollars(pnl)
        let share = NumberFormat.signedPercent(snapshot.returnOnMargin)
        let title = Text("Unrealised PnL").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
        let figures = HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(amount).textStyle(.wideBanner).amountLine()
            Text(share).textStyle(.wideCaption).amountLine()
        }
        .foregroundStyle(pnl == 0 ? Color.textSecondary : pnl > 0 ? Color.textGain : Color.textLoss)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s16) {
                title.fixedSize()
                Spacer(minLength: 0)
                figures.fixedSize()
            }
            // At large text, one over the other.
            VStack(alignment: .leading, spacing: Spacing.s4) {
                title
                figures
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Seen where Positions says it, and heard here.
        .accessibilityElement(children: .ignore)
        // A text and not a control: with no trait the system takes it for something to touch, and too small.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Unrealised PnL, before fees, \(amount), \(share)")
        .accessibilityIdentifier("position.pnl")
    }
}
