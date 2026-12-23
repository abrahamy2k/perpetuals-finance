import DesignSystem
import SwiftUI
import TradingCore

/// The price chart of a market or a position, with its range chips under it (Figma Chart / Range 1816:3282). On a
/// position it also carries the entry and the liquidation price, worked out again for each range. A finger across it
/// reads one real point; a tap alone holds the reading 2.5 seconds.
struct PriceChartSection: View {
    let symbol: String
    let history: PriceHistory
    /// The position the chart reads against; nil on a market.
    var snapshot: PositionSnapshot?
    let height: CGFloat
    /// While prices are Stale the path stops and turns grey. The chips still work.
    var stale = false
    /// The price under the finger, for the big price above the chart; nil when the reading ends.
    var read: (PricePoint?) -> Void = { _ in }

    @State private var range = ChartRange.oneHour
    @State private var readingTime: Date?
    @State private var release: Task<Void, Never>?

    var body: some View {
        let points = history.drawn(in: range, now: Date())
        let lines = references(points)
        let reading = readingTime.flatMap { PriceHistory.index(nearest: $0, in: points) }
        VStack(spacing: Spacing.s12) {
            PriceChart(points: points, references: lines, reading: reading, range: range, stale: stale)
                .frame(height: height)
                .contentShape(Rectangle())
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
                .gesture(
                    ChartScrub(
                        moved: { move(to: $0, points: points) },
                        ended: { finish() })
                )
                .onTapGesture { location in
                    move(to: location.x, points: points)
                    finish(after: .seconds(2.5))
                }
                .sensoryFeedback(trigger: reading) { _, new in new == nil ? nil : .selection }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary(points, lines))
                .accessibilityIdentifier("chart")
                .accessibilityAdjustableAction { step($0, from: reading, points: points) }
                .accessibilityValue(reading.map { spoken(points[$0]) } ?? "")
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
        .onDisappear { finish() }
    }

    @State private var width: CGFloat = 0

    // MARK: Reading

    private func move(to x: CGFloat, points: [PricePoint]) {
        guard let first = points.first, let last = points.last, width > PriceChart.endInset else { return }
        let share = min(max(x / (width - PriceChart.endInset), 0), 1)
        let time = first.time.addingTimeInterval(last.time.timeIntervalSince(first.time) * Double(share))
        guard let index = PriceHistory.index(nearest: time, in: points) else { return }
        show(points[index])
    }

    private func show(_ point: PricePoint) {
        release?.cancel()
        readingTime = point.time
        read(point)
    }

    private func finish(after delay: Duration? = nil) {
        release?.cancel()
        guard let delay else {
            readingTime = nil
            read(nil)
            return
        }
        release = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            readingTime = nil
            read(nil)
        }
    }

    /// VoiceOver reads the points one by one, from the latest back.
    private func step(_ direction: AccessibilityAdjustmentDirection, from index: Int?, points: [PricePoint]) {
        guard !points.isEmpty else { return }
        let current = index ?? points.count - 1
        let next = direction == .increment ? current + 1 : current - 1
        guard points.indices.contains(next) else { return }
        show(points[next])
        finish(after: .seconds(10))
    }

    private func spoken(_ point: PricePoint) -> String {
        "\(point.priceText) at \(PriceChart.time(point.time, in: range))"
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
                finish()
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
                    .overlay(Capsule().strokeBorder(selected ? Color.borderGlass : Color.clear, lineWidth: 1))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("chart.range.\(option.rawValue)")
        }
    }
}

extension PricePoint {
    var priceText: String { NumberFormat.price(Decimal(string: String(format: "%.8f", price)) ?? 0) }
}

/// The price line in the brand teal with a soft fill, ending on a dot at the mark. Grey while prices are Stale. While
/// a point is read, what came after it dims.
struct PriceChart: View {
    let points: [PricePoint]
    /// Position only: entry and liquidation. Without it the chart keeps its own fit.
    var references: ChartReferences?
    /// The index of the point under the finger.
    var reading: Int?
    var range = ChartRange.oneHour
    var stale = false

