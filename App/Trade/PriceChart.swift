import DesignSystem
import SwiftUI
import TradingCore

/// The price chart of a market or a position, with its range chips under it. On a position it also carries the scale,
/// the entry and the liquidation price (flows.md §5 N), worked out again for each range.
struct PriceChartSection: View {
    let symbol: String
    let history: PriceHistory
    /// The position the chart reads against; nil on a market.
    var snapshot: PositionSnapshot?
    let height: CGFloat
    /// While prices are Stale the path stops and turns grey. The chips still work.
    var stale = false

    /// Given by a screen whose big price follows the finger. Without it the label of the point carries the price.
    var reader: ChartReader?

    @State private var range = ChartRange.oneHour
    @State private var ownReader = ChartReader()

    var body: some View {
        let reader = reader ?? ownReader
        let shown = shown(reader)
        VStack(spacing: Spacing.s12) {
            PriceChart(series: shown, reader: reader, stale: stale)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary(shown.points, shown.references))
                .accessibilityIdentifier("chart")
                .overlay(alignment: .topLeading) {
                    GeometryReader { proxy in
                        ChartPointLayer(
                            reader: reader, shown: shown,
                            plotter: ChartPlotter(points: shown.points, references: shown.references, in: proxy.size),
                            showsPrice: self.reader == nil)
                    }
                }
                .frame(height: height)
            // One row, or two when the chips do not fit whole.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s8) { chips(ChartRange.allCases) }
                VStack(spacing: Spacing.s8) {
                    HStack(spacing: Spacing.s8) { chips(Array(ChartRange.allCases.prefix(3))) }
                    HStack(spacing: Spacing.s8) { chips(Array(ChartRange.allCases.suffix(2))) }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// What is on screen: the series as it stood when the finger came, or the one of now.
    private func shown(_ reader: ChartReader) -> ChartSeries {
        if reader.isOn {
            return ChartSeries(points: reader.points, references: reader.references, range: reader.range)
        }
        let points = history.points(in: range, now: Date())
        return ChartSeries(points: points, references: references(points), range: range)
    }

    private func references(_ points: [PricePoint]) -> ChartReferences? {
        guard let snapshot, let bounds = PriceHistory.bounds(points) else { return nil }
        let position = snapshot.position
        return ChartReferences(
            scale: ChartScale(
                low: bounds.low, high: bounds.high, entry: position.entryPrice,
                liquidation: snapshot.liquidationPrice, mark: snapshot.markPrice, direction: position.direction),
            entry: position.entryPrice, liquidation: snapshot.liquidationPrice, direction: position.direction,
            isDanger: snapshot.assessment.state == .danger)
    }

    private func summary(_ points: [PricePoint], _ references: ChartReferences?) -> String {
        let prices = PriceHistory.summary(symbol: symbol, range: range, points: points)
        guard let snapshot, let references else { return prices }
        return prices + " " + references.accessibilitySummary(mark: snapshot.markPrice)
    }

    private func chips(_ options: [ChartRange]) -> some View {
        ForEach(options, id: \.self) { option in
            let selected = option == range
            Button {
                (reader ?? ownReader).end()
                range = option
            } label: {
                Text(option.rawValue)
                    .textStyle(.labelChip)
                    .foregroundStyle(selected ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, Spacing.s12)
                    .frame(minWidth: 44, minHeight: 36)
                    .background(Capsule().fill(selected ? Color.surfaceGlassStrong : Color.clear))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("chart.range.\(option.rawValue)")
        }
    }
}

/// The price line in the brand teal with a soft fill, ending on a dot at the mark. Grey while prices are Stale.
struct PriceChart: View {
    let series: ChartSeries
    let reader: ChartReader
    var stale = false

    var body: some View {
        GeometryReader { proxy in
            let plotter = ChartPlotter(points: series.points, references: series.references, in: proxy.size)
            ZStack(alignment: .topLeading) {
                if let references = series.references {
                    ChartReferenceLayer(references: references, clearsTop: reader.isOn, y: plotter.y)
                }
                line(plotter)
                    .mask(alignment: .leading) { ChartDimMask(reader: reader, plotter: plotter) }
            }
        }
        // A new range or a new mark redraws at once.
        .transaction { $0.animation = nil }
    }

    @ViewBuilder private func line(_ plotter: ChartPlotter) -> some View {
        let color = stale ? Color.textSecondary : Color.brandAccent
        let points = series.points.count > 1 ? series.points.map(plotter.place) : []
        ZStack(alignment: .topLeading) {
            if let last = points.last {
                Path { path in
                    path.addLines(points)
                    path.addLine(to: CGPoint(x: last.x, y: plotter.size.height))
                    path.addLine(to: CGPoint(x: 0, y: plotter.size.height))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [color.opacity(stale ? 0.16 : 0.42), color.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                Path { path in path.addLines(points) }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                Circle()
                    .fill(Color.textPrimary)
                    .frame(width: ChartPlotter.dot, height: ChartPlotter.dot)
                    // Whole inside the plot at its right edge.
                    .position(x: last.x - ChartPlotter.dot / 2, y: last.y)
            }
        }
        .frame(width: plotter.size.width, height: plotter.size.height, alignment: .topLeading)
    }
}
