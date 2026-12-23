import DesignSystem
import SwiftUI
import TradingCore

/// An order that has opened nothing: one still being checked (flows.md §6 v2.5) or a limit that waits for its price.
/// The rows say what it would be. No meter, because no position exists.
struct OrderDetailView: View {
    enum Order: Hashable {
        /// By the write's client order ID.
        case pending(String)
        case resting(String)
    }

    let model: HomeModel
    let order: Order
    let back: () -> Void

    @State private var isAsking = false

    private var write: PendingWrite? {
        guard case .pending(let id) = order else { return nil }
        return model.account.pending.first { $0.id == id }
    }

    private var resting: LimitOrder? {
        guard case .resting(let id) = order else { return nil }
        return model.account.orders.first { $0.id == id }
    }

    private var preview: OrderPreview? {
        if case .open(let preview)? = write?.kind { return preview }
        return resting?.preview
    }

    private var checkingCancel: Bool { resting.map { model.isCancelPending($0.id) } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            HStack {
                BackButton(action: back)
                Spacer()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s24) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            if let resting { cancelButton(resting) }
        }
        .padding(.horizontal, Spacing.s16)
        .glowBackground()
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var content: some View {
        if let preview {
            Text(PendingCopy.itemTitle(preview))
                .textStyle(.wideTicker)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("order.title")
            if let write {
                PendingBanner(text: write.stillChecking ? PendingCopy.stillChecking : PendingCopy.orderBanner(write))
            } else if checkingCancel {
                PendingBanner(text: PendingCopy.cancelLine)
            }
            rows(preview)
        } else {
            Text(cleared)
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("pending.cleared")
        }
    }

    private func cancelButton(_ resting: LimitOrder) -> some View {
        Button("Cancel order") { isAsking = true }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(checkingCancel)
            .accessibilityIdentifier("order.cancel")
            .padding(.bottom, Spacing.s8)
            .cancelOrderQuestion(resting, isPresented: $isAsking) {
                model.cancel(orderID: resting.id)
                if !model.isCancelPending(resting.id) { back() }
            }
    }

    private func rows(_ preview: OrderPreview) -> some View {
        VStack(spacing: Spacing.s12) {
            if let resting { FigureRow(label: "Opens at", value: NumberFormat.price(resting.limitPrice)) }
            FigureRow(label: "Margin", value: NumberFormat.dollars(preview.margin))
            FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
            FigureRow(label: "Liquidation if it opens", value: liquidation(preview))
            FigureRow(label: "Fee", value: NumberFormat.dollars(preview.fee.cents))
        }
    }

    private func liquidation(_ preview: OrderPreview) -> String {
        guard NumberFormat.hasLiquidationPrice(preview.liquidationPrice) else { return "None" }
        return NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction)
            + " \u{00B7} " + NumberFormat.riskPercent(preview.distanceToLiquidation)
            + (preview.direction == .long ? " below" : " above")
    }

    /// It cleared while this screen was open: say how, from the resolution.
    private var cleared: String {
        guard case .pending(let id) = order else { return "This order is no longer waiting." }
        return model.resolutions[id]?.bannerText ?? "This order has cleared."
    }
}
