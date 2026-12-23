import DesignSystem
import SwiftUI
import TradingCore

/// The price chart of a market or a position, with its range chips under it. On a position it also carries the entry
/// and the liquidation price, placed again for each range.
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
        let edgeLabel = edgeLabel(shown, reader)
        // The words under the plot, for a long whose liquidation is further than it reaches, take their room.
        let gap = edgeLabel != nil && snapshot?.position.direction == .long ? Spacing.s28 : Spacing.s12
        VStack(spacing: gap) {
            PriceChart(series: shown, edgeLabel: edgeLabel, reader: reader, stale: stale)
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

    /// The distance in it is the one of now, also while the series is held still under a finger.
    private func edgeLabel(_ shown: ChartSeries, _ reader: ChartReader) -> String? {
        guard let held = shown.references?.scale.edgeLabel else { return nil }
        guard reader.isOn else { return held }
        return references(history.points(in: range, now: Date()))?.scale.edgeLabel ?? held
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
    let edgeLabel: String?
    let reader: ChartReader
    var stale = false

    var body: some View {
        GeometryReader { proxy in
            let plotter = ChartPlotter(points: series.points, references: series.references, in: proxy.size)
            ZStack(alignment: .topLeading) {
                line(plotter)
                    .mask(alignment: .leading) { ChartDimMask(reader: reader, plotter: plotter) }
                if let references = series.references {
                    ChartReferenceLayer(
                        references: references, edgeLabel: edgeLabel, clearsTop: reader.isOn, plotter: plotter)
                }
                if series.points.count > 1, let last = series.points.last {
                    ChartEndDot(reader: reader, place: plotter.whole(plotter.place(last)))
                }
            }
        }
        // A new range or a new mark redraws at once.
        .transaction { $0.animation = nil }
    }

    @ViewBuilder private func line(_ plotter: ChartPlotter) -> some View {
        let color = stale ? Color.textSecondary : Color.brandAccent
        let points = series.points.count > 1 ? series.points.map(plotter.place) : []
        // Quieter behind the two lines of a position.
        let fill = stale || series.references != nil ? 0.16 : 0.42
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
                        colors: [color.opacity(fill), color.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                Path { path in path.addLines(points) }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
        .frame(width: plotter.size.width, height: plotter.size.height, alignment: .topLeading)
    }
}

/// The price of now, on the end of the line. It dims with what comes after a point being read.
private struct ChartEndDot: View {
    let reader: ChartReader
    let place: CGPoint
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(Color.textPrimary)
            .frame(width: ChartPlotter.dot, height: ChartPlotter.dot)
            .opacity(reader.isOn ? 0.3 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: reader.isOn ? 0.12 : 0.18), value: reader.isOn)
            .offset(x: place.x - ChartPlotter.dot / 2, y: place.y - ChartPlotter.dot / 2)
    }
}
