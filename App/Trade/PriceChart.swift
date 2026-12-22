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

    @State private var range = ChartRange.oneHour

    var body: some View {
        let points = history.points(in: range, now: Date())
        let lines = references(points)
        VStack(spacing: Spacing.s12) {
            PriceChart(points: points, references: lines, stale: stale)
                .frame(height: height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary(points, lines))
                .accessibilityIdentifier("chart")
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
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("chart.range.\(option.rawValue)")
        }
    }
}

/// The price line in the brand teal with a soft fill, ending on a dot at the mark. Grey while prices are Stale.
struct PriceChart: View {
    let points: [PricePoint]
    /// P2 only: gridlines, entry and liquidation (flows.md §5 N). Without it the chart keeps its own fit.
    var references: ChartReferences?
    var stale = false

    /// With references, a right gutter holds the gridline prices, so the line and its dot stay clear of them and
    /// the dot ends whole inside the plot.
    static let labelGutter: CGFloat = 64
    private static let dot: CGFloat = 6

    var body: some View {
        let color = stale ? Color.textSecondary : Color.brandAccent
        let domain = priceDomain
        GeometryReader { proxy in
            let line = plotted(in: proxy.size, domain: domain)
            ZStack(alignment: .topLeading) {
                if let references {
                    ChartReferenceLayer(references: references) { y($0, domain: domain, height: proxy.size.height) }
                }
                if let last = line.last {
                    Path { path in
                        path.addLines(line)
                        path.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                        path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(stale ? 0.16 : 0.42), color.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    Path { path in path.addLines(line) }
                        .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    Circle()
                        .fill(Color.textPrimary)
                        .frame(width: Self.dot, height: Self.dot)
                        // Whole inside the plot at its right edge.
                        .position(x: min(last.x, proxy.size.width - Self.dot / 2), y: last.y)
                }
            }
        }
        // A new range or a new mark redraws at once.
        .transaction { $0.animation = nil }
    }

    /// The prices the plot spans: the references' domain when set, else the line's own.
    private var priceDomain: (low: Double, high: Double) {
        if let references { return (references.domainLow, references.domainHigh) }
        let prices = points.map(\.price)
        return (prices.min() ?? 0, prices.max() ?? 0)
    }

    /// The vertical position of a price. The line's own fit leaves room for the dot at the top and bottom.
    private func y(_ price: Double, domain: (low: Double, high: Double), height: CGFloat) -> CGFloat {
        guard domain.high > domain.low else { return height / 2 }
        let inset = references == nil ? Self.dot : 0
        return inset + (height - 2 * inset) * CGFloat(1 - (price - domain.low) / (domain.high - domain.low))
    }

    private func plotted(in size: CGSize, domain: (low: Double, high: Double)) -> [CGPoint] {
        guard points.count > 1, let first = points.first, let last = points.last else { return [] }
        let time = max(last.time.timeIntervalSince(first.time), 1)
        // With references the series and its dot end 12 pt before the price gutter, so no label sits on the line.
        let width = references == nil ? size.width : max(0, size.width - Self.labelGutter - 12)
        return points.map { point in
            CGPoint(
                x: width * CGFloat(point.time.timeIntervalSince(first.time) / time),
                y: y(point.price, domain: domain, height: size.height))
        }
    }
}
