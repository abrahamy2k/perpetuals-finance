import DesignSystem
import SwiftUI
import TradingCore

/// T5: the order's real figures (Figma 1528:4348 and the result states).
struct OrderResultView: View {
    let outcome: OrderOutcome
    let done: () -> Void
    /// View position, or View order for a placed limit.
    let view: () -> Void

    private var preview: OrderPreview {
        switch outcome {
        case .positionOpened(let preview), .limitOrderPlaced(let preview), .openedAfterDelay(let preview): preview
        }
    }

    private var isLimit: Bool {
        if case .limitOrderPlaced = outcome { return true }
        return false
    }

    var body: some View {
        let base = preview.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Spacing.s8) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Color.brandAccentSoft)
                        .frame(width: 52, height: 52)
                        .background(Color.surfaceTintStrongOpaque, in: Circle())
                        .padding(.bottom, Spacing.s8)
                        .accessibilityHidden(true)
                    Text(TicketCopy.resultTitle(outcome))
                        .textStyle(.brandButton)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if isLimit {
                        Text("Opens if \(base) reaches \(NumberFormat.price(preview.entryPrice))")
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    Text("Size").textStyle(.wideLabel).foregroundStyle(Color.textSecondary).padding(.top, Spacing.s8)
                    Text(NumberFormat.dollars(preview.size))
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    VStack(spacing: Spacing.s16) {
                        FigureRow(label: "Margin", value: NumberFormat.dollars(preview.margin))
                        FigureRow(
                            label: isLimit ? "Limit price" : "Entry price",
                            value: NumberFormat.price(preview.entryPrice))
                        FigureRow(label: isLimit ? "Fee at the fill" : "Fee", value: NumberFormat.dollars(preview.fee))
                        FigureRow(
                            label: "Liquidation price",
                            value: NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction)
                        )
                        // A label and value row like the rows above it, as on web.
                        FigureRow(
                            label: "Distance to liquidation",
                            value: NumberFormat.riskPercent(preview.distanceToLiquidation)
                        )
                        .accessibilityLabel("\(NumberFormat.riskPercent(preview.distanceToLiquidation)) to liquidation")
                        .accessibilityIdentifier("result.toLiquidation")
                    }
                    .padding(.top, Spacing.s24)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s48)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
            HStack(spacing: Spacing.s12) {
                Button("Done", action: done)
                    .buttonStyle(SecondaryButtonStyle())
                    .frame(maxWidth: 140)
                    .accessibilityIdentifier("result.done")
                Button(isLimit ? "View order" : "View position", action: view)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("result.view")
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.bottom, Spacing.s8)
        }
        // On the grain field, as every full screen (design-system.md §18.7, V-N1).
        .background { GrainField().ignoresSafeArea() }
    }
}
