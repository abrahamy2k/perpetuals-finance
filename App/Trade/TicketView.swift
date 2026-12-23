import DesignSystem
import SwiftUI
import TradingCore

/// The order ticket: amount on the keypad, then order type, leverage, size and auto close, then Review.
struct TicketView: View {
    @State private var ticket: OrderTicket
    @State private var input = AmountInput()
    @State private var isLimitPriceOpen = false
    @State private var isLeverageOpen = false
    @State private var isAutoCloseOpen = false
    @State private var isReviewOpen = false
    @Environment(\.dismiss) private var dismiss
    @Environment(Portfolio.self) private var portfolio

    init(market: Market, direction: Direction = .long) {
        _ticket = State(initialValue: OrderTicket(market: market, direction: direction, leverage: 5))
    }

    private var state: TicketState {
        TicketValidator.evaluate(ticket, available: portfolio.available, rules: DemoData.rules)
    }

    private var preview: OrderPreview? { state.preview }

    private var isValid: Bool {
        if case .valid = state { return true }
        return false
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: Spacing.s16) {
                header
                amountBlock
                TicketRows(
                    ticket: $ticket,
                    preview: preview,
                    onLimitPrice: { isLimitPriceOpen = true },
                    onLeverage: { isLeverageOpen = true },
                    onAutoClose: { isAutoCloseOpen = true }
                )
                Spacer(minLength: 0)
                reviewButton
                Keypad { key in
                    if input.press(key) { ticket.amount = input.value }
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.bottom, Spacing.s8)
        }
        .sheet(isPresented: $isLimitPriceOpen) {
            LimitPriceSheet(ticket: $ticket)
        }
        .sheet(isPresented: $isLeverageOpen) {
            LeverageSheet(ticket: $ticket)
        }
        .sheet(isPresented: $isAutoCloseOpen) {
            AutoCloseSheet(ticket: $ticket)
        }
        .sheet(isPresented: $isReviewOpen) {
            if let preview {
                ReviewSheet(preview: preview, onPlace: { portfolio.place(preview) }, onDone: { dismiss() })
            }
        }
        .sensoryFeedback(.selection, trigger: input.text)
    }

    private var header: some View {
        HStack {
            Button("Back", systemImage: "chevron.left") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)
            Spacer()
            HStack(spacing: Spacing.s8) {
                CoinMark(ticker: ticket.market.baseAsset, size: 24)
                Text(ticket.market.baseAsset)
                    .textStyle(.labelTicker)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundStyle(Color.textPrimary)
    }

    private var amountBlock: some View {
        VStack(spacing: Spacing.s8) {
            Button {
                withAnimation(.smooth) { ticket.direction = ticket.direction == .long ? .short : .long }
            } label: {
                let side = ticket.direction == .long ? "Long" : "Short"
                Label("\(side) · \(NumberFormat.price(ticket.market.price))", systemImage: "arrow.up.arrow.down")
                    .labelStyle(TrailingIconLabelStyle())
                    .textStyle(.captionDefault)
                    .foregroundStyle(ticket.direction == .long ? Color.textGain : Color.textLoss)
            }
            .buttonStyle(.plain)
            Text(input.display)
                .textStyle(.displayAmount)
                .foregroundStyle(Color.textPrimary)
                .contentTransition(.numericText())
                .animation(.snappy, value: input.text)
            underAmount
        }
    }

    @ViewBuilder private var underAmount: some View {
        if let issue = state.issues.first {
            Text(issue.message)
                .textStyle(.captionDefault)
                .foregroundStyle(Color.textWarning)
        } else if let preview {
            let liquidation = NumberFormat.liquidationPrice(preview.liquidationPrice, direction: ticket.direction)
            let state = preview.assessment.state
            let away = NumberFormat.riskPercent(preview.distanceToLiquidation)
            Text("Liquidation \(liquidation) · \(away) away")
                .textStyle(.captionDefault)
                .foregroundStyle(state == .safe ? Color.textSecondary : state.tint)
        } else {
            HStack(spacing: Spacing.s8) {
                Text("\(NumberFormat.dollars(portfolio.available)) available")
                    .foregroundStyle(Color.textSecondary)
                Text("Add funds")
                    .foregroundStyle(Color.textAccent)
            }
            .textStyle(.captionDefault)
        }
    }

    private var reviewButton: some View {
        Button {
            isReviewOpen = true
        } label: {
            Text("Review")
                .textStyle(.bodyStrong)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.glassProminent)
        .tint(Color.fillPrimary)
        .disabled(!isValid)
    }
}

/// Puts a label's icon after its title.
struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.s4) {
            configuration.title
            configuration.icon
        }
    }
}
