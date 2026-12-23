import Foundation

public enum OrderOutcome: Hashable, Sendable {
    case positionOpened(OrderPreview)
    case limitOrderPlaced(OrderPreview)
    /// Found by the client order ID after no answer: shown with the real figures.
    case openedAfterDelay(OrderPreview)

    public var preview: OrderPreview {
        switch self {
        case .positionOpened(let preview), .limitOrderPlaced(let preview), .openedAfterDelay(let preview): preview
        }
    }

    /// A limit order waits in Orders, even when its answer came late.
    public var isLimit: Bool {
        if case .limit = preview.kind { return true }
        return false
    }
}

/// The path of an order: editing → reviewing → submitting → filled, rejected, not sent or unknown.
public enum OrderFlowState: Hashable, Sendable {
    case editing
    case reviewing(OrderPreview)
    /// The mark moved 0.50% or more, or the move changed the state. The new figures must be accepted first.
    case priceMoved(reviewed: OrderPreview, current: OrderPreview)
    /// Sent with a limit at the slippage tolerance from the accepted price.
    case submitting(OrderPreview, limitPrice: Decimal)
    case completed(OrderOutcome)
    /// The venue confirmed it refused. "Not placed. Nothing was charged." Try again is offered.
    case rejected(OrderPreview)
    /// The request never left the device. "Order not sent. Nothing was charged."
    case notSent(OrderPreview)
    /// No answer within 10 seconds. It may have opened: no Try again while positions are queried.
    case unknown(OrderPreview)
    /// Still unresolved after 60 seconds of queries. "Do not place it again until this clears."
    case stillChecking(OrderPreview)

    /// "Nothing was charged" is said only after a confirmed rejection or a request that never left.
    public var nothingCharged: Bool {
        switch self {
        case .rejected, .notSent: true
        default: false
        }
    }
}

public enum OrderFlowEvent: Hashable, Sendable {
    case review(OrderPreview)
    /// A fresh preview computed from the latest price.
    case priceUpdated(OrderPreview)
    case acceptNewPrice
    /// Sends the order. In Danger it does nothing: see `held`.
    case confirm
    /// Sends an order that opens in Danger, the first time or again after it was not placed.
    case held(HeldOrder)
    case filled
    case rejected
    case notSent
    /// No answer within 10 seconds.
    case timedOut
    /// The query by client order ID found the order.
    case found
    /// The query confirmed the order is absent.
    case absent
    /// 60 seconds of queries passed without an answer.
    case lookupExpired
    /// Sends it again. In Danger it does nothing: see `held`.
    case retry
    case edit
}

/// The path of an order from the ticket to its result. Events that do not apply
/// to the current state leave it unchanged.
public struct OrderFlow: Hashable, Sendable {
    /// Relative move of the mark from the reviewed price that asks for new figures: 0.50%, inclusive.
    /// A change of risk state asks too, whichever comes first.
    public let priceMovedThreshold: Decimal
    /// Limit the order carries from the accepted price: 0.5%.
    public let slippageTolerance: Decimal

    public init(priceMovedThreshold: Decimal = .exact("0.005"), slippageTolerance: Decimal = .exact("0.005")) {
        self.priceMovedThreshold = priceMovedThreshold
        self.slippageTolerance = slippageTolerance
    }

    public func reduce(_ state: OrderFlowState, _ event: OrderFlowEvent) -> OrderFlowState {
        switch state {
        case .editing:
            if case .review(let preview) = event { return .reviewing(preview) }
            return state
        case .reviewing(let preview):
            return reduceReviewing(preview, event) ?? state
        case .priceMoved(let reviewed, let current):
            return reducePriceMoved(reviewed: reviewed, current: current, event) ?? state
        case .submitting(let preview, _):
            return reduceSubmitting(preview, event) ?? state
        case .unknown(let preview), .stillChecking(let preview):
            return reduceLookup(preview, event) ?? state
        case .rejected(let preview), .notSent(let preview):
            return reduceNotPlaced(state, preview, event) ?? state
        case .completed:
            return state
        }
    }

    /// Limit orders open at their own price, so only market orders can move.
    public func hasPriceMoved(from reviewed: OrderPreview, to current: OrderPreview) -> Bool {
        guard case .market = reviewed.kind else { return false }
        let move = TradingMath.priceMove(from: reviewed.entryPrice, to: current.entryPrice)
        return move >= priceMovedThreshold || reviewed.assessment.state != current.assessment.state
    }