    /// The line ends this far from the right edge, so its dot is whole and centred on it.
    static let endInset: CGFloat = 3
    private static let dimmed = 0.3

    var body: some View {
        let domain = priceDomain
        GeometryReader { proxy in
            let line = plotted(in: proxy.size, domain: domain)
            let split = min(reading ?? line.count - 1, line.count - 1)
            ZStack(alignment: .topLeading) {
                if let last = line.last {
                    series(Array(line[...split]), height: proxy.size.height)
                    if split < line.count - 1 {
                        series(Array(line[split...]), height: proxy.size.height).opacity(Self.dimmed)
                    }
                    if let references {
                        ChartReferenceLayer(references: references, reading: reading != nil) {
                            y($0, domain: domain, height: proxy.size.height)
                        }
                    }
                    Circle()
                        .fill(Color.textPrimary)
                        .frame(width: 6, height: 6)
                        .opacity(reading == nil ? 1 : Self.dimmed)
                        .position(last)
                    if reading != nil, points.indices.contains(split) {
                        cursor(at: line[split], point: points[split], size: proxy.size)
                    }
                }
            }
        }
        // A new range or a new mark redraws at once.
        .transaction { $0.animation = nil }
    }

    private func series(_ line: [CGPoint], height: CGFloat) -> some View {
        let color = stale ? Color.textSecondary : Color.brandAccent
        let area = references != nil || stale ? 0.16 : 0.42
        return ZStack {
            Path { path in
                guard let first = line.first, let last = line.last else { return }
                path.addLines(line)
                path.addLine(to: CGPoint(x: last.x, y: height))
                path.addLine(to: CGPoint(x: first.x, y: height))
                path.closeSubpath()
            }
            .fill(
                // Over the whole plot, so both sides of a reading share one fade.
                LinearGradient(
                    colors: [color.opacity(area), color.opacity(0)],
                    startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 1)))
            Path { $0.addLines(line) }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
    }

    /// The line under the finger, its point and its label: the time on a market, whose big price shows the price, and
    /// price and time on a position.
    private func cursor(at spot: CGPoint, point: PricePoint, size: CGSize) -> some View {
        let time = Self.time(point.time, in: range)
        let onLeft = spot.x > size.width / 2
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.textMuted).frame(width: 1, height: size.height).offset(x: spot.x - 0.5)
            Circle()
                .fill(Color.textPrimary)
                .frame(width: 10, height: 10)
                .background(Circle().fill(Color.bgCanvas).padding(-2))
                .position(spot)
            Text(references == nil ? time : "\(point.priceText) \u{00B7} \(time)")
                .textStyle(.wideCaption)
                .monospacedDigit()
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Spacing.s4)
                .background(Color.bgCanvas.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .frame(
                    width: max(0, onLeft ? spot.x - Spacing.s8 : size.width - spot.x - Spacing.s8),
                    alignment: onLeft ? .trailing : .leading
                )
                .offset(x: onLeft ? 0 : spot.x + Spacing.s8)
        }
        .accessibilityHidden(true)
    }

    /// `04:46`, with seconds when the range is a minute.
    static func time(_ date: Date, in range: ChartRange) -> String {
        let clock = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        let format = range == .oneMinute ? clock.second(.twoDigits) : clock
        return date.formatted(format.locale(Locale(identifier: "en_GB")))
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
        let inset: CGFloat = references == nil ? 6 : 0
        return inset + (height - 2 * inset) * CGFloat(1 - (price - domain.low) / (domain.high - domain.low))
    }

    private func plotted(in size: CGSize, domain: (low: Double, high: Double)) -> [CGPoint] {
        guard points.count > 1, let first = points.first, let last = points.last else { return [] }
        let time = max(last.time.timeIntervalSince(first.time), 1)
        let width = max(0, size.width - Self.endInset)
        return points.map { point in
            CGPoint(
                x: width * CGFloat(point.time.timeIntervalSince(first.time) / time),
                y: y(point.price, domain: domain, height: size.height))
        }
    }
}
