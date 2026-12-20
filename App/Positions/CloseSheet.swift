import DesignSystem
import SwiftUI
import TradingCore

/// P3 Close (Figma 1508:3038): 25, 50, 75 or 100% of the size, the estimate after fees, then Close.
/// A partial close that would leave under the minimum margin is not offered.
struct CloseSheet: View {
    let snapshot: PositionSnapshot
    let confirm: (Decimal) -> Void
    let cancel: () -> Void

    @State private var share = Decimal.exact("0.5")
    @State private var contentHeight: CGFloat = 520
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let words: [Decimal: String] = [
        .exact("0.25"): "A quarter of", .exact("0.5"): "Half of", .exact("0.75"): "Three quarters of", 1: "All of",
    ]

    var body: some View {
        let position = snapshot.position
        let estimate = snapshot.closeEstimate(share: share, rules: DemoData.rules)
        let net = estimate.netPnL.cents
        let percent = NSDecimalNumber(decimal: share * 100).intValue
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Close", close: cancel)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    VStack(spacing: Spacing.s4) {
                        Text(NumberFormat.dollars(position.size * share))
                            .textStyle(.wideBalance)
                            .foregroundStyle(Color.textPrimary)
                            .contentTransition(.numericText())
                        Text("\(Self.words[share] ?? "") the \(NumberFormat.dollars(position.size)) size")
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    HStack(spacing: Spacing.s8) {
                        ForEach(CloseEstimate.shares, id: \.self) { option in
                            chip(option, position: position)
                        }
                    }
                    VStack(spacing: Spacing.s12) {
                        FigureRow(label: "Result after fees", value: NumberFormat.signedDollars(net))
                        FigureRow(label: "Fee", value: NumberFormat.dollars(estimate.fee))
                        FigureRow(
                            label: "Back to available",
                            value: NumberFormat.dollars((position.margin * estimate.share + estimate.netPnL).cents)
                        )
                        if share < 1 {
                            FigureRow(
                                label: "Left open", value: "\(NumberFormat.dollars(estimate.remaining.margin)) margin")
                            FigureRow(
                                label: "Liquidation price",
                                value: NumberFormat.liquidationPrice(
                                    estimate.liquidationPrice, direction: position.direction)
                                    + ", unchanged"
                            )
                        }
                    }
                    .padding(Spacing.s16)
                    .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                }
            }
            Button("Close \(percent)% \u{00B7} about \(NumberFormat.signedDollars(net)) after fees") { confirm(share) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("close.confirm")
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .fixedSize(horizontal: false, vertical: !typeSize.isAccessibilitySize)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            contentHeight = ceil($0 / 4) * 4
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .height(contentHeight)])
        .presentationBackground(Color.bgSheet)
        .presentationCornerRadius(Radius.sheet)
    }

    private func chip(_ option: Decimal, position: Position) -> some View {
        let selected = option == share
        let allowed = CloseEstimate.canClose(margin: position.margin, share: option, rules: DemoData.rules)
        let title = "\(NSDecimalNumber(decimal: option * 100).intValue)%"
        return Button(title) { share = option }
            .textStyle(.labelChip)
            .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
            .buttonStyle(.plain)
            .disabled(!allowed)
            .opacity(allowed ? 1 : 0.4)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(allowed ? "" : "It would leave less than the minimum margin")
            .accessibilityIdentifier("close.chip.\(title)")
    }
}
