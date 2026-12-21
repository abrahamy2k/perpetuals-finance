import DesignSystem
import SwiftUI
import TradingCore

/// P2 Pending order (flows.md §6 v2.5): an order not confirmed yet. The banner says it may have opened and what is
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
                VStack(spacing: Spacing.s12) {
                    FigureRow(label: "Margin", value: NumberFormat.dollars(preview.margin))
                    FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
                    FigureRow(
                        label: "Liquidation if it opens",
                        value: NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction)
                            + " \u{00B7} " + NumberFormat.riskPercent(preview.distanceToLiquidation)
                            + (preview.direction == .long ? " below" : " above")
                    )
                    FigureRow(label: "Fee", value: NumberFormat.dollars(preview.fee.cents))
                }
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
