import DesignSystem
import SwiftUI
import TradingCore

/// What is being opened, and the margin that goes in.
struct ReviewHeader: View {
    let ticker: String
    let preview: OrderPreview

    var body: some View {
        // The margin goes under the market when the two do not fit whole on one line.
        ViewThatFits(in: .horizontal) {
            HStack {
                name
                Spacer()
                margin
            }
            VStack(alignment: .leading, spacing: Spacing.s8) {
                name
                margin
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: ticker, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(preview.marketSymbol).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                Text(preview.direction == .long ? "Long" : "Short")
                    .textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
            }
        }
    }

    private var margin: some View {
        Text(NumberFormat.wholeOrCents(preview.margin))
            .textStyle(.wideBalance)
            .foregroundStyle(Color.textPrimary)
            .accessibilityLabel("Margin \(NumberFormat.wholeOrCents(preview.margin))")
    }
}

struct AutoCloseRows: View {
    let autoClose: AutoClose

    var body: some View {
        if !autoClose.isEmpty {
            VStack(spacing: Spacing.s12) {
                if let price = autoClose.takeProfit {
                    FigureRow(label: "Take profit", value: NumberFormat.price(price))
                }
                if let price = autoClose.stopLoss {
                    FigureRow(label: "Stop loss", value: NumberFormat.price(price))
                }
            }
        }
    }
}

/// The distance on an opaque card above the rows.
struct ReviewDistanceCard: View {
    let reading: LeverageReading
    /// The market's move over a day, shown while no warning applies.
    var dayMove: String?

    var body: some View {
        DistanceSheetCard(reading: PositionReading(leverage: reading, dayMove: dayMove))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("review.card")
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

struct ReviewItem: Identifiable {
    let preview: OrderPreview
    let id = UUID()
}

struct OutcomeItem: Identifiable {
    let outcome: OrderOutcome
    /// The position or the order it made.
    let id: String
}
