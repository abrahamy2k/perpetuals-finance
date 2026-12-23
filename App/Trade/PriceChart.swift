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
    /// While prices are Stale the path stops and turns grey. The chips still work.
    var stale = false
    /// The point under the finger, for the big price above the chart; nil when the reading ends.
    var read: (ChartReading?) -> Void = { _ in }

    @State private var range = ChartRange.oneHour
    /// What was drawn when the reading began, kept until it ends so no point slides under the finger.
    @State private var held: Series?
    /// Stays after a reading ends, so its line fades where it stood.
    @State private var last: ChartReading?
    @State private var release: Task<Void, Never>?

    private struct Series {
        let points: [PricePoint]
        let references: ChartReferences?
    }

    private static let height: CGFloat = 168

    var body: some View {
        let live = history.drawn(in: range, now: Date())
        let series = held ?? Series(points: live, references: references(live))
        let reading = held == nil ? nil : last
        // The words of a liquidation under the plot take their own line.
        let edgeBelow = series.references?.scale.edgeLabel != nil && snapshot?.position.direction == .long
        VStack(spacing: edgeBelow ? Spacing.s24 + Spacing.s4 : Spacing.s12) {
            PriceChart(
                points: series.points, references: series.references, reading: last, isReading: held != nil,
                range: range, stale: stale
            )
            .frame(height: Self.height)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .gesture(ChartScrub(moved: { move(to: $0, series: series) }, ended: { finish() }))
            .onTapGesture { location in
                move(to: location.x, series: series)
                finish(after: .seconds(2.5))
            }
            .sensoryFeedback(trigger: reading?.index) { _, new in new == nil ? nil : .selection }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary(series.points, series.references))
            .accessibilityIdentifier("chart")
            .accessibilityAdjustableAction { step($0, from: reading?.index, series: series) }
            .accessibilityValue(reading.map(spoken) ?? "")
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

    private func move(to x: CGFloat, series: Series) {
        guard let first = series.points.first, let last = series.points.last, width > PriceChart.endInset else {
            return
        }
        let share = min(max(x / (width - PriceChart.endInset), 0), 1)
        let time = first.time.addingTimeInterval(last.time.timeIntervalSince(first.time) * Double(share))
        guard let index = PriceHistory.index(nearest: time, in: series.points) else { return }
        show(index, series: series)
    }

    private func show(_ index: Int, series: Series) {
        release?.cancel()
        guard let reading = ChartReading(index: index, in: series.points) else { return }
        if held == nil { held = series }
        last = reading
        read(reading)
    }

    private func finish(after delay: Duration? = nil) {
        release?.cancel()
        guard let delay else {
            held = nil
            read(nil)
            return
        }
        release = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            held = nil
            read(nil)
        }
    }

    /// VoiceOver reads the points one by one, from the latest back.
    private func step(_ direction: AccessibilityAdjustmentDirection, from index: Int?, series: Series) {
        guard !series.points.isEmpty else { return }
        let current = index ?? series.points.count - 1
        let next = direction == .increment ? current + 1 : current - 1
        guard series.points.indices.contains(next) else { return }
        show(next, series: series)
        finish(after: .seconds(10))
    }

    /// `$186.20 at 14:32`, `$186.20 yesterday at 18:05`.
    private func spoken(_ reading: ChartReading) -> String {
        let time = ChartClock(reading.point.time, in: range)
        return "\(reading.point.priceText)\(time.isYesterday ? " yesterday" : "") at \(time.clock)"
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
                last = nil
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
            .accessibilityLabel(option.spoken)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("chart.range.\(option.rawValue)")
        }
    }
}

/// The chart's place while its candles arrive, or once they did not: as tall as the chart and its ranges, so nothing
/// below moves when it comes.
struct ChartWait: View {
    let failed: Bool
    let retry: () -> Void

    var body: some View {
        VStack(spacing: Spacing.s4) {
            Text(failed ? "The chart could not load. Prices are still live." : "Loading the chart")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            if failed { TextLink(title: "Try again", identifier: "chart.retry", action: retry) }
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chart.wait")
    }
}
