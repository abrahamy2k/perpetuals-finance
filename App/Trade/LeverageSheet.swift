import DesignSystem
import SwiftUI
import TradingCore

/// Leverage: a ruler from 1X to the market's maximum, with the distance to liquidation it leaves.
struct LeverageSheet: View {
    @Binding var ticket: OrderTicket
    @State private var value: Double = 5
    @Environment(\.dismiss) private var dismiss

    private var leverage: Int { Int(value.rounded()) }

    private var distance: Decimal { DemoData.rules.moveToLiquidation(leverage: leverage) }

    private var state: RiskState {
        RiskRule.standard.assess(RiskReading(distanceToLiquidation: distance, bufferLeft: 1)).state
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.s32) {
                VStack(spacing: Spacing.s8) {
                    Text(NumberFormat.leverage(leverage))
                        .textStyle(.displayAmount)
                        .foregroundStyle(Color.textPrimary)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: leverage)
                    Text("Liquidation \(NumberFormat.riskPercent(distance)) away · \(state.label)")
                        .textStyle(.captionDefault)
                        .foregroundStyle(state.tint)
                }
                Slider(value: $value, in: 1...Double(ticket.market.maxLeverage), step: 1)
                    .tint(state.tint)
                    .accessibilityLabel("Leverage")
                    .accessibilityValue(NumberFormat.leverage(leverage))
                HStack {
                    Text("1X")
                    Spacer()
                    Text(NumberFormat.leverage(ticket.market.maxLeverage))
                }
                .textStyle(.captionDefault)
                .foregroundStyle(Color.textMuted)
                Spacer()
            }
            .padding(Spacing.s24)
            .navigationTitle("Leverage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") {
                        ticket.leverage = leverage
                        dismiss()
                    }
                    .tint(Color.fillPrimary)
                }
            }
            .sensoryFeedback(.selection, trigger: leverage)
            .sensoryFeedback(.warning, trigger: state) { old, new in new > old }
        }
        .presentationDetents([.medium])
        .presentationBackground(Color.bgSheet)
        .onAppear { value = Double(ticket.leverage) }
    }
}
