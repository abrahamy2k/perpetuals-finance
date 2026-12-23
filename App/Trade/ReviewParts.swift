import DesignSystem
import SwiftUI
import TradingCore

/// What is being opened, and the margin that goes in.
struct ReviewHeader: View {
    let ticker: String
    let preview: OrderPreview

    var body: some View {
        HStack {
            HStack(spacing: Spacing.s12) {
                CoinMark(ticker: ticker, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(preview.marketSymbol).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                    Text(preview.direction == .long ? "Long" : "Short")
                        .textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                }
            }
            Spacer()
            Text(NumberFormat.wholeOrCents(preview.margin))
                .textStyle(.wideBalance)
                .foregroundStyle(Color.textPrimary)
        }
        .accessibilityElement(children: .combine)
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

/// The distance on an opaque card above the rows: figure, state word, meter and liquidation price.
struct ReviewDistanceCard: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: LeverageReading

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: Spacing.s8) {
                    if reading.state == .danger {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    }
                    Text(reading.stateWord).textStyle(.bodyStrong)
                }
                .foregroundStyle(reading.state == .danger ? dangerColor : Color.textPrimary)
                Spacer(minLength: Spacing.s8)
                DistanceFigure(text: reading.distanceText, state: reading.state)
                Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
            DistanceMeter(reading: reading).frame(height: 12)
            Text(reading.liquidationText).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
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
    let id = UUID()
}
