import DesignSystem
import SwiftUI
import TradingCore

/// An open position on its market's detail (flows.md §4): a calm text card with the result, then the distance and the
/// liquidation price on their own lines. The whole card opens the position.
struct MarketPositionCard: View {
    let row: PositionRow
    let open: () -> Void

    @Environment(\.dangerColor) private var dangerColor

    private var resultColor: Color {
        switch row.isGain {
        case true?: .textGain
        case false?: .textLoss
        case nil: .textSecondary
        }
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        title
                        Spacer(minLength: Spacing.s8)
                        result
                    }
                    VStack(alignment: .leading, spacing: Spacing.s4) {
                        title
                        result
                    }
                    .amountLine()
                }
                Text(row.distanceText + " to liquidation").textStyle(.wideLabel).foregroundStyle(Color.textPrimary)
                Text(row.liquidationText).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                if let label = row.rowLabel { stateLine(label) }
            }
            .multilineTextAlignment(.leading)
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised.opacity(0.8), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressStyle())
        .accessibilityHint("Opens the position")
        .accessibilityIdentifier("market.position")
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(row.symbol).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
            Text(row.sideText).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
        }
    }

    private var result: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(row.pnlText).textStyle(.widePrice)
            Text(row.returnText).textStyle(.wideChange)
        }
        .foregroundStyle(resultColor)
    }

    /// Caution is a grey word; only Danger takes colour and the triangle. VoiceOver reads the full label.
    private func stateLine(_ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            if row.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(label).textStyle(.wideCaption).accessibilityLabel(row.stateWord ?? label)
        }
        .foregroundStyle(row.state == .danger ? dangerColor : Color.textSecondaryStrong)
    }
}
