import DesignSystem
import SwiftUI
import TradingCore

/// The order ticket (Figma 1493:2246 Empty, 1492:2188 Amount entered): amount, the liquidation
/// line, available, Leverage and Size, Review, and the keypad pinned at the bottom.
struct OrderTicketView: View {
    @State private var model: TicketModel
    let back: () -> Void
    let open: (PendingDestination) -> Void

    init(
        market: Market,
        direction: Direction,
        available: Decimal,
        lastLeverage: Int?,
        back: @escaping () -> Void,
        open: @escaping (PendingDestination) -> Void
    ) {
        _model = State(
            initialValue: TicketModel(
                market: market, direction: direction, available: available, lastLeverage: lastLeverage
            )
        )
        self.back = back
        self.open = open
    }

    @State private var showsLeverage = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            ScrollView {
                VStack(spacing: Spacing.s8) {
                    Text(model.input.display)
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                        .accessibilityLabel("Margin, \(model.input.display)")
                        .accessibilityIdentifier("ticket.amount")
                    Text(model.line)
                        .textStyle(.wideLabel)
                        .foregroundStyle(model.hasIssue ? Color.textPrimary : Color.textSecondaryStrong)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .transaction { $0.animation = nil }
                        .accessibilityIdentifier("ticket.line")
                    Text("\(NumberFormat.dollars(model.available)) Available")
                        .textStyle(.wideLabel)
                        .foregroundStyle(Color.textSecondary)
                    Button("Add funds") { open(PendingDestination(title: "Add funds")) }
                        .textStyle(.brandLink)
                        .foregroundStyle(Color.brandAccentSoft)
                        .buttonStyle(.plain)
                        .frame(minHeight: 44)

                    VStack(spacing: Spacing.s4) {
                        Button {
                            showsLeverage = true
                        } label: {
                            HStack {
                                Text("Leverage").foregroundStyle(Color.textSecondary)
                                Spacer()
                                Text(NumberFormat.leverage(model.leverage)).foregroundStyle(Color.textPrimary)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.textPrimary)
                            }
                            .textStyle(.wideLabel)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Leverage")
                        .accessibilityValue(NumberFormat.leverage(model.leverage))
                        .accessibilityIdentifier("ticket.leverage")

                        FigureRow(label: "Size", value: NumberFormat.dollars(model.reading.size))
                            .frame(minHeight: 44)
                    }
                    .padding(.top, Spacing.s24)
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s24)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: Spacing.s16) {
                Button("Review") { open(PendingDestination(title: "Review")) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canReview)
                    .accessibilityIdentifier("ticket.review")
                Keypad(press: model.press)
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s12)
            .padding(.bottom, Spacing.s8)
            .background(alignment: .top) {
                LinearGradient(
                    colors: [Color.bgCanvas.opacity(0), Color.bgRaised],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showsLeverage) {
            LeverageSheet(model: model) { showsLeverage = false }
        }
    }

    private var toolbar: some View {
        ZStack {
            VStack(spacing: 0) {
                Text(model.market.baseAsset).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                Text(TicketCopy.subtitle(direction: model.direction, price: model.market.price))
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack {
                BackButton(action: back)
                Spacer()
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s8)
    }
}