    /// Whether a price that came during a press ends it: it moves by the threshold, it changes the state, or it would
    /// change the button.
    func endsPress(on state: OrderFlowState, _ current: OrderPreview) -> Bool {
        switch state {
        case .reviewing(let shown), .rejected(let shown), .notSent(let shown):
            hasPriceMoved(from: shown, to: current)
        case .priceMoved(let reviewed, let shown):
            !hasPriceMoved(from: reviewed, to: current) || hasPriceMoved(from: shown, to: current)
        case .editing, .submitting, .completed, .unknown, .stillChecking:
            false
        }
    }

    /// Whether the price has gone against the person by more than an order accepts. Exactly the tolerance opens.
    public func isPastTolerance(_ accepted: OrderPreview, marketPrice: Decimal) -> Bool {
        let limit = Decimal.settled(
            TradingMath.slippageLimit(
                direction: accepted.direction, acceptedPrice: accepted.entryPrice, tolerance: slippageTolerance))
        return accepted.direction == .long ? marketPrice > limit : marketPrice < limit
    }

    private func reduceReviewing(_ preview: OrderPreview, _ event: OrderFlowEvent) -> OrderFlowState? {
        switch event {
        case .priceUpdated(let current):
            return hasPriceMoved(from: preview, to: current) ? .priceMoved(reviewed: preview, current: current) : nil
        case .confirm: return isDanger(preview) ? nil : submit(preview)
        case .held(let held): return held.order == preview ? submit(preview) : nil
        case .edit: return .editing
        default: return nil
        }
    }

    private func reducePriceMoved(
        reviewed: OrderPreview,
        current: OrderPreview,
        _ event: OrderFlowEvent
    ) -> OrderFlowState? {
        switch event {
        case .priceUpdated(let latest):
            return hasPriceMoved(from: reviewed, to: latest)
                ? .priceMoved(reviewed: reviewed, current: latest)
                : .reviewing(reviewed)
        case .acceptNewPrice: return .reviewing(current)
        case .edit: return .editing
        default: return nil
        }
    }

    private func reduceSubmitting(_ preview: OrderPreview, _ event: OrderFlowEvent) -> OrderFlowState? {
        switch event {
        case .filled: return .completed(outcome(for: preview, afterDelay: false))
        case .rejected: return .rejected(preview)
        case .notSent: return .notSent(preview)
        case .timedOut: return .unknown(preview)
        default: return nil
        }
    }

    private func reduceLookup(_ preview: OrderPreview, _ event: OrderFlowEvent) -> OrderFlowState? {
        switch event {
        case .found: return .completed(outcome(for: preview, afterDelay: true))
        case .absent: return .rejected(preview)
        case .lookupExpired: return .stillChecking(preview)
        default: return nil
        }
    }

    /// Retry and edit are offered only once nothing was charged.
    private func reduceNotPlaced(
        _ state: OrderFlowState,
        _ preview: OrderPreview,
        _ event: OrderFlowEvent
    ) -> OrderFlowState? {
        switch event {
        case .priceUpdated(let current):
            // Nothing is on its way: a second try is on the figures of now, so they follow every price.
            if case .notSent = state { return .notSent(current) }
            return .rejected(current)
        case .retry: return isDanger(preview) ? nil : submit(preview)
        case .held(let held): return held.order == preview ? submit(preview) : nil
        case .edit: return .editing
        default: return nil
        }
    }

    private func isDanger(_ preview: OrderPreview) -> Bool { preview.assessment.state == .danger }

    /// Nothing is sent whose take profit or stop loss the reviewed price has passed: it would close at once.
    private func submit(_ preview: OrderPreview) -> OrderFlowState? {
        let check = AutoCloseCheck(
            direction: preview.direction, referencePrice: preview.entryPrice,
            liquidationPrice: preview.liquidationPrice, autoClose: preview.autoClose)
        guard TicketValidator.autoCloseIssues(check).isEmpty else { return nil }
        let limit = TradingMath.slippageLimit(
            direction: preview.direction, acceptedPrice: preview.entryPrice, tolerance: slippageTolerance
        )
        return .submitting(preview, limitPrice: limit)
    }

    private func outcome(for preview: OrderPreview, afterDelay: Bool) -> OrderOutcome {
        switch preview.kind {
        case .market: return afterDelay ? .openedAfterDelay(preview) : .positionOpened(preview)
        case .limit: return .limitOrderPlaced(preview)
        }
    }
}
