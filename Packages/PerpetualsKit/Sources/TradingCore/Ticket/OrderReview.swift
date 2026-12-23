import Foundation

/// Review, from its first figures to the answer: the path of the order, what a press on its button may send, and the
/// price it opens at.
///
/// A press acts only on the button and the figures it landed on, and they stand still while it lasts: live prices would
/// change them many times under a finger. A hold is one press, and so are a question and its answer. If the price moves
/// by the threshold meanwhile, or the button would change, the press is over and sends nothing.
public struct OrderReview: Hashable, Sendable {
    /// How the venue answers, or that it did not.
    public enum Answer: Hashable, Sendable {
        case filled
        case rejected
        case notSent
        case none
    }

    /// Why an order was refused here when its answer came.
    public enum Refusal: Hashable, Sendable {
        /// The price went against the person by more than the order accepts.
        case moved
        case issue(TicketIssue)
    }

    public private(set) var state: OrderFlowState
    public private(set) var refusal: Refusal?
    private var latest: OrderPreview?
    private var isPressed = false
    private var isPressOver = false
    private let flow = OrderFlow()

    public init(_ preview: OrderPreview) { state = .reviewing(preview) }

    /// The button acts: no press has been ended by the price.
    public var canAct: Bool { !isPressOver }

    /// The order at the latest price.
    public mutating func priceUpdated(_ current: OrderPreview) {
        latest = current
        guard isPressed else {
            state = flow.reduce(state, .priceUpdated(current))
            return
        }
        if flow.endsPress(on: state, current) { isPressOver = true }
    }

    /// The finger landed, or the button asked its question.
    public mutating func pressBegan() { isPressed = true }

    /// It lifted, whatever it did, or the question went back. The figures follow the price again.
    public mutating func pressEnded() {
        isPressed = false
        isPressOver = false
        follow()
    }

    /// The button of the step: sends the order, sends it again, or accepts the new figures.
    public mutating func act() {
        guard canAct else { return }
        switch state {
        case .priceMoved: apply(.acceptNewPrice)
        case .rejected, .notSent: apply(.retry)
        default: apply(.confirm)
        }
        isPressed = false
    }

    public mutating func send(_ held: HeldOrder) {
        guard canAct else { return }
        apply(.held(held))
        isPressed = false
    }

    /// The answer, at the price and with the balance of that moment. A market order opens at that price, unless it went
    /// against the person by more than it accepts. With no answer the order is on its way as it was sent.
    public mutating func answered(
        _ answer: Answer, marketPrice: Decimal, available: Decimal, ticker: String, rules: TradingRules
    ) {
        guard case .submitting(let sent, _) = state else { return }
        var opened = sent
        refusal = nil
        if case .market = sent.kind, answer != .none {
            if flow.isPastTolerance(sent, marketPrice: marketPrice) { refusal = .moved }
            opened = sent.opened(at: marketPrice, rules: rules)
        }
        if refusal == nil {
            let issue = TicketValidator.reviewIssue(
                opened, marketPrice: marketPrice, available: available, ticker: ticker)
            refusal = issue.map(Refusal.issue)
        }
        if case .issue(.limitWrongSide)? = refusal, answer == .none { refusal = nil }
        switch refusal == nil ? answer : .rejected {
        case .filled:
            if case .market = sent.kind { state = .completed(.positionOpened(opened)) } else { apply(.filled) }
        case .rejected: apply(.rejected)
        case .notSent: apply(.notSent)
        case .none: apply(.timedOut)
        }
        follow()
    }

    /// The account found out what became of an order with no answer.
    public mutating func resolved(_ outcome: PendingOutcome) {
        guard let sent = unanswered else { return }
        switch outcome {
        case .filled: state = .completed(.openedAfterDelay(sent))
        case .rejected: state = .rejected(sent)
        case .notSent: state = .notSent(sent)
        }
        follow()
    }

    public mutating func stillUnanswered() {
        if let sent = unanswered { state = .stillChecking(sent) }
    }

    private var unanswered: OrderPreview? {
        switch state {
        case .unknown(let preview), .stillChecking(let preview): preview
        default: nil
        }
    }

    private mutating func apply(_ event: OrderFlowEvent) { state = flow.reduce(state, event) }

    private mutating func follow() {
        if let latest, !isPressed { apply(.priceUpdated(latest)) }
    }
}
