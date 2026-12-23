import DesignSystem
import SwiftUI
import TradingCore

/// The limit price, typed with the keypad, prefilled with the mark.
struct LimitPriceField: View {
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
            .buttonStyle(.press)
            .accessibilityLabel("Limit price, \(model.limitInput.display)")
            .accessibilityAddTraits(model.target == .limitPrice ? .isSelected : [])
            .accessibilityIdentifier("ticket.limitPrice")
            Text(model.limitCaption).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
        }
        .padding(.bottom, Spacing.s8)
    }
}
