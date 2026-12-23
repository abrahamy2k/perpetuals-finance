import SwiftUI
import TradingCore

/// A limit that has been placed. It has opened nothing, so it draws no meter, and Done goes to where it waits.
struct OrderResultView: View {
    let outcome: OrderOutcome
    let done: () -> Void

    var body: some View {
        EndingScreen(
            ending: Ending(placed: outcome.preview),
            done: EndingButton(title: "Done", identifier: "result.done", action: done))
    }
}
