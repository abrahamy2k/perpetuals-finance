import DesignSystem
import SwiftUI
import TradingCore

/// Order type, leverage, size and auto close, grouped on one glass block.
struct TicketRows: View {
    @Binding var ticket: OrderTicket
    let preview: OrderPreview?
    let onLeverage: () -> Void
    let onAutoClose: () -> Void

    private var isLimit: Bool {
        if case .limit = ticket.kind { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            row("Order type") {
                Picker("Order type", selection: limitBinding) {
                    Text("Market").tag(false)
                    Text("Limit").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }
            Divider().overlay(Color.borderSubtle)
            Button(action: onLeverage) {
                row("Leverage") {
                    HStack(spacing: Spacing.s4) {
                        Text(NumberFormat.leverage(ticket.leverage))
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                    }
                }
            }
            .buttonStyle(.plain)
            Divider().overlay(Color.borderSubtle)
            row("Size") {
                Text(NumberFormat.dollars(preview?.size ?? 0))
            }
            Divider().overlay(Color.borderSubtle)
            row("Auto close") {
                Toggle("Auto close", isOn: autoCloseBinding).labelsHidden()
            }
        }
        .padding(.horizontal, Spacing.s16)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
    }

    private func row(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.textSecondary)
            Spacer()
            trailing().foregroundStyle(Color.textPrimary)
        }
        .textStyle(.bodyDefault)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private var limitBinding: Binding<Bool> {
        Binding(
            get: { isLimit },
            set: { ticket.kind = $0 ? .limit(price: ticket.market.price) : .market }
        )
    }

    private var autoCloseBinding: Binding<Bool> {
        Binding(
            get: { !ticket.autoClose.isEmpty },
            set: { isOn in
                if isOn { onAutoClose() } else { ticket.autoClose = .none }
            }
        )
    }
}
