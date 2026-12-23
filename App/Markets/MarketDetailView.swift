import DesignSystem
import SwiftUI
import TradingCore

/// One market: price, change, the leverage it allows, and Long or Short into the ticket.
struct MarketDetailView: View {
    let market: Market
    @State private var trade: TradeSelection?

    var body: some View {
        VStack(spacing: Spacing.s24) {
            VStack(spacing: Spacing.s4) {
                Text(market.name)
                    .textStyle(.bodyDefault)
                    .foregroundStyle(Color.textSecondary)
                Text(NumberFormat.price(market.price))
                    .textStyle(.displayPrice)
                    .foregroundStyle(Color.textPrimary)
                Text(NumberFormat.signedPercent(market.change24h) + " today")
                    .textStyle(.captionDefault)
                    .foregroundStyle(market.change24h < 0 ? Color.textLoss : Color.textGain)
            }
            .padding(.top, Spacing.s24)
            PriceChart(market: market)
            stats
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: Spacing.s12) {
                HStack(spacing: Spacing.s12) {
                    sideButton("Short", direction: .short, tint: .fillShort)
                    sideButton("Long", direction: .long, tint: .fillLong)
                }
            }
        }
        .padding(Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .background(AppBackground())
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: Spacing.s8) {
                    CoinMark(ticker: market.baseAsset, size: 24)
                    Text(market.baseAsset).textStyle(.labelTicker)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $trade) { selection in
            TicketView(market: selection.market, direction: selection.direction)
        }
    }

    private var stats: some View {
        let distance = DemoData.rules.moveToLiquidation(leverage: market.maxLeverage)
        return VStack(spacing: 0) {
            stat("Minimum margin", NumberFormat.dollars(DemoData.rules.minimumMargin))
            stat("Max leverage", NumberFormat.leverage(market.maxLeverage))
            stat("Liquidation at max", "\(NumberFormat.riskPercent(distance)) away")
        }
        .padding(.horizontal, Spacing.s16)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
    }

    private func stat(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(value).foregroundStyle(Color.textPrimary)
        }
        .textStyle(.bodyDefault)
        .frame(minHeight: 40)
    }

    private func sideButton(_ title: String, direction: Direction, tint: Color) -> some View {
        Button {
            trade = TradeSelection(market: market, direction: direction)
        } label: {
            Text(title)
                .textStyle(.bodyStrong)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.glassProminent)
        .tint(tint)
    }
}
