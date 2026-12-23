import Foundation
import Observation
import TradingCore

/// What the finger is on. It is kept apart from the screens, so a move redraws the line, the label and the big price
/// and nothing else. The series is held from the first touch to the end, so no point slides under the finger.
@MainActor
@Observable
final class ChartReader {
    /// A tap keeps its point this long.
    static let tapHold = Duration.milliseconds(2_500)
    /// VoiceOver goes point by point, at its own pace.
    static let stepHold = Duration.seconds(10)

    private(set) var isOn = false
    /// It stays when the reading ends, so the line fades where it stood.
    private(set) var index: Int?
    private(set) var points: [PricePoint] = []
    private(set) var references: ChartReferences?
    private(set) var range = ChartRange.oneHour
    private(set) var lightTicks = 0
    private(set) var firmTicks = 0

    @ObservationIgnored private var hold: Task<Void, Never>?
    @ObservationIgnored private var ticks = ChartTicks()

    /// The point being read.
    var point: PricePoint? {
        guard let index, points.indices.contains(index) else { return nil }
        return points[index]
    }

    var timeText: String? { point.map { ChartTouch.timeText($0.time, now: Date(), range: range) } }

    /// The price at its time, only while it is being read.
    var past: PricePoint? { isOn ? point : nil }

    /// Follows the finger over the series the chart is showing.
    func move(to fraction: Double, over shown: ChartSeries) {
        begin(shown)
        show(ChartTouch.index(points, fraction: fraction))
    }

    func tap(at fraction: Double, over shown: ChartSeries) {
        move(to: fraction, over: shown)
        end(after: Self.tapHold)
    }

    func step(_ count: Int, over shown: ChartSeries) {
        begin(shown)
        show(min(points.count - 1, max(0, (index ?? points.count - 1) + count)))
        end(after: Self.stepHold)
    }

    func end() {
        hold?.cancel()
        isOn = false
    }

    private func begin(_ shown: ChartSeries) {
        hold?.cancel()
        guard !isOn, shown.points.count > 1 else { return }
        points = shown.points
        references = shown.references
        range = shown.range
        index = nil
        ticks = ChartTicks()
        isOn = true
    }

    private func show(_ new: Int) {
        guard isOn, new != index else { return }
        index = new
        switch ticks.tick(isExtreme: ChartTouch.isExtreme(points, at: new), at: Date()) {
        case .light?: lightTicks += 1
        case .firm?: firmTicks += 1
        case nil: break
        }
    }

    private func end(after time: Duration) {
        hold?.cancel()
        hold = Task { [weak self] in
            try? await Task.sleep(for: time)
            guard !Task.isCancelled else { return }
            self?.end()
        }
    }
}

/// What a chart is showing: its points, what they read against and their range.
struct ChartSeries {
    let points: [PricePoint]
    let references: ChartReferences?
    let range: ChartRange
}

/// Where a point is drawn, for the line and for the finger.
struct ChartPlotter {
    static let dot: CGFloat = 6

    let size: CGSize
    private let start: Date
    private let seconds: TimeInterval
    private let low: Double
    private let high: Double
    private let inset: CGFloat

    init(points: [PricePoint], references: ChartReferences?, in size: CGSize) {
        // The plot ends half a dot before the edge, so the last dot sits on the end of its line and is whole.
        self.size = CGSize(width: max(0, size.width - Self.dot / 2), height: size.height)
        start = points.first?.time ?? Date()
        seconds = max(1, points.last?.time.timeIntervalSince(points.first?.time ?? Date()) ?? 1)
        let prices = points.map(\.price)
        low = references?.domainLow ?? prices.min() ?? 0
        high = references?.domainHigh ?? prices.max() ?? 0
        // The line's own fit leaves room for the dot at the top and bottom.
        inset = references == nil ? Self.dot : 0
    }

    func y(_ price: Double) -> CGFloat {
        guard high > low else { return size.height / 2 }
        return inset + (size.height - 2 * inset) * CGFloat(1 - (price - low) / (high - low))
    }

    func place(_ point: PricePoint) -> CGPoint {
        CGPoint(x: size.width * CGFloat(point.time.timeIntervalSince(start) / seconds), y: y(point.price))
    }

    /// Where the dot is drawn for a place, so it is whole at the top and the bottom.
    func whole(_ place: CGPoint) -> CGPoint {
        let edge = Self.dot / 2
        return CGPoint(x: place.x, y: min(max(place.y, edge), size.height - edge))
    }
}
