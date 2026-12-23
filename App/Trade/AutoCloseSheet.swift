import DesignSystem
import SwiftUI
import TradingCore

/// Auto close: take profit and stop loss prices, with one row of return chips for the row being edited.
struct AutoCloseSheet: View {
    @Binding var ticket: OrderTicket
    @State private var takeProfit = ""
    @State private var stopLoss = ""
    @FocusState private var focus: Side?
    @Environment(\.dismiss) private var dismiss

    enum Side: Hashable {
        case takeProfit
        case stopLoss
    }

    private var chips: [Decimal] {
        focus == .stopLoss
            ? [.exact("-0.10"), .exact("-0.25"), .exact("-0.50")]
            : [.exact("0.10"), .exact("0.25"), .exact("0.50"), .exact("1")]
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.s16) {
                VStack(spacing: 0) {
                    field("Take profit", text: $takeProfit, side: .takeProfit)
                    Divider().overlay(Color.borderSubtle)
                    field("Stop loss", text: $stopLoss, side: .stopLoss)
                }
                .padding(.horizontal, Spacing.s16)
                .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
                chipRow
                Spacer()
            }
            .padding(Spacing.s16)
            .navigationTitle("Auto close")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.bgSheet)
        .onAppear {
            takeProfit = ticket.autoClose.takeProfit.map(Self.plain) ?? ""
            stopLoss = ticket.autoClose.stopLoss.map(Self.plain) ?? ""
            focus = .takeProfit
        }
    }

    private func field(_ title: String, text: Binding<String>, side: Side) -> some View {
        HStack {
            Text(title)
                .textStyle(.bodyDefault)
                .foregroundStyle(Color.textSecondary)
            Spacer()
            TextField("$0.00", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .textStyle(.numericDefault)
                .foregroundStyle(Color.textPrimary)
                .focused($focus, equals: side)
                .tint(Color.textAccent)
                .accessibilityLabel("\(title) price")
        }
        .frame(minHeight: 52)
    }

    private var chipRow: some View {
        GlassEffectContainer(spacing: Spacing.s8) {
            HStack(spacing: Spacing.s8) {
                ForEach(chips, id: \.self) { target in
                    Button(NumberFormat.signedPercent(target)) { apply(target) }
                        .textStyle(.labelChip)
                        .foregroundStyle(Color.textPrimary)
                        .padding(.horizontal, Spacing.s12)
                        .frame(minHeight: 36)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
        }
        .animation(.smooth, value: focus)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Set", systemImage: "checkmark") {
                ticket.autoClose = AutoClose(takeProfit: decimal(takeProfit), stopLoss: decimal(stopLoss))
                dismiss()
            }
            .tint(Color.fillPrimary)
            .disabled(!isReadable(takeProfit) || !isReadable(stopLoss))
        }
    }

    private func apply(_ target: Decimal) {
        let price = TradingMath.price(
            forReturnOnMargin: target,
            direction: ticket.direction,
            entryPrice: ticket.referencePrice,
            leverage: ticket.leverage
        )
        let text = Self.plain(price)
        if target < 0 { stopLoss = text } else { takeProfit = text }
    }

    private static func plain(_ price: Decimal) -> String {
        NumberFormat.price(price).replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
    }

    /// Reads a typed price. The keypad types the region's decimal mark, so a comma counts as a period.
    private func decimal(_ text: String) -> Decimal? {
        let price = text.replacingOccurrences(of: ",", with: ".")
        guard price.wholeMatch(of: /[0-9]+(\.[0-9]*)?/) != nil else { return nil }
        return Decimal(string: price, locale: Locale(identifier: "en_US_POSIX"))
    }

    private func isReadable(_ text: String) -> Bool {
        text.isEmpty || decimal(text) != nil
    }
}
