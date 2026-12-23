import Charts
import DesignSystem
import SwiftUI
import TradingCore

/// A demo 24 hour price line, replayed from a fixed seed so every recording shows the same day.
struct PriceChart: View {
    let market: Market

    private var points: [(index: Int, price: Double)] {
        let end = NSDecimalNumber(decimal: market.price).doubleValue
        let change = NSDecimalNumber(decimal: market.change24h).doubleValue
        let start = end / (1 + change)
        var seed = market.symbol.unicodeScalars.reduce(UInt64(17)) { $0 &* 31 &+ UInt64($1.value) }
        var values: [Double] = []
        for step in 0..<48 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let noise = (Double(seed >> 33) / Double(UInt32.max) - 0.5) * 0.012
            let trend = start + (end - start) * Double(step) / 47
            values.append(step == 47 ? end : trend * (1 + noise))
        }
        return values.enumerated().map { (index: $0.offset, price: $0.element) }
    }

    private var tint: Color { market.change24h < 0 ? .textLoss : .textGain }

    private var fade: LinearGradient {
        LinearGradient(colors: [tint.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        Chart(points, id: \.index) { point in
            LineMark(x: .value("Time", point.index), y: .value("Price", point.price))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
            AreaMark(x: .value("Time", point.index), y: .value("Price", point.price))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(fade)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 200)
        .accessibilityLabel("Price over the last 24 hours, demo data")
    }
}
