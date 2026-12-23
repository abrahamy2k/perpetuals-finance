import DesignSystem
import SwiftUI
import TradingCore

/// What a position's chart reads against: the core's scale, the entry and the liquidation price.
struct ChartReferences: Equatable {
    let scale: ChartScale
    let entry: Decimal
    let liquidation: Decimal
    let direction: Direction
    let isDanger: Bool

    var domainLow: Double { NSDecimalNumber(decimal: scale.domainLow).doubleValue }
    var domainHigh: Double { NSDecimalNumber(decimal: scale.domainHigh).doubleValue }

    /// The room for the gridline prices, right of the plot: wide enough for "$4,100.00" and "$118,000.00".
    var labelGutter: CGFloat {
        let longest = scale.gridlines.map { NumberFormat.price($0).count }.max() ?? 0
        return longest <= 7 ? 64 : CGFloat(longest) * 9 + 6
    }

    /// Added to the chart's summary: `Entry $0.2340. Liquidation $0.2118, 4.3% below the mark.`
    func accessibilitySummary(mark: Decimal) -> String {
        guard liquidation > 0 else { return "Entry \(NumberFormat.price(entry)). No liquidation price." }
        let distance = mark > 0 ? Decimal.settled(abs(mark - liquidation) / mark) : 0
        return "Entry \(NumberFormat.price(entry)). Liquidation "
            + "\(NumberFormat.liquidationPrice(liquidation, direction: direction)), "
            + "\(NumberFormat.distancePercent(distance)) \(direction == .long ? "below" : "above") the mark."
    }
}

/// Gridlines with their prices, the dashed entry and the liquidation line or its edge label (design-system.md §19.3).
/// No new colour: only the liquidation in Danger takes risk/danger.
struct ChartReferenceLayer: View {
    @Environment(\.dangerColor) private var dangerColor
    let references: ChartReferences
    /// The label of a point being read sits at the top of the plot: a label up there gives it the room.
    let clearsTop: Bool
    let y: (Double) -> CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let plot = max(0, width - references.labelGutter)
            ZStack(alignment: .topLeading) {
                ForEach(references.scale.gridlines, id: \.self) { price in
                    let line = y(NSDecimalNumber(decimal: price).doubleValue)
                    Path { $0.addLines([CGPoint(x: 0, y: line), CGPoint(x: width, y: line)]) }
                        .stroke(Color.borderSubtle, lineWidth: 1)
                    // In the right gutter, where the price line never reaches.
                    Text(NumberFormat.price(price))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                        .amountLine()
                        // On a canvas plate, so the series never runs through a price (as on web).
                        .padding(.horizontal, Spacing.s2)
                        .background(
                            Color.bgCanvas.opacity(0.85), in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                        .frame(width: references.labelGutter - 4, alignment: .trailing)
                        // Centred on its gridline in the gutter, held inside the chart at the top and bottom.
                        .offset(x: plot, y: min(max(line - 8, 0), proxy.size.height - 16))
                }
                let entry = y(NSDecimalNumber(decimal: references.entry).doubleValue)
                // Lines stop 8 pt before the price gutter (Figma 1770:12708).
                Path { $0.addLines([CGPoint(x: 0, y: entry), CGPoint(x: max(0, plot - 8), y: entry)]) }
                    .stroke(Color.textMuted, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                label("Entry \(NumberFormat.price(references.entry))", color: .textSecondaryStrong)
                    .offset(x: 4, y: entryLabelY(entry: entry, height: proxy.size.height))
                    .opacity(isUnderReading(entryLabelY(entry: entry, height: proxy.size.height)) ? 0 : 1)
                liquidation(plot: max(0, plot - 8), height: proxy.size.height, entryLabel: entry - 18)
            }
        }
        // Drawn inside the plot, so they keep their size: at large text the same prices are in the rows below, and
        // VoiceOver reads them with the chart.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }

    /// A reference label on a canvas backing, so no line runs through its words.
    private func label(_ text: String, color: Color) -> some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(color)
            .padding(.horizontal, Spacing.s4)
            .background(Color.bgCanvas.opacity(0.85), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private func isUnderReading(_ top: CGFloat) -> Bool { clearsTop && top < 20 }

    /// The entry label sits 4 pt above its line, and never within 20 pt of the liquidation edge label.
    private func entryLabelY(entry: CGFloat, height: CGFloat) -> CGFloat {
        guard references.scale.edgeLabel != nil else { return entry - 18 }
        return references.direction == .long ? min(entry - 18, height - 38) : max(entry - 18, 20)
    }

    @ViewBuilder private func liquidation(plot: CGFloat, height: CGFloat, entryLabel: CGFloat) -> some View {
        // risk/danger (heat/500, heat/400 under Increase Contrast) only in Danger; grey otherwise.
        let color = references.isDanger ? dangerColor : Color.textSecondaryStrong
        if let edge = references.scale.edgeLabel {
            label(edge, color: .textSecondaryStrong)
                .offset(x: 4, y: references.direction == .long ? height - 18 : 0)
                .opacity(isUnderReading(references.direction == .long ? height - 18 : 0) ? 0 : 1)
        } else if references.liquidation > 0 {
            let line = y(NSDecimalNumber(decimal: references.liquidation).doubleValue)
            Path { $0.addLines([CGPoint(x: 0, y: line), CGPoint(x: plot, y: line)]) }
                .stroke(color, lineWidth: 1)
            // Below a long's line (the price sits above it), above a short's.
            let text =
                "Liquidation \(NumberFormat.liquidationPrice(references.liquidation, direction: references.direction))"
            // When it would sit within 20 pt of the entry label, a short's label also goes below its line.
            let above = line - 18
            let belowLine = references.direction == .long || abs(above - entryLabel) < 20
            label(text, color: color)
                .offset(x: 4, y: belowLine ? line + 3 : above)
                .opacity(isUnderReading(belowLine ? line + 3 : above) ? 0 : 1)
        }
    }
}
