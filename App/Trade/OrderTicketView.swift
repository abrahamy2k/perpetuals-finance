import DesignSystem
import SwiftUI
import TradingCore

/// The order ticket (Figma 1493:2246 Empty, 1492:2188 Amount entered, 1586:5583 Limit): amount,
/// the liquidation line, available, Leverage, Size with its switch, Auto close, Review, and the
/// keypad pinned at the bottom.
struct OrderTicketView: View {
    @State private var model: TicketModel
    /// The session: the ticket follows its market's latest mark and the account's available.
    let session: HomeModel
    /// While prices are Stale, Review is off with its line.
    @Environment(\.pricesStale) private var stale
    let addFunds: () -> Void
    let answer: OrderAnswer
    let back: () -> Void
    /// A position opened: its result is drawn over the whole app, so its reading can travel to where it lives.
    let opened: (OrderOutcome, String) -> Void
    /// Review has left the screen: an opening may be drawn.
    let reviewClosed: () -> Void
    /// A limit order placed, and whether to view it rather than return Home.
    let finished: (Bool) -> Void

    @State private var showsLeverage = false
    @State private var showsAutoClose = false
    @State private var reviewing: ReviewItem?
    @State private var outcome: OutcomeItem?
    @State private var outcomeAfterSheet: OutcomeItem?
    /// Its order is in the account: what is behind Review keeps its figures until it has left.
    @State private var hasSent = false

    init(
        market: LiveMarket,
        direction: Direction,
        available: Decimal,
        lastLeverage: Int?,
        answer: OrderAnswer,
        session: HomeModel,
        addFunds: @escaping () -> Void,
        back: @escaping () -> Void,
        opened: @escaping (OrderOutcome, String) -> Void,
        reviewClosed: @escaping () -> Void,
        finished: @escaping (Bool) -> Void
    ) {
        _model = State(
            initialValue: TicketModel(
                market: market.market, rules: market.rules, direction: direction, available: available,
                lastLeverage: lastLeverage
            )
        )
        self.session = session
        self.addFunds = addFunds
        self.answer = answer
        self.back = back
        self.opened = opened
        self.reviewClosed = reviewClosed
        self.finished = finished
    }

