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

    /// Added to the chart's summary: `Entry $0.2340. Liquidation $0.2118, 4.3% below the mark.`
    func accessibilitySummary(mark: Decimal) -> String {
        guard liquidation > 0 else { return "Entry \(NumberFormat.price(entry)). No liquidation price." }
        let distance = mark > 0 ? Decimal.settled(abs(mark - liquidation) / mark) : 0
        return "Entry \(NumberFormat.price(entry)). Liquidation "
            + "\(NumberFormat.liquidationPrice(liquidation, direction: direction)), "
            + "\(NumberFormat.riskPercent(distance)) \(direction == .long ? "below" : "above") the mark."
    }
}

/// The two lines a position is read against, each with its own price on it: the entry dashed, liquidation solid. Any
/// other price is read by touching the chart. No new colour: only the liquidation in Danger takes risk/danger.
struct ChartReferenceLayer: View {
    @Environment(\.dangerColor) private var dangerColor
    let references: ChartReferences
    /// Liquidation when it is too far for the plot, with its distance of now.
    let edgeLabel: String?
    /// The label of a point being read sits at the top of the plot: a label up there gives it the room.
    let clearsTop: Bool
    let plotter: ChartPlotter

    /// A reference above this share of the plot has its words where the reading goes.
    private static let topShare: CGFloat = 0.3

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            reference(
                "Entry \(NumberFormat.price(references.entry))", at: references.entry, color: .textMuted,
                words: .textMuted, dash: [4, 4])
            if references.scale.liquidationInside {
                let color = references.isDanger ? dangerColor : Color.textSecondary
                let price = NumberFormat.liquidationPrice(references.liquidation, direction: references.direction)
                reference("Liquidation \(price)", at: references.liquidation, color: color, words: color, dash: [])
            } else if let edgeLabel {
                edge(edgeLabel)
            }
        }
        .frame(width: plotter.size.width, height: plotter.size.height, alignment: .bottomLeading)
        // Drawn inside the plot, so they keep their size: at large text the same prices are in the rows below, and
        // VoiceOver reads them with the chart.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }

    private func reference(
        _ text: String, at price: Decimal, color: Color, words: Color, dash: [CGFloat]
    ) -> some View {
        let line = plotter.y(NSDecimalNumber(decimal: price).doubleValue)
        return ZStack(alignment: .bottomLeading) {
            Path { $0.addLines([CGPoint(x: 0, y: line), CGPoint(x: plotter.size.width, y: line)]) }
                .stroke(color, style: StrokeStyle(lineWidth: 1, dash: dash))
            Text(text)
                .textStyle(.wideCaption)
                .foregroundStyle(words)
                .amountLine()
                // On the ground's own colour, so the price passes behind the words. It ends just over the line.
                .padding(.horizontal, Spacing.s4)
                .background(Color.bgCanvas.opacity(0.9))
                .modifier(ChartLabelFade(isHidden: clearsTop && line < plotter.size.height * Self.topShare))
                .offset(x: -Spacing.s4, y: line - 1 - plotter.size.height)
        }
        .frame(width: plotter.size.width, height: plotter.size.height, alignment: .bottomLeading)
    }

    /// Out of the plot, on the side where liquidation is.
    private func edge(_ text: String) -> some View {
        let isLong = references.direction == .long
        return Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textMuted)
            .amountLine()
            .frame(height: Self.edgeHeight)
            .offset(y: isLong ? Self.edgeHeight + Spacing.s2 : -plotter.size.height - Spacing.s2)
    }

    static let edgeHeight: CGFloat = 16
}

/// The words of a line give their place to the reading, in 120 ms.
private struct ChartLabelFade: ViewModifier {
    let isHidden: Bool
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isHidden ? 0 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHidden)
    }
}
