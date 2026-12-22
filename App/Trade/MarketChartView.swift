import DesignSystem
import SwiftUI
import TradingCore

/// A market's or a position's chart in each of its states. The price above it keeps working in all of them.
struct MarketChartView: View {
    let symbol: String
    let chart: MarketChart
    var snapshot: PositionSnapshot?
    let height: CGFloat
    var stale = false
    var reader: ChartReader?
    let retry: () -> Void

    /// The chips under the plot, so nothing below moves when the chart arrives.
    private static let chipsHeight: CGFloat = 56

    var body: some View {
        switch chart.status {
        case .ready:
            if let history = chart.history {
                PriceChartSection(
                    symbol: symbol, history: history, snapshot: snapshot, height: height, stale: stale, reader: reader)
            }
        case .loading:
            Text("Loading the chart")
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: height + Self.chipsHeight)
                .accessibilityIdentifier("chart.loading")
        case .failed:
            VStack(spacing: Spacing.s12) {
                Text("The chart could not load." + (stale ? "" : " Prices are still live."))
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("chart.failed")
                TextLink(title: "Try again", identifier: "chart.retry", action: retry)
            }
            .frame(maxWidth: .infinity, minHeight: height + Self.chipsHeight)
        }
    }
}