    var body: some View {
        VStack(spacing: 0) {
            TicketToolbar(model: model, back: back)
            SidePicker(direction: model.direction) { side in
                model.switchSide(side)
                model.secondPosition = session.secondPositionNotice(model.market, side)
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s8)
            ScrollView {
                // Rhythm at 390 (v2.6): side 40, 16, "Margin" 16, 4, amount 62, 8, line 20, 16, card; 16 at the end.
                VStack(spacing: 0) {
                    if model.isLimit { LimitPriceField(model: model).padding(.bottom, Spacing.s24) }
                    Text("Margin")
                        .textStyle(.wideLabel)
                        .foregroundStyle(Color.textSecondary)
                        .opacity(model.mode == .margin ? 1 : 0)
                        .overlay {
                            if model.mode == .size {
                                Text("Size").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                            }
                        }
                        .accessibilityHidden(true)
                        .padding(.bottom, Spacing.s4)
                    amountField.padding(.bottom, Spacing.s8)
                    // One line when it fits; otherwise it breaks at the dot, never inside the price.
                    ViewThatFits(in: .horizontal) {
                        Text(model.line).lineLimit(1)
                        VStack(spacing: Spacing.s2) {
                            ForEach(model.line.components(separatedBy: " \u{00B7} "), id: \.self) { part in
                                Text(part).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondaryStrong)
                    .multilineTextAlignment(.center)
                    .transaction { $0.animation = nil }
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityLabel(model.line)
                    .accessibilityIdentifier("ticket.line")
                    // Before an amount, Add funds sits under the line; above available it takes Review's place.
                    if model.state.preview == nil {
                        TextLink(title: "Add funds", identifier: "ticket.addFunds", action: addFunds)
                    }
                    if let note = model.note {
                        TicketNote(text: note.text, isDanger: note.isDanger).padding(.top, Spacing.s16)
                    }
                    TicketRows(model: model, showsLeverage: $showsLeverage, showsAutoClose: $showsAutoClose)
                        .padding(.top, Spacing.s8)
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.top, model.isLimit ? Spacing.s4 : Spacing.s8)
                // Auto close ends 16 pt above the Review bar (Figma 1770:12205).
                .padding(.bottom, Spacing.s16)
            }
            .scrollIndicators(.hidden)
            // With a notice the rows go under the Review bar: they fade into it instead of being cut (as on web).
            .bottomScrollEdge(padding: Spacing.s16)

            VStack(spacing: Spacing.s16) {
                if stale { WritesPausedLine() }
                if model.needsFunds {
                    Button("Add funds", action: addFunds)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("ticket.addFunds")
                } else {
                    Button("Review") {
                        if let preview = model.state.preview, model.canReview {
                            model.stopFollowing()
                            reviewing = ReviewItem(preview: preview)
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canReview || stale)
                    .accessibilityIdentifier("ticket.review")
                }
                Keypad(press: model.press)
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s8)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { session.bannerClearances["ticket"] = $0 }
            // While Leverage is up the Review bar and keypad step away, as in the Figma frames, so no teal
            // reaches the glass.
            .opacity(showsLeverage ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: showsLeverage)
            .background(alignment: .top) {
                LinearGradient(
                    colors: [Color.bgCanvas.opacity(0), Color.bgRaised], startPoint: .top, endPoint: .center
                )
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
        .background(Color.bgCanvas.ignoresSafeArea())
        // Behind Leverage the ticket takes the dialog scrim, 64% black, so the glass barely carries Review.
        .overlay {
            Color.black.opacity(showsLeverage ? 0.64 : 0).ignoresSafeArea().allowsHitTesting(false)
                .animation(.easeOut(duration: 0.2), value: showsLeverage)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: session.market(model.market.baseAsset)) { _, new in
            guard let new else { return }
            model.update(new.market, rules: new.rules)
        }
        .onChange(of: session.account.available) { _, new in if !hasSent { model.available = new } }
        .onAppear { model.secondPosition = session.secondPositionNotice(model.market, model.direction) }
        .onChange(of: model.state.preview, initial: true) { _, new in
            model.duplicate = new.flatMap { session.account.pendingDuplicate(of: $0) }
        }
        .onDisappear { session.bannerClearances["ticket"] = nil }
        .sheet(isPresented: $showsLeverage) {
            LeverageSheet(model: model) { showsLeverage = false }
        }
        .sheet(isPresented: $showsAutoClose) {
            AutoCloseSheet(basis: model.basis, current: model.autoClose) { set in
                if let set { model.autoClose = set }
                showsAutoClose = false
            }
        }
        .sheet(item: $reviewing, onDismiss: showOutcome) { item in
            ReviewSheet(
                market: model.market,
                rules: model.rules,
                preview: item.preview,
                current: model.state.preview,
                secondPosition: model.secondPosition,
                answer: answer,
                session: session,
                completed: { result, found in
                    // In the same turn as the answer, so the position is watched and its money spent from then on.
                    hasSent = true
                    let id = session.take(result, found: found)
                    if result.isLimit { outcomeAfterSheet = OutcomeItem(outcome: result) } else { opened(result, id) }
                    reviewing = nil
                },
                close: { reviewing = nil }
            )
        }
        .fullScreenCover(item: $outcome) { item in
            OrderResultView(
                outcome: item.outcome,
                done: {
                    outcome = nil
                    finished(false)
                },
                view: {
                    outcome = nil
                    finished(true)
                }
            )
        }
    }

    private var amountField: some View {
        Button {
            model.select(.amount)
        } label: {
            Text(model.input.display)
                .textStyle(.wideBalance)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.horizontal, Spacing.s12)
                .overlay {
                    if model.isLimit, model.target == .amount {
                        RoundedRectangle(cornerRadius: Radius.lg).stroke(Color.brandAccent, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(model.mode == .margin ? "Margin" : "Size"), \(model.input.display)")
        .accessibilityIdentifier("ticket.amount")
    }

    private func showOutcome() {
        outcome = outcomeAfterSheet
        outcomeAfterSheet = nil
        reviewClosed()
    }
}

struct ReviewItem: Identifiable {
    let preview: OrderPreview
    let id = UUID()
}

struct OutcomeItem: Identifiable {
    let outcome: OrderOutcome
    let id = UUID()
}

/// Back, and the coin with its ticker and the mark under it, "SOL / $187.01", the same two line title as P2
/// (flows.md §4 T1 layout, v2.6). Market or Limit lives in the rows card as Order type.
private struct TicketToolbar: View {
    let model: TicketModel
    let back: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s8) {
            BackButton(action: back)
            VStack(spacing: 0) {
                HStack(spacing: Spacing.s8) {
                    CoinMark(ticker: model.market.baseAsset, size: 24)
                    Text(model.market.baseAsset).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                }
                Text(NumberFormat.price(model.market.price))
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: 44, height: 44)
        }
        .frame(height: 44)
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s8)
    }
}

/// The limit price, typed with the keypad, prefilled with the mark.
private struct LimitPriceField: View {
    let model: TicketModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s4) {
            Text("Limit price").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            Button {
                model.select(.limitPrice)
            } label: {
                Text(model.limitInput.isEmpty ? "$0.00" : model.limitInput.display)
                    .textStyle(.widePrice)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, model.prefillSelected ? Spacing.s4 : 0)
                    .background {
                        // The prefill reads as selected: the first key replaces it.
                        if model.prefillSelected {
                            RoundedRectangle(cornerRadius: Radius.sm).fill(Color.brandAccent.opacity(0.35))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .padding(.horizontal, Spacing.s12)
                    .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            .stroke(model.target == .limitPrice ? Color.brandAccent : Color.borderGlass, lineWidth: 1)
                    }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Limit price, \(model.limitInput.display)")
            .accessibilityIdentifier("ticket.limitPrice")
            Text(model.limitCaption).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
        }
        .padding(.bottom, Spacing.s8)
    }
}
