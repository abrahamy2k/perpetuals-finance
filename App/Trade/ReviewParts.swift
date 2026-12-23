import DesignSystem
import SwiftUI
import TradingCore

/// The market, the side and the margin of an order, at the head of Review.
struct ReviewHeader: View {
    let preview: OrderPreview
    let ticker: String

    /// The amount gives up size and never digits. Beside the coin it stops at 28; past that it takes its own line.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(44, 52)
            row(40, 48)
            row(36, 44)
            row(32, 40)
            row(28, 36)
            VStack(alignment: .leading, spacing: Spacing.s8) {
                marketAndSide
                amount(28, 36).amountLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ size: CGFloat, _ lineHeight: CGFloat) -> some View {
        HStack(spacing: Spacing.s12) {
            marketAndSide.fixedSize()
            Spacer(minLength: 0)
            amount(size, lineHeight).lineLimit(1).fixedSize()
        }
    }

    private func amount(_ size: CGFloat, _ lineHeight: CGFloat) -> some View {
        Text(NumberFormat.wholeOrCents(preview.margin))
            .textStyle(TextStyleToken.wideBalance.resized(to: size, lineHeight: lineHeight))
            .foregroundStyle(Color.textPrimary)
    }

    private var marketAndSide: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: ticker, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(preview.marketSymbol).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                Text(preview.direction == .long ? "Long" : "Short").textStyle(.wideTicker).foregroundStyle(
                    Color.textPrimary)
            }
        }
    }
}

/// The take profit and stop loss an order carries, if any.
struct ReviewAutoCloseRows: View {
    let autoClose: AutoClose

    var body: some View {
        if !autoClose.isEmpty {
            VStack(spacing: Spacing.s12) {
                if let tp = autoClose.takeProfit {
                    FigureRow(label: "Take profit", value: NumberFormat.price(tp))
                }
                if let sl = autoClose.stopLoss {
                    FigureRow(label: "Stop loss", value: NumberFormat.price(sl))
                }
            }
        }
    }
}

/// A scroll view at accessibility sizes, plain content otherwise, so a fitted sheet can measure it.
struct ScrollIfNeeded<Content: View>: View {
    let enabled: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if enabled {
            ScrollView { content }.scrollBounceBehavior(.basedOnSize)
        } else {
            content
        }
    }
}
