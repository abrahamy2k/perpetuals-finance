import DesignSystem
import SwiftUI
import TradingCore

/// Open positions, each with its distance to liquidation and risk state.
struct PositionsView: View {
    @Environment(Portfolio.self) private var portfolio

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s12) {
                Text("Positions")
                    .textStyle(.titleScreen)
                    .foregroundStyle(Color.textPrimary)
                if portfolio.snapshots.isEmpty && portfolio.openOrders.isEmpty {
                    ContentUnavailableView(
                        "No open positions",
                        systemImage: "chart.line.uptrend.xyaxis",
                        description: Text("Positions you open show up here, with their distance to liquidation.")
                    )
                    .padding(.top, Spacing.s48)
                }
                ForEach(portfolio.openOrders) { order in
                    OpenOrderCard(order: order.preview) { portfolio.cancel(order) }
                }
                ForEach(portfolio.snapshots, id: \.position.id) { snapshot in
                    NavigationLink(value: snapshot.position) {
                        PositionCard(snapshot: snapshot)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s24)
        }
        .scrollIndicators(.hidden)
    }
}

/// One open position: market, side and leverage, result, and the distance meter.
struct PositionCard: View {
    let snapshot: PositionSnapshot

    private var ticker: String { String(snapshot.position.marketSymbol.prefix { $0 != "-" }) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            HStack(spacing: Spacing.s12) {
                CoinMark(ticker: ticker, size: 32)
                VStack(alignment: .leading, spacing: Spacing.s2) {
                    Text(snapshot.position.marketSymbol).textStyle(.labelTicker)
                    Text(sideLine)
                        .textStyle(.captionDefault)
                        .foregroundStyle(Color.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Spacing.s2) {
                    Text(NumberFormat.signedDollars(snapshot.unrealisedPnL))
                        .textStyle(.numericDefault)
                        .foregroundStyle(snapshot.unrealisedPnL < 0 ? Color.textLoss : Color.textGain)
                    Text(NumberFormat.signedPercent(snapshot.returnOnMargin))
                        .textStyle(.captionDefault)
                        .foregroundStyle(Color.textSecondary)
                }
            }
            DistanceMeter(snapshot: snapshot)
        }
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s16)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.xl))
        .accessibilityElement(children: .combine)
    }

    private var sideLine: String {
        let side = snapshot.position.direction == .long ? "Long" : "Short"
        return "\(side) · \(NumberFormat.leverage(snapshot.position.leverage))"
    }
}

/// The distance to liquidation as a line: 0 to 20% of the mark price fills the track.
struct DistanceMeter: View {
    let snapshot: PositionSnapshot

    private var state: RiskState { snapshot.assessment.state }

    private var fill: Double {
        let value = NSDecimalNumber(decimal: snapshot.risk.distanceToLiquidation / Decimal.exact("0.2")).doubleValue
        return min(max(value, 0.02), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack {
                Text("Liquidation \(NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)) away")
                Spacer()
                Text(state.label).foregroundStyle(state.tint)
            }
            .textStyle(.captionDefault)
            .foregroundStyle(Color.textSecondary)
            GeometryReader { proxy in
                Capsule()
                    .fill(Color.surfaceGlass)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(state.tint)
                            .frame(width: proxy.size.width * fill)
                    }
            }
            .frame(height: 4)
            .animation(.smooth, value: fill)
            HStack {
                Text("0%")
                Spacer()
                Text("20%+")
            }
            .textStyle(.captionDefault)
            .foregroundStyle(Color.textMuted)
            .accessibilityHidden(true)
        }
    }
}

/// A limit order waiting for its price, with a way to cancel it.
struct OpenOrderCard: View {
    let order: OrderPreview
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s12) {
            if let market = DemoData.market(order.marketSymbol) {
                CoinMark(ticker: market.baseAsset, size: 32)
            }
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(order.marketSymbol).textStyle(.labelTicker)
                Text(line)
                    .textStyle(.captionDefault)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer()
            Button("Cancel", action: onCancel)
                .textStyle(.labelChip)
                .buttonStyle(.glass)
        }
        .foregroundStyle(Color.textPrimary)
        .padding(Spacing.s16)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.xl))
    }

    private var line: String {
        let side = order.direction == .long ? "Long" : "Short"
        return "\(side) limit at \(NumberFormat.price(order.entryPrice)) · \(NumberFormat.leverage(order.leverage))"
    }
}
