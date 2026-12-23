import DesignSystem
import SwiftUI
import TradingCore

/// How the simulated venue answers a confirmed order in the demo. Unknown is found by its order ID a
/// moment later. A retry always fills.
enum OrderAnswer: String, CaseIterable {
    case filled
    case rejected
    case notSent
    case unknown

    /// How the write ends; `nil` with no answer.
    var outcome: PendingOutcome? {
        switch self {
        case .filled: .filled
        case .rejected: .rejected
        case .notSent: .notSent
        case .unknown: nil
        }
    }
}

/// T4 Review (Figma 1495:2372 and the review states), on the order flow of flows.md §6.
struct ReviewSheet: View {
    let market: Market
    let rules: TradingRules
    /// The ticket's preview at the latest price. A move of 0.50% or a state change asks for new figures.
    let current: OrderPreview?
    var secondPosition: String?
    let answer: OrderAnswer
    /// With the identifier of what it opened when it was found after a delay, already in the account.
    let completed: (OrderOutcome, String?) -> Void
    let close: () -> Void
    /// The account the unknown order is handed to, so it outlives this sheet (flows.md §6 v2.5).
    var session: HomeModel?

    @State private var review: OrderReview
    @State private var answered = false
    /// The client order ID once the order is unknown and pending in the account.
    @State private var pendingID: String?
    /// The measured height of the content, so the sheet fits it with no empty space.
    @State private var contentHeight: CGFloat = 560
    @State private var forget: Task<Void, Never>?
    /// Presses on the sheet away from its button.
    @State private var pressesElsewhere = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pricesStale) private var stale

    private var state: OrderFlowState { review.state }
    private static let answerDelay = Duration.milliseconds(1200)
    private static let lookupDelay = Duration.seconds(3)

    init(
        market: Market,
        rules: TradingRules,
        preview: OrderPreview,
        current: OrderPreview?,
        secondPosition: String? = nil,
        answer: OrderAnswer,
        session: HomeModel? = nil,
        completed: @escaping (OrderOutcome) -> Void,
        close: @escaping () -> Void
    ) {
        self.session = session
        self.market = market
        self.rules = rules
        self.current = current
        self.secondPosition = secondPosition
        self.answer = answer
        self.completed = completed
        self.close = close
        _review = State(initialValue: OrderReview(preview))
    }

    private var shown: OrderPreview? {
        switch state {
        case .reviewing(let preview), .submitting(let preview, _), .rejected(let preview), .notSent(let preview),
            .unknown(let preview), .stillChecking(let preview):
            preview
        case .priceMoved(_, let current):
            current
        case .completed(let outcome):
            // It keeps its figures while it leaves.
            outcome.preview
        case .editing:
            nil
        }
    }

    var body: some View {
        if let preview = shown {
            content(preview)
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s16)
                .padding(.bottom, Spacing.s8)
                .fixedSize(horizontal: false, vertical: !typeSize.isAccessibilitySize)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    contentHeight = ceil($0 / 4) * 4
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .presentationDetents([typeSize.isAccessibilitySize ? .large : .height(contentHeight)])
                .sheetMaterial()
                .presentationCornerRadius(Radius.sheet)
                // Unknown can be closed: the pending write belongs to the account, not to this sheet.
                .interactiveDismissDisabled(isSubmitting)
                .task(id: stepKey) { await advance() }
                .onDisappear {
                    if let pendingID { session?.stopWatching(pendingID) }
                    // Taken away while it was being sent: the order was sent all the same.
                    if case .submitting(let preview, _) = state { session?.finish(.open(preview), answer: venueAnswer) }
                }
                .onChange(of: current) { _, new in
                    if let new { review.priceUpdated(new) }
                }
        }
    }

    private func content(_ preview: OrderPreview) -> some View {
        let isLimit: Bool = if case .limit = preview.kind { true } else { false }
        return VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Review order", canClose: !isSubmitting, close: close)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    ReviewHeader(preview: preview, ticker: market.baseAsset)
                    VStack(spacing: Spacing.s12) {
                        FigureRow(label: "Leverage", value: NumberFormat.leverage(preview.leverage))
                        FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
                        FigureRow(label: isLimit ? "Fee at the fill" : "Fee", value: NumberFormat.dollars(preview.fee))
                        FigureRow(
                            label: isLimit ? "Limit price" : "\(preview.marketSymbol) price",
                            value: NumberFormat.price(preview.entryPrice)
                        )
                    }
                    ReviewDistanceCard(reading: LeverageReading(preview, maximum: market.maxLeverage))
                    ReviewAutoCloseRows(autoClose: preview.autoClose)
                    if let note {
                        Text(note)
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textPrimary)
                            .padding(Spacing.s12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            )
                            .accessibilityIdentifier("review.note")
                    }
                    Text(TicketCopy.riskLine(preview))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .onTapGesture { pressesElsewhere += 1 }
            }
            secondPositionNotice
            if stale && !isBusy { WritesPausedLine() }
            sendButton(preview)
            if case .unknown = state {
                checkingLine
            } else if case .stillChecking = state {
                checkingLine
            }
        }
    }

    @ViewBuilder private func sendButton(_ preview: OrderPreview) -> some View {
        let blocked = blocked(preview)
        // A limit that was refused for its price says so above, in the note.
        if let blocked, !(refusedForLimit && wasNotPlaced) {
            InlineNotice(text: TicketCopy.reviewMessage(blocked, preview), identifier: "review.blocked")
        }
        if isHeld(preview) {
            HoldButton(
                order: stale || blocked != nil || !review.canAct ? nil : preview,
                label: TicketCopy.holdButton(preview, again: wasNotPlaced),
                confirmLabel: TicketCopy.confirmButton(preview), dismissals: pressesElsewhere,
                engaged: engaged, send: { review.send($0) })
        } else {
            Button(action: Haptics.acting { review.act() }) {
                HStack(spacing: Spacing.s8) {
                    if isBusy { ProgressView().tint(Color.textPrimary) }
                    Text(buttonTitle(preview))
                }
            }
            .buttonStyle(PrimaryButtonStyle(pressed: engaged))
            .disabled((stale && !isBusy) || blocked != nil)
            .allowsHitTesting(!isBusy)
            .accessibilityIdentifier("review.confirm")
        }
    }

    @ViewBuilder private var secondPositionNotice: some View {
        if let secondPosition {
            InlineNotice(text: secondPosition, identifier: "review.secondPosition")
        }
    }

    /// On its way, or answered while the sheet leaves.
    private var isSubmitting: Bool {
        switch state {
        case .submitting, .completed: true
        default: false
        }
    }

    private var checkingLine: some View {
        Text("You can close this. It stays in Positions as Pending until it clears.")
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondary)
    }

    /// What sends an order that opens in Danger is held, not tapped. Accepting new figures sends nothing: it is a tap.
    private func isHeld(_ preview: OrderPreview) -> Bool {
        guard preview.assessment.state == .danger else { return false }
        if case .reviewing = state { return true }
        return wasNotPlaced
    }

    private var wasNotPlaced: Bool {
        switch state {
        case .rejected, .notSent: true
        default: false
        }
    }

    private var isBusy: Bool {
        switch state {
        case .submitting, .unknown, .stillChecking, .completed: true
        default: false
        }
    }

    private var note: String? {
        switch state {
        case .priceMoved(_, let current):
            "\(market.baseAsset) moved to \(NumberFormat.price(current.entryPrice)) while you were reviewing. "
                + "Your liquidation price is now "
                + "\(NumberFormat.liquidationPrice(current.liquidationPrice, direction: current.direction))."
        case .rejected where refusedForLimit:
            refusedIssue.flatMap(TicketCopy.limitNotPlaced)
        case .rejected where refusedIssue != nil || pendingID != nil:
            "Not placed. Nothing was charged."
        case .rejected:
            "Not placed. Nothing was charged. \(market.baseAsset) moved more than 0.5%."
        case .notSent:
            "Order not sent. Nothing was charged. Check your connection."
        case .unknown:
            "We could not confirm this order. It may have opened. Checking your positions."
        case .stillChecking:
            "Still checking. Do not place it again until this clears."
        default:
            nil
        }
    }

    private func buttonTitle(_ preview: OrderPreview) -> String {
        let side = preview.direction == .long ? "long" : "short"
        switch state {
        case .priceMoved: return "Accept new price"
        case .rejected, .notSent: return "Try again"
        case .submitting, .completed:
            if case .limit = preview.kind { return "Placing limit \(side)\u{2026}" }
            return "Opening \(side)\u{2026}"
        case .unknown, .stillChecking: return "Checking\u{2026}"
        default: return TicketCopy.reviewButton(preview)
        }
    }

    /// A press on the button, a hold, or a question and its answer. What it landed on is kept a little longer than the
    /// finger, so its action finds it whichever is reported first.
    private func engaged(_ isDown: Bool) {
        forget?.cancel()
        guard !isDown else { return review.pressBegan() }
        review.pressEnded()
        forget = Task {
            try? await Task.sleep(for: .milliseconds(250))
            if !Task.isCancelled { review.pressForgotten() }
        }
    }
}

