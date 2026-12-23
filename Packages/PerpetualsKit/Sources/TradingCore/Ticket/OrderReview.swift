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
    public enum Refusal: Error, Hashable, Sendable {
        /// The price went against the person by more than the order accepts.
        case moved
        case issue(TicketIssue)
    }

    public private(set) var state: OrderFlowState
    public private(set) var refusal: Refusal?
    private var latest: OrderPreview?
    private var isPressed = false
    /// What the last press landed on. It outlives the finger until its action is heard, so it sends the same whether
    /// the system reports the lift or the action first.
    private var press: Press?
    private let flow = OrderFlow()

    public init(_ preview: OrderPreview) { state = .reviewing(preview) }

    private struct Press: Hashable {
        let landed: OrderFlowState
        /// The price ended it: it sends nothing.
        var isOver = false
        /// Its action was heard.
        var isSpent = false
    }

    /// The button acts: no press has been ended by the price.
    public var canAct: Bool { !(isPressed && press?.isOver == true) }

    /// The order at the latest price.
    public mutating func priceUpdated(_ current: OrderPreview) {
        latest = current
        guard isPressed else {
            state = flow.reduce(state, .priceUpdated(current))
            return
        }
        if flow.endsPress(on: state, current) { press?.isOver = true }
    }

    /// The finger landed, or the button asked its question.
    public mutating func pressBegan() {
        guard !isPressed else { return }
        isPressed = true
        press = Press(landed: state)
    }

    /// It lifted, whatever it did, or the question went back. The figures follow the price again.
    public mutating func pressEnded() {
        isPressed = false
        if press?.isSpent == true { press = nil }
        follow()
    }

    /// The press can no longer have an action: what comes next with no finger acts on what is on screen.
    public mutating func pressForgotten() {
        if !isPressed { press = nil }
    }

    /// The button of the step: sends the order, sends it again, or accepts the new figures. After a press, those it
    /// landed on.
    public mutating func act() {
        guard land() else { return }
        switch state {
        case .priceMoved: apply(.acceptNewPrice)
        case .rejected, .notSent: apply(.retry)
        default: apply(.confirm)
        }
        isPressed = false
    }

    public mutating func send(_ held: HeldOrder) {
        guard land() else { return }
        apply(.held(held))
        isPressed = false
    }

    /// Puts back what the press landed on and spends it. False when the price had ended it.
    private mutating func land() -> Bool {
        guard let press else { return true }
        self.press?.isSpent = true
        if !isPressed { self.press = nil }
        guard !press.isOver else { return false }
        if isWaitingForAPress { state = press.landed }
        return true
    }

    /// Nothing is on its way, so the button of the step still answers.
    private var isWaitingForAPress: Bool {
        switch state {
        case .reviewing, .priceMoved, .rejected, .notSent: true
        default: false
        }
    }

    /// The answer, at the price and with the balance of that moment. A market order opens at that price, unless it went
    /// against the person by more than it accepts. With no answer the order is on its way as it was sent.
    public mutating func answered(
        _ answer: Answer, marketPrice: Decimal, available: Decimal, ticker: String, rules: TradingRules
    ) {
        guard case .submitting(let sent, _) = state else { return }
        refusal = nil
        var opened = sent
        // A request that never left met no price.
        if answer != .notSent {
            let decision = Self.decide(
                sent, isAnswered: answer != .none, marketPrice: marketPrice, available: available, ticker: ticker,
                rules: rules)
            switch decision {
            case .success(let order): opened = order
            case .failure(let reason): refusal = reason
            }
        }
        switch refusal == nil ? answer : .rejected {
        case .filled:
            if case .market = sent.kind { state = .completed(.positionOpened(opened)) } else { apply(.filled) }
        case .rejected: apply(.rejected)
        case .notSent: apply(.notSent)
        case .none: apply(.timedOut)
        }
        follow()
    }

    /// What becomes of an order at the price and with the balance of its answer: the order as it opens, or why not. One
    /// with no answer keeps the price it was sent at, and a limit that was right then is on its way.
    public static func decide(
        _ sent: OrderPreview,
        isAnswered: Bool = true,
        marketPrice: Decimal,
        available: Decimal,
        ticker: String,
        rules: TradingRules
    ) -> Result<OrderPreview, Refusal> {
        var opened = sent
        if case .market = sent.kind, isAnswered {
            if OrderFlow().isPastTolerance(sent, marketPrice: marketPrice) { return .failure(.moved) }
            opened = sent.opened(at: marketPrice, rules: rules)
        }
        let issue = TicketValidator.reviewIssue(opened, marketPrice: marketPrice, available: available, ticker: ticker)
        if case .limitWrongSide? = issue, !isAnswered { return .success(opened) }
        return issue.map { .failure(.issue($0)) } ?? .success(opened)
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
