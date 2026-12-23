import DesignSystem
import SwiftUI
import TradingCore

/// Limit price: the price the order waits for, next to the current one.
struct LimitPriceSheet: View {
    @Binding var ticket: OrderTicket
    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private var price: Decimal? {
        PriceText.decimal(text).flatMap { $0 > 0 ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.s16) {
                HStack {
                    Text("Limit price")
                        .textStyle(.bodyDefault)
                        .foregroundStyle(Color.textSecondary)
                    Spacer()
                    TextField("$0.00", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .textStyle(.numericDefault)
                        .foregroundStyle(Color.textPrimary)
                        .focused($isFocused)
                        .tint(Color.textAccent)
                        .accessibilityLabel("Limit price")
                }
                .frame(minHeight: 52)
                .padding(.horizontal, Spacing.s16)
                .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
                Text("Market price \(NumberFormat.price(ticket.market.price))")
                    .textStyle(.captionDefault)
                    .foregroundStyle(Color.textSecondary)
                    .padding(.horizontal, Spacing.s16)
                Spacer()
            }
            .padding(Spacing.s16)
            .navigationTitle("Limit price")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.bgSheet)
        .onAppear {
            text = PriceText.plain(ticket.referencePrice)
            isFocused = true
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Set", systemImage: "checkmark") {
                if let price { ticket.kind = .limit(price: price) }
                dismiss()
            }
            .tint(Color.fillPrimary)
            .disabled(price == nil)
        }
    }
}
