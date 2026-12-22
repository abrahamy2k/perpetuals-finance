import DesignSystem
import SwiftUI
import TradingCore

/// Result / Send (Figma 1671:13349): Sent, Not sent, Rejected, Unknown, with the truth rules of
/// flows.md §6. Only Sent shows the new available figure; only Not sent and Rejected offer Try again.
struct SendResultView: View {
    let outcome: SendOutcome
    let quote: SendQuote
    /// The account's balance now, after the send.
    let available: Decimal
    let done: () -> Void
    let primary: () -> Void

    private var symbol: String {
        switch outcome {
        case .sent: "checkmark"
        case .notSent: "wifi.slash"
        case .rejected: "exclamationmark"
        case .unknown: "clock"
        }
    }

    private var primaryTitle: String {
        switch outcome {
        case .sent: "View in activity"
        case .notSent, .rejected: "Try again"
        case .unknown: "View wallet"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Spacing.s16) {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(outcome == .sent ? Color.brandAccentSoft : Color.iconPrimary)
                        .frame(width: 56, height: 56)
                        .background(Color.surfaceTintStrongOpaque, in: Circle())
                        .accessibilityHidden(true)

                    VStack(spacing: Spacing.s8) {
                        // A sent amount is the display figure (flows.md §8).
                        Text(outcome.title(amount: quote.amount))
                            .textStyle(outcome == .sent ? .wideBalance : .wideCardTitle)
                            .lineLimit(2)
                            .minimumScaleFactor(0.5)
                            .foregroundStyle(Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if let body = outcome.body {
                            Text(body)
                                .textStyle(.wideLabel)
                                .foregroundStyle(Color.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.center)

                    if outcome == .sent {
                        VStack(spacing: Spacing.s4) {
                            Text("Available")
                                .textStyle(.wideCaption)
                                .foregroundStyle(Color.textSecondary)
                            Text(NumberFormat.dollars(available))
                                .textStyle(.wideBalance)
                                .foregroundStyle(Color.textPrimary)
                                .minimumScaleFactor(0.5)
                                .lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                        .padding(.bottom, Spacing.s16)

                        VStack(spacing: Spacing.s16) {
                            FigureRow(label: "To", value: quote.address.short)
                            FigureRow(label: "Network", value: SendRules.network)
                            FigureRow(label: "Network fee", value: NumberFormat.dollars(quote.fee))
                            FigureRow(label: "Total", value: NumberFormat.dollars(quote.total))
                        }
                    }
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s48)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) { buttons }
                VStack(spacing: Spacing.s12) { buttons }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.bottom, Spacing.s8)
        }
        .background(Color.bgCanvas.ignoresSafeArea())
        .accessibilityIdentifier("send.result.\(outcome.rawValue)")
    }

    @ViewBuilder private var buttons: some View {
        Button("Done", action: Haptics.acting(done))
            .buttonStyle(SecondaryButtonStyle())
            .frame(maxWidth: 140)
        Button(primaryTitle, action: primary)
            .buttonStyle(PrimaryButtonStyle())
    }
}