// MARK: - Sending

extension ReviewSheet {
    /// One timer per step: the answer after submitting, the lookup after an unknown outcome.
    private var stepKey: String {
        switch state {
        case .submitting: "submitting"
        case .unknown, .stillChecking: "unknown"
        case .completed: "completed"
        default: "idle"
        }
    }

    private func advance() async {
        switch state {
        case .submitting(let preview, _):
            try? await Task.sleep(for: Self.answerDelay)
            guard !Task.isCancelled else { return }
            let venue = venueAnswer
            answered = true
            // A new try is a new order: the one that did not go through no longer speaks for it.
            pendingID = nil
            // The price and the balance as they are now. This view's own market is the one of when the order was sent.
            review.answered(
                Self.reviewed(venue), marketPrice: price(of: preview), available: available(for: preview),
                ticker: market.baseAsset, rules: rules)
            report()
        case .unknown, .stillChecking:
            guard let session, let preview = shown else {
                try? await Task.sleep(for: Self.lookupDelay)
                guard !Task.isCancelled else { return }
                review.resolved(.filled)
                report()
                return
            }
            await follow(session, preview)
        default:
            break
        }
    }

    /// Tells the ticket, once, in the same turn as the answer.
    private func report(found: String? = nil) {
        if case .completed(let outcome) = state { completed(outcome, found) }
    }

