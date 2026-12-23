import DesignSystem
import SwiftUI
import TradingCore

/// Review: every figure of the order before it is placed, then the result.
struct ReviewSheet: View {
    let preview: OrderPreview
    let onPlace: () -> Void
    let onDone: () -> Void
    @State private var isPlaced = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if isPlaced { placed } else { review }
            }
            .padding(Spacing.s16)
            .navigationTitle(isPlaced ? "" : "Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Color.bgSheet)
        .sensoryFeedback(.success, trigger: isPlaced)
    }

    private var review: some View {
        VStack(spacing: Spacing.s16) {
            VStack(spacing: 0) {
                line("Market", preview.marketSymbol)
                line("Side", preview.direction == .long ? "Long" : "Short")
                line("Order type", orderType)
                line("Margin", NumberFormat.dollars(preview.margin))
                line("Leverage", NumberFormat.leverage(preview.leverage))
                line("Size", NumberFormat.dollars(preview.size))
                line("Entry price", NumberFormat.price(preview.entryPrice))
                line(
                    "Liquidation",
                    NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction),
                    tint: preview.assessment.state.tint
                )
                if let takeProfit = preview.autoClose.takeProfit {
                    line("Take profit", NumberFormat.price(takeProfit))
                }
                if let stopLoss = preview.autoClose.stopLoss {
                    line("Stop loss", NumberFormat.price(stopLoss))
                }
                line("Fee", NumberFormat.dollars(preview.fee))
            }
            .padding(.horizontal, Spacing.s16)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
            Spacer()
            Button {
                onPlace()
                withAnimation(.smooth(duration: 0.4)) { isPlaced = true }
            } label: {
                Text(placeTitle)
                    .textStyle(.bodyStrong)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .tint(preview.direction == .long ? Color.fillLong : Color.fillShort)
        }
    }

    private var placed: some View {
        VStack(spacing: Spacing.s16) {
            Spacer()
            Image(systemName: "checkmark")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Color.textGain)
                .frame(width: 88, height: 88)
                .glassEffect(.regular, in: .circle)
                .symbolEffect(.bounce, value: isPlaced)
            Text(isLimit ? "Order placed" : "Position opened")
                .textStyle(.titleSheet)
                .foregroundStyle(Color.textPrimary)
            Text(summary)
                .textStyle(.bodyDefault)
                .foregroundStyle(Color.textSecondary)
            Spacer()
            Button {
                dismiss()
                onDone()
            } label: {
                Text("Done")
                    .textStyle(.bodyStrong)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .tint(Color.fillPrimary)
        }
    }

    private var placeTitle: String {
        if isLimit { return "Place order" }
        return preview.direction == .long ? "Open long" : "Open short"
    }

    private var isLimit: Bool {
        if case .limit = preview.kind { return true }
        return false
    }

    private var orderType: String {
        if case .limit(let price) = preview.kind { return "Limit at \(NumberFormat.price(price))" }
        return "Market"
    }

    private var summary: String {
        "\(preview.marketSymbol) · \(NumberFormat.leverage(preview.leverage)) · \(NumberFormat.dollars(preview.size))"
    }

    private func line(_ title: String, _ value: String, tint: Color = .textPrimary) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(value).foregroundStyle(tint)
        }
        .textStyle(.bodyDefault)
        .frame(minHeight: 40)
    }
}
