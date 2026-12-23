import DesignSystem
import SwiftUI
import TradingCore

/// An order not confirmed yet. The banner says it may have opened and what is
/// held; the rows say what it would be. No meter, because no position is confirmed, and no actions.
struct PendingOrderView: View {
    let model: HomeModel
    let pendingID: String
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            HStack {
                BackButton(action: back)
                Spacer()
            }
            if let write = model.account.pending.first(where: { $0.id == pendingID }),
                case .open(let preview) = write.kind
            {
                Text(PendingCopy.itemTitle(preview))
                    .textStyle(.wideTicker)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                PendingBanner(text: write.stillChecking ? PendingCopy.stillChecking : PendingCopy.orderBanner(write))
                OrderFigures(preview: preview)
            } else {
                // It cleared while this screen was open: say how, from the resolution.
                Text(model.resolutions[pendingID]?.bannerText ?? "This order has cleared.")
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("pending.cleared")
            }
            Spacer()
        }
        .padding(.horizontal, Spacing.s16)
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// A limit that waits for its price: the same figures, and Cancel order. It leaves by itself when the order ends, which
/// its event tells.
struct RestingOrderView: View {
    let model: HomeModel
    let orderID: String
    let back: () -> Void

    @State private var confirming = false

    private var order: LimitOrder? { model.account.orders.first { $0.id == orderID } }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s24) {
            HStack {
                BackButton(action: back)
                Spacer()
            }
            if let order {
                let isChecking = model.isCancelPending(order.id)
                Text(order.title)
                    .textStyle(.wideTicker)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if isChecking { PendingBanner(text: PendingCopy.cancelLine) }
                VStack(spacing: Spacing.s12) {
                    FigureRow(label: "Limit price", value: NumberFormat.price(order.limitPrice))
                    OrderFigures(preview: OrderPreview(order, rules: model.prices.rules(order.marketSymbol)))
                }
                Spacer()
                Button("Cancel order") { confirming = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isChecking)
                    .accessibilityIdentifier("order.cancel")
                    .padding(.bottom, Spacing.s8)
                    .asksToCancel(order, isPresented: $confirming) { model.cancel(orderID: order.id) }
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, Spacing.s16)
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: order == nil) { _, hasEnded in if hasEnded { back() } }
    }
}

/// What an order would be once it opens.
private struct OrderFigures: View {
    let preview: OrderPreview

    private var distance: String {
        guard preview.liquidationPrice > 0 else { return "" }
        return " \u{00B7} "
            + NumberFormat.distancePercent(preview.distanceToLiquidation, liquidation: preview.liquidationPrice)
            + (preview.direction == .long ? " below" : " above")
    }

    var body: some View {
        VStack(spacing: Spacing.s12) {
            FigureRow(label: "Margin", value: NumberFormat.dollars(preview.margin))
            FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
            FigureRow(
                label: "Liquidation if it opens",
                value: NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction) + distance
            )
            FigureRow(label: "Fee", value: NumberFormat.dollars(preview.fee.cents))
        }
    }
}
