import Foundation

public enum OrderOutcome: Hashable, Sendable {
    case positionOpened(OrderPreview)
    case limitOrderPlaced(OrderPreview)
}

public enum OrderFlowState: Hashable, Sendable {
    case editing
    case reviewing(OrderPreview)
    /// The price moved while the user was reviewing. The new figures must be accepted first.
    case priceMoved(reviewed: OrderPreview, current: OrderPreview)
    case submitting(OrderPreview)
    case completed(OrderOutcome)
    /// Nothing was charged. The order can be sent again or edited.
    case failed(OrderPreview)
}

public enum OrderFlowEvent: Hashable, Sendable {
    case review(OrderPreview)
    /// A fresh preview computed from the latest price.
    case priceUpdated(OrderPreview)
    case acceptNewPrice
    case confirm
    case submissionSucceeded
    case submissionFailed
    case retry
    case edit
}

/// The path of an order from the ticket to its result. Events that do not apply
/// to the current state leave it unchanged.
public struct OrderFlow: Hashable, Sendable {
    /// Relative move of the entry price, as a fraction, that the review sheet tolerates
    /// before it asks the user to accept new figures.
    public let priceTolerance: Decimal

    public init(priceTolerance: Decimal = .exact("0.001")) {
        self.priceTolerance = priceTolerance
    }

    public func reduce(_ state: OrderFlowState, _ event: OrderFlowEvent) -> OrderFlowState {
        switch (state, event) {
        case (.editing, .review(let preview)):
            return .reviewing(preview)

        case (.reviewing(let reviewed), .priceUpdated(let current)):
            return hasMoved(from: reviewed, to: current) ? .priceMoved(reviewed: reviewed, current: current) : state

        case (.priceMoved(let reviewed, _), .priceUpdated(let current)):
            return hasMoved(from: reviewed, to: current)
                ? .priceMoved(reviewed: reviewed, current: current)
                : .reviewing(reviewed)

        case (.priceMoved(_, let current), .acceptNewPrice):
            return .reviewing(current)

        case (.reviewing(let preview), .confirm), (.failed(let preview), .retry):
            return .submitting(preview)

        case (.submitting(let preview), .submissionSucceeded):
            return .completed(outcome(for: preview))

        case (.submitting(let preview), .submissionFailed):
            return .failed(preview)

        case (.reviewing, .edit), (.priceMoved, .edit), (.failed, .edit):
            return .editing

        default:
            return state
        }
    }

    private func outcome(for preview: OrderPreview) -> OrderOutcome {
        switch preview.kind {
        case .market: return .positionOpened(preview)
        case .limit: return .limitOrderPlaced(preview)
        }
    }

    /// Limit orders open at their own price, so only market orders can move.
    private func hasMoved(from reviewed: OrderPreview, to current: OrderPreview) -> Bool {
        guard case .market = reviewed.kind, reviewed.entryPrice > 0 else { return false }
        let move = abs(current.entryPrice - reviewed.entryPrice) / reviewed.entryPrice
        return move > priceTolerance
    }
}
