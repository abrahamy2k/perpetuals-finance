import DesignSystem
import SwiftUI
import TradingCore

/// What the P2 chart reads against: the core's scale, the entry and the liquidation price.
struct ChartReferences: Equatable {
    let scale: ChartScale
    let entry: Decimal
    let liquidation: Decimal
    let direction: Direction
    let isDanger: Bool

    var domainLow: Double { NSDecimalNumber(decimal: scale.domainLow).doubleValue }
    var domainHigh: Double { NSDecimalNumber(decimal: scale.domainHigh).doubleValue }

    /// Added to the chart's summary: `Entry $0.2340. Liquidation $0.2118, 4.3% below the mark.`
    func accessibilitySummary(mark: Decimal) -> String {
        guard NumberFormat.hasLiquidationPrice(liquidation) else {
            return "Entry \(NumberFormat.price(entry)). No liquidation price."
        }
        let distance = mark > 0 ? abs(mark - liquidation) / mark : 0
        return "Entry \(NumberFormat.price(entry)). Liquidation "
            + "\(NumberFormat.liquidationPrice(liquidation, direction: direction)), "
            + "\(NumberFormat.riskPercent(distance)) \(direction == .long ? "below" : "above") the mark."
    }
}

/// The dashed entry and the liquidation line or its edge label. Each label stands on its line. No gridlines and no
/// prices at the side. No new colour: only the liquidation in Danger takes risk/danger.
struct ChartReferenceLayer: View {
    @Environment(\.dangerColor) private var dangerColor
    let references: ChartReferences
    /// While a point is read its label takes the top, so a reference label up there hides.
    var reading = false
    let y: (Double) -> CGFloat

    private static let labelHeight: CGFloat = 16
    /// Above this share of the plot a label stands where the reading's own goes.
    private static let topClear = 0.3

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let entry = y(NSDecimalNumber(decimal: references.entry).doubleValue)
            let liquidation = y(NSDecimalNumber(decimal: references.liquidation).doubleValue)
            let color = references.isDanger ? dangerColor : Color.textSecondaryStrong
            ZStack(alignment: .topLeading) {
                label(
                    "Entry \(NumberFormat.price(references.entry))", color: .textSecondaryStrong,
                    top: entry - Self.labelHeight, plot: size.height)
                if let edge = references.scale.edgeLabel {
                    // Further than the plot reaches, so its words stand outside it, on their side.
                    Text(edge)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                        .offset(y: references.direction == .long ? size.height + 2 : -Self.labelHeight - 2)
                } else if references.scale.liquidationInside {
                    label(
                        "Liquidation "
                            + NumberFormat.liquidationPrice(references.liquidation, direction: references.direction),
                        color: color, top: liquidation - Self.labelHeight, plot: size.height)
                    rule(at: liquidation, width: size.width).stroke(color, lineWidth: 1)
                }
                rule(at: entry, width: size.width)
                    .stroke(Color.textMuted, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .accessibilityHidden(true)
    }

    private func rule(at y: CGFloat, width: CGFloat) -> Path {
        Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: width - PriceChart.endInset, y: y)]) }
    }

    /// A reference label on a canvas plate, so no line runs through its words.
    private func label(_ text: String, color: Color, top: CGFloat, plot: CGFloat) -> some View {
        Text(text)
            .textStyle(.wideCaption)
            // One line of a known height, or it covers the ranges under the plot. The rows below carry both prices.
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(color)
            .padding(.trailing, Spacing.s4)
            .background(Color.bgCanvas.opacity(0.9))
            .offset(y: top)
            .opacity(reading && top + Self.labelHeight < plot * Self.topClear ? 0 : 1)
            .animation(.easeOut(duration: 0.12), value: reading)
    }
}
