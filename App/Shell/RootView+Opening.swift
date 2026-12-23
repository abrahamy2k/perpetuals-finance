import SwiftUI
import TradingCore

/// Where a position that has just opened is going, while it goes.
struct OpeningLanding: Equatable {
    let positionID: String
    let exit: OpenedExit
    /// Where Position detail's card holds the reading, once it is laid out.
    var target: CGRect?

    func isTravelling(to id: String) -> Bool { exit == .view && positionID == id }
    func isArriving(at id: String) -> Bool { exit == .done && positionID == id }
}

/// An order that has opened a position, which the account already holds and watches.
struct OpenedOrder: Equatable {
    let outcome: OrderOutcome
    let positionID: String
}

/// The result of an opening. It lies over the navigation, in the same view tree as the screens it leads to: a cover
/// would cut the reading off on its way.
extension RootView {
    func withOpening(_ content: some View) -> some View {
        content
            .accessibilityHidden(opened != nil)
            // The result's ground lets touches through: nothing under it may take one, nor a second tap on Done.
            .allowsHitTesting(opened == nil)
            .overlay {
                if let opened {
                    OpenedResultView(
                        outcome: opened.outcome, mayDraw: mayDraw, target: model.landing?.target,
                        ended: model.account.closed[opened.positionID],
                        leave: { leaveResult(opened, to: $0) }, finished: endResult)
                }
            }
    }

    /// The screen it goes to is put in place under the result, with no movement of its own.
    private func leaveResult(_ opened: OpenedOrder, to exit: OpenedExit) {
        let id = opened.positionID
        model.resultID = nil
        // One that has ended has no row to arrive at.
        if model.account.closed[id] == nil { model.landing = OpeningLanding(positionID: id, exit: exit) }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selection = .positions
            path = exit == .view ? [.position(id)] : []
        }
    }

    private func endResult() {
        opened = nil
        model.resultID = nil
        mayDraw = false
        model.landing = nil
    }
}
