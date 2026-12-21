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
    /// The outcome, and whether to view the position or order rather than return Home.
    let finished: (OrderOutcome, Bool) -> Void

    @State private var showsLeverage = false
    @State private var showsAutoClose = false
    @State private var reviewing: ReviewItem?
    @State private var outcome: OutcomeItem?
    @State private var outcomeAfterSheet: OutcomeItem?

    init(
        market: Market,
        direction: Direction,
        available: Decimal,
        lastLeverage: Int?,
        answer: OrderAnswer,
        session: HomeModel,
        addFunds: @escaping () -> Void,
        back: @escaping () -> Void,
        finished: @escaping (OrderOutcome, Bool) -> Void
    ) {
        _model = State(
            initialValue: TicketModel(
                market: market, direction: direction, available: available, lastLeverage: lastLeverage
            )
        )
        self.session = session
        self.addFunds = addFunds
        self.answer = answer
        self.back = back
        self.finished = finished
    }

    var body: some View {
        VStack(spacing: 0) {
            TicketToolbar(model: model, back: back)
            ScrollView {
                VStack(spacing: Spacing.s8) {
                    if model.isLimit { LimitPriceField(model: model) }
                    Text("Margin")
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                        .opacity(model.mode == .margin ? 1 : 0)
                        .overlay {
                            if model.mode == .size {
                                Text("Size").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                            }
                        }
                        .accessibilityHidden(true)
                    amountField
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
                    Text("\(NumberFormat.dollars(model.available)) Available")
                        .textStyle(.wideLabel)
                        .foregroundStyle(Color.textSecondary)
                    TextLink(title: "Add funds", identifier: "ticket.addFunds", action: addFunds)
                    if let note = model.note {
                        TicketNote(text: note.text, isDanger: note.isDanger)
                    }
                    TicketRows(model: model, showsLeverage: $showsLeverage, showsAutoClose: $showsAutoClose)
                        .padding(.top, Spacing.s16)
                    if let notice = model.secondPosition {
                        Text(notice)
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondaryStrong)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("ticket.secondPosition")
                    }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.top, model.isLimit ? Spacing.s16 : Spacing.s24)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: Spacing.s16) {
                if stale { WritesPausedLine() }
                Button("Review") {
                    if let preview = model.state.preview, model.canReview { reviewing = ReviewItem(preview: preview) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canReview || stale)
                .accessibilityIdentifier("ticket.review")
                Keypad(press: model.press)
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s12)
            .padding(.bottom, Spacing.s8)
            .background(alignment: .top) {
                LinearGradient(
                    colors: [Color.bgCanvas.opacity(0), Color.bgRaised], startPoint: .top, endPoint: .center
                )
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: session.market(model.market.baseAsset)?.market) { _, new in
            if let new { model.market = new }
        }
        .onChange(of: session.account.available) { _, new in model.available = new }
        .onAppear {
            if session.hasPosition(symbol: model.market.symbol, direction: model.direction) {
                model.secondPosition = TicketCopy.secondPosition(
                    base: model.market.baseAsset, direction: model.direction)
            }
        }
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
                preview: item.preview,
                current: model.state.preview,
                secondPosition: model.secondPosition,
                answer: answer,
                completed: { result in
                    outcomeAfterSheet = OutcomeItem(outcome: result)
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
                    finished(item.outcome, false)
                },
                view: {
                    outcome = nil
                    finished(item.outcome, true)
                }
            )
        }
    }

    private var amountField: some View {
        Button {
            model.target = .amount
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
        .buttonStyle(.plain)
        .accessibilityLabel("\(model.mode == .margin ? "Margin" : "Size"), \(model.input.display)")
        .accessibilityIdentifier("ticket.amount")
    }

    private func showOutcome() {
        outcome = outcomeAfterSheet
        outcomeAfterSheet = nil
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

/// The note under the figures: an error, an Auto close problem or the Caution and Danger notice.
private struct TicketNote: View {
    let text: String
    let isDanger: Bool

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isDanger ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(isDanger ? Color.riskDanger : Color.textPrimary)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityIdentifier("ticket.note")
    }
}

/// Back, the market with its side and price, and Market or Limit.
private struct TicketToolbar: View {
    let model: TicketModel
    let back: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s8) {
            BackButton(action: back)
            VStack(spacing: 0) {
                Text(model.market.baseAsset).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                Text(TicketCopy.subtitle(direction: model.direction, price: model.market.price))
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                kindButton("Market", limit: false)
                kindButton("Limit", limit: true)
            }
            .padding(Spacing.s2)
            .background(Color.surfaceGlass, in: Capsule())
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s8)
    }

    private func kindButton(_ title: String, limit: Bool) -> some View {
        let selected = model.isLimit == limit
        return Button {
            model.choose(limit: limit)
        } label: {
            Text(title)
                .textStyle(.labelChip)
                .foregroundStyle(selected ? Color.brandAccentSoft : Color.textSecondaryStrong)
                .padding(.horizontal, Spacing.s16)
                .frame(minHeight: 44)
                .background(Capsule().fill(selected ? Color.surfaceGlassStrong : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("ticket.kind.\(title)")
    }
}

/// The limit price, typed with the keypad, prefilled with the mark.
private struct LimitPriceField: View {
    let model: TicketModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s4) {
            Text("Limit price").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            Button {
                model.target = .limitPrice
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
            .buttonStyle(.plain)
            .accessibilityLabel("Limit price, \(model.limitInput.display)")
            .accessibilityIdentifier("ticket.limitPrice")
            Text(model.limitCaption).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
        }
        .padding(.bottom, Spacing.s8)
    }
}

/// Leverage, Size (with the switch to type size) and Auto close.
private struct TicketRows: View {
    let model: TicketModel
    @Binding var showsLeverage: Bool
    @Binding var showsAutoClose: Bool

    private var autoCloseSummary: String? {
        let parts = [
            model.autoClose.takeProfit.map { "TP \(NumberFormat.price($0))" },
            model.autoClose.stopLoss.map { "SL \(NumberFormat.price($0))" },
        ]
        .compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        VStack(spacing: Spacing.s4) {
            Button {
                showsLeverage = true
            } label: {
                row("Leverage", NumberFormat.leverage(model.leverage), symbol: "chevron.down")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Leverage")
            .accessibilityValue(NumberFormat.leverage(model.leverage))
            .accessibilityIdentifier("ticket.leverage")

            let other = model.mode == .margin ? model.figures.size : model.figures.margin
            Button(action: model.switchMode) {
                row(
                    model.mode == .margin ? "Size" : "Margin", NumberFormat.dollars(other),
                    symbol: "arrow.up.arrow.down")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.mode == .margin ? "Size" : "Margin")
            .accessibilityValue(NumberFormat.dollars(other))
            .accessibilityHint("Type the \(model.mode == .margin ? "size" : "margin") instead")
            .accessibilityIdentifier("ticket.switch")

            HStack {
                Text("Auto close").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                Spacer()
                if let summary = autoCloseSummary {
                    Button(summary) { showsAutoClose = true }
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textPrimary)
                        .buttonStyle(.plain)
                        .accessibilityHint("Edit Auto close")
                }
                Toggle(
                    "Auto close",
                    isOn: Binding(
                        get: { !model.autoClose.isEmpty },
                        set: { on in
                            if on { showsAutoClose = true } else { model.autoClose = .none }
                        }
                    )
                )
                .labelsHidden()
                .tint(Color.fillPrimary)
                .accessibilityIdentifier("ticket.autoClose")
            }
            .frame(minHeight: 44)
        }
    }

    private func row(_ label: String, _ value: String, symbol: String) -> some View {
        HStack(spacing: Spacing.s8) {
            Text(label).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(value).foregroundStyle(Color.textPrimary)
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
        }
        .textStyle(.wideLabel)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
