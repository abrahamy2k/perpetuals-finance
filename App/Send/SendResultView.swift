import SwiftUI
import TradingCore

/// How a send ended: sent, not sent, or with no answer yet, with the truth rules of flows.md §6. Only one that is
/// known not to have happened offers another try, and one with no answer leads to Wallet, where it is followed.
struct SendResultView: View {
    let outcome: SendOutcome
    let quote: SendQuote
    /// The account's balance now, after the send.
    let available: Decimal
    let done: () -> Void
    let retry: () -> Void
    let viewWallet: () -> Void

    var body: some View {
        EndingView(words: outcome.words(quote, available: available), done: leave, primary: again)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("send.result.\(outcome.rawValue)")
    }

    private var leave: EndingAction {
        outcome == .unknown
            ? EndingAction(title: "View wallet", identifier: "send.viewWallet", action: viewWallet)
            : EndingAction(title: "Done", identifier: "send.done", action: done)
    }

    private var again: EndingAction? {
        outcome.canRetry ? EndingAction(title: "Try again", identifier: "send.retry", action: retry) : nil
    }
}
