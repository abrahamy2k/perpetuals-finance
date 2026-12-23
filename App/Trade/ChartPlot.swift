import DesignSystem
import SwiftUI
import TradingCore

extension PricePoint {
    var priceText: String { NumberFormat.price(amount) }
}

/// The price line in the brand teal with a soft fill, ending on a dot at the mark. Grey while prices are Stale. While
/// a point is read, what came after it dims.
struct PriceChart: View {
    let points: [PricePoint]
    /// Position only: entry and liquidation. Without it the chart keeps its own fit.
    var references: ChartReferences?
    /// The point under the finger, or the last one read while its line fades.
    var reading: ChartReading?
    var isReading = false
    var range = ChartRange.oneHour
    var stale = false

    /// The line ends this far from the right edge, so its dot is whole and centred on it.
    static let endInset: CGFloat = 3
    private static let dimmed = 0.3

    var body: some View {
        let domain = priceDomain
        GeometryReader { proxy in
            let line = plotted(in: proxy.size, domain: domain)
            let spot = reading.map { place($0.point, in: proxy.size, domain: domain) }
            ZStack(alignment: .topLeading) {
                if let last = line.last {
                    series(line, height: proxy.size.height)
                        .mask(alignment: .leading) { fadeAfter(spot?.x ?? proxy.size.width) }
                    if let references {
                        ChartReferenceLayer(references: references, reading: isReading) {
                            y($0, domain: domain, height: proxy.size.height)
                        }
                    }
                    Circle()
                        .fill(Color.textPrimary)
                        .frame(width: 6, height: 6)
                        .opacity(isReading ? Self.dimmed : 1)
                        .animation(fade, value: isReading)
                        .position(last)
                    if let reading, let spot {
                        ChartCursor(
                            spot: spot, plot: proxy.size,
                            text: label(reading.point),
                            clearsPoint: references != nil
                        )
                        .opacity(isReading ? 1 : 0)
                        .animation(fade, value: isReading)
                    }
                }
            }
        }
        // A new range or a new mark redraws at once.
        .transaction { $0.animation = nil }
    }

    private func label(_ point: PricePoint) -> String {
        let time = ChartClock(point.time, in: range).text
        return references == nil ? time : "\(point.priceText) \u{00B7} \(time)"
    }

    private var fade: Animation { .easeOut(duration: isReading ? 0.12 : 0.18) }

    /// What came after the point dims.
    private func fadeAfter(_ x: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.black.frame(width: max(0, x))
            Color.black.opacity(isReading ? Self.dimmed : 1).animation(fade, value: isReading)
        }
        // Room for the line's own width at the top and bottom.
        .padding(.vertical, -2)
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
        points.count > 1 ? points.map { place($0, in: size, domain: domain) } : []
    }

    private func place(_ point: PricePoint, in size: CGSize, domain: (low: Double, high: Double)) -> CGPoint {
        guard let first = points.first, let last = points.last else { return .zero }
        let time = max(last.time.timeIntervalSince(first.time), 1)
        let share = min(max(point.time.timeIntervalSince(first.time) / time, 0), 1)
        return CGPoint(
            x: max(0, size.width - Self.endInset) * CGFloat(share),
            y: y(point.price, domain: domain, height: size.height))
    }
}
