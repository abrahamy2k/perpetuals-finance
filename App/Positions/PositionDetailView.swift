import DesignSystem
import SwiftUI
import TradingCore

/// One open position: result, distance to liquidation, the figures behind it, and close.
struct PositionDetailView: View {
    let position: Position
    @State private var isClosing = false
    @State private var isClosed = false
    @Environment(Portfolio.self) private var portfolio
    @Environment(\.dismiss) private var dismiss

    private var snapshot: PositionSnapshot? {
        DemoData.market(position.marketSymbol).map { position.snapshot(markPrice: $0.price, rules: DemoData.rules) }
    }

    var body: some View {
        ScrollView {
            if let snapshot {
                VStack(spacing: Spacing.s24) {
                    result(snapshot)
                    DistanceMeter(snapshot: snapshot)
                        .padding(Spacing.s16)
                        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
                    figures(snapshot)
                    closeButton
                }
                .padding(Spacing.s16)
            }
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: Spacing.s8) {
                    CoinMark(ticker: ticker, size: 24)
                    Text(ticker).textStyle(.labelTicker)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: isClosed)
    }

    private var ticker: String { String(position.marketSymbol.prefix { $0 != "-" }) }

    private func result(_ snapshot: PositionSnapshot) -> some View {
        VStack(spacing: Spacing.s4) {
            Text("\(position.direction == .long ? "Long" : "Short") · \(NumberFormat.leverage(position.leverage))")
                .textStyle(.captionDefault)
                .foregroundStyle(Color.textSecondary)
            Text(NumberFormat.signedDollars(snapshot.unrealisedPnL))
                .textStyle(.displayAmount)
                .foregroundStyle(snapshot.unrealisedPnL < 0 ? Color.textLoss : Color.textGain)
                .contentTransition(.numericText())
            Text(NumberFormat.signedPercent(snapshot.returnOnMargin) + " on margin")
                .textStyle(.captionDefault)
                .foregroundStyle(Color.textSecondary)
        }
        .padding(.top, Spacing.s16)
    }

    private func figures(_ snapshot: PositionSnapshot) -> some View {
        VStack(spacing: 0) {
            line("Liquidation", NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction))
            line("Mark price", NumberFormat.price(snapshot.markPrice))
            line("Entry price", NumberFormat.price(position.entryPrice))
            line("Margin", NumberFormat.dollars(position.margin))
            line("Size", NumberFormat.dollars(position.size))
            line("Take profit", position.autoClose.takeProfit.map { NumberFormat.price($0) } ?? "Not set")
            line("Stop loss", position.autoClose.stopLoss.map { NumberFormat.price($0) } ?? "Not set")
        }
        .padding(.horizontal, Spacing.s16)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
    }

    private var closeButton: some View {
        Button {
            isClosing = true
        } label: {
            Text(isClosed ? "Closed" : "Close position")
                .textStyle(.bodyStrong)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.glass)
        .disabled(isClosed)
        .confirmationDialog("Close \(position.marketSymbol)?", isPresented: $isClosing, titleVisibility: .visible) {
            Button("Close position", role: .destructive) {
                isClosed = true
                portfolio.close(position)
                dismiss()
            }
        } message: {
            if let snapshot {
                let estimate = snapshot.closeEstimate(share: 1, rules: DemoData.rules)
                Text("You get back about \(NumberFormat.dollars(estimate.returnedToAvailable)) after fees.")
            }
        }
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(value).foregroundStyle(Color.textPrimary)
        }
        .textStyle(.bodyDefault)
        .frame(minHeight: 40)
    }
}
