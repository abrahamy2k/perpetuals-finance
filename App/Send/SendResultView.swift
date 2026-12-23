import SwiftUI
import TradingCore

/// How a send ended: Sent, Not sent or No answer. Only one that is known not to have happened offers Try again, and one
/// with no answer goes on in Wallet.
struct SendResultView: View {
    let outcome: SendOutcome
    let quote: SendQuote
    /// The account's balance now, after the send.
    let available: Decimal
    let done: () -> Void
    let primary: () -> Void

    var body: some View {
        EndingScreen(
            ending: Ending(outcome, quote, available: available),
            done: outcome == .unknown
                ? EndingButton(title: "View wallet", identifier: "send.viewWallet", action: primary)
                : EndingButton(title: "Done", identifier: "send.done", action: done),
            primary: outcome.canRetry
                ? EndingButton(title: "Try again", identifier: "send.tryAgain", action: primary) : nil
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("send.result.\(outcome.rawValue)")
    }
}