    private func price(of preview: OrderPreview) -> Decimal {
        session?.market(symbol: preview.marketSymbol)?.markPrice ?? market.price
    }

    private func available(for preview: OrderPreview) -> Decimal {
        session?.account.available ?? preview.margin + preview.fee.cents
    }

    /// Why the order may not be sent now, by the price and the balance of now.
    private func issue(_ preview: OrderPreview) -> TicketIssue? {
        TicketValidator.reviewIssue(
            preview, marketPrice: price(of: preview), available: available(for: preview), ticker: market.baseAsset)
    }

    /// The issue it was refused for when the answer came, if it was for one.
    private var refusedIssue: TicketIssue? {
        if case .issue(let issue)? = review.refusal { return issue }
        return nil
    }

    private var refusedForLimit: Bool {
        if case .limitWrongSide? = refusedIssue { return true }
        return false
    }

    /// Nothing is sent while there is one. Once it is sent its own margin leaves available, so it says nothing then.
    private func blocked(_ preview: OrderPreview) -> TicketIssue? { isBusy ? nil : issue(preview) }

    /// A second try always fills, in the demo.
    private var venueAnswer: OrderAnswer { answered ? .filled : answer }

    private static func reviewed(_ answer: OrderAnswer) -> OrderReview.Answer {
        switch answer {
        case .filled: .filled
        case .rejected: .rejected
        case .notSent: .notSent
        case .unknown: .none
        }
    }

    /// Hands the unknown order to the account and shows its outcome here while the sheet stays open; the
    /// account adds no banner for a write whose sheet is open.
    private func follow(_ session: HomeModel, _ preview: OrderPreview) async {
        let id = pendingID ?? session.beginPending(.open(preview))
        pendingID = id
        session.watching.insert(id)
        while !Task.isCancelled {
            if let resolution = session.resolutions[id] {
                session.watching.remove(id)
                review.resolved(resolution.outcome)
                report(found: resolution.resultID)
                return
            }
            if session.account.pending.first(where: { $0.id == id })?.stillChecking == true {
                review.stillUnanswered()
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}
