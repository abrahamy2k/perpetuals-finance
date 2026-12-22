import DesignSystem
import SwiftUI
import TradingCore

/// How a position ended: Liquidated (the margin lost, nothing else), or Closed by take profit or stop loss.
struct ClosedSummaryView: View {
    @Environment(\.dangerColor) private var dangerColor
    let summary: ClosedSummary

    var body: some View {
        let liquidated = summary.kind == .liquidated
        VStack(spacing: Spacing.s8) {
            Image(systemName: liquidated ? "exclamationmark.triangle.fill" : "checkmark")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(liquidated ? dangerColor : Color.brandAccentSoft)
                .frame(width: 52, height: 52)
                .background(Color.surfaceTintStrongOpaque, in: Circle())
                .padding(.bottom, Spacing.s8)
                .accessibilityHidden(true)
            Text(summary.title)
                .textStyle(.brandButton)
                .foregroundStyle(liquidated ? dangerColor : Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if !liquidated && summary.kind != .closed {
                Text("At \(NumberFormat.price(summary.price))").textStyle(.wideCaption).foregroundStyle(
                    Color.textSecondary)
            }
            Text(summary.body)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            if liquidated {
                Text("Result").textStyle(.wideCaption).foregroundStyle(Color.textSecondary).padding(.top, Spacing.s16)
                Text(NumberFormat.signedDollars(summary.result)).textStyle(.wideBanner).foregroundStyle(Color.textLoss)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("position.closed")
    }
}
