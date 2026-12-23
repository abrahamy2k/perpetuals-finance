import DesignSystem
import SwiftUI
import TradingCore

/// The market, the side and the margin of an order, at the head of Review.
struct ReviewHeader: View {
    let preview: OrderPreview
    let ticker: String

    var body: some View {
        let amount = Text(NumberFormat.wholeOrCents(preview.margin))
            .textStyle(.wideBalance)
            .foregroundStyle(Color.textPrimary)
            .amountLine()
        return ViewThatFits(in: .horizontal) {
            HStack {
                marketAndSide
                Spacer()
                amount
            }
            VStack(alignment: .leading, spacing: Spacing.s4) {
                marketAndSide
                amount
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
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

/// The distance on an opaque card above the rows: figure, state word, meter and liquidation price.
struct ReviewDistanceCard: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: LeverageReading

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            if typeSize.isAccessibilitySize {
                // The Full meter as a stack: the figure, its words, then the state.
                DistanceLine(text: reading.distanceText, state: reading.state)
                stateLabel
            } else {
                HStack(alignment: .firstTextBaseline) {
                    stateLabel
                    Spacer(minLength: Spacing.s8)
                    DistanceLine(text: reading.distanceText, state: reading.state)
                }
            }
            DistanceMeter(reading: reading).frame(height: 12)
            if let liquidation = reading.liquidationText {
                Text(liquidation).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
            }
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.card")
    }

    private var stateLabel: some View {
        HStack(spacing: Spacing.s8) {
            if reading.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
            }
            Text(reading.stateWord).textStyle(.bodyStrong)
        }
        .foregroundStyle(reading.state == .danger ? dangerColor : Color.textPrimary)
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
