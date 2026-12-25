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
}

/// T4 Review (Figma 1495:2372 and the review states), on the order flow of flows.md §6.
struct ReviewSheet: View {
    let market: Market
    /// The ticket's preview at the latest price. A move of 0.50% or a state change asks for new figures.
    let current: OrderPreview?
    /// What the ticket behind says is wrong by now: a limit already passed, an auto close price, the balance.
    var problem: String?
    var secondPosition: String?
    let answer: OrderAnswer
    let completed: (OrderOutcome) -> Void
    let close: () -> Void
    /// The account the unknown order is handed to, so it outlives this sheet (flows.md §6 v2.5).
    var session: HomeModel?

    @State private var state: OrderFlowState
    @State private var answered = false
    /// Refused because the ticket no longer stands, not because the price moved.
    @State private var refused = false
    /// Why it was refused, in the ticket's words.
    @State private var refusal: String?
    /// The client order ID once the order is unknown and pending in the account.
    @State private var pendingID: String?
    /// The button is held, or its question waits: the figures stand still, and a new price is read after it.
    @State private var isPressing = false
    @State private var tapped: ScreenTap?
    /// The measured height of the content, so the sheet fits it with no empty space.
    @State private var contentHeight: CGFloat = 560
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.sheetRoom) private var room
    @Environment(\.pricesStale) private var stale

    private let flow = OrderFlow()
    private static let answerDelay = Duration.milliseconds(1200)
    private static let lookupDelay = Duration.seconds(3)

    init(
        market: Market,
        preview: OrderPreview,
        current: OrderPreview?,
        problem: String? = nil,
        secondPosition: String? = nil,
        answer: OrderAnswer,
        session: HomeModel? = nil,
        completed: @escaping (OrderOutcome) -> Void,
        close: @escaping () -> Void
    ) {
        self.session = session
        self.market = market
        self.current = current
        self.problem = problem
        self.secondPosition = secondPosition
        self.answer = answer
        self.completed = completed
        self.close = close
        _state = State(initialValue: .reviewing(preview))
    }

    private var shown: OrderPreview? {
        switch state {
        case .reviewing(let preview), .submitting(let preview, _), .rejected(let preview), .notSent(let preview),
            .unknown(let preview), .stillChecking(let preview):
            preview
        case .priceMoved(_, let current):
            current
        case .editing, .completed:
            nil
        }
    }

    /// Too tall for the phone at this text size: the figures scroll and the buttons stay.
    private var scrolls: Bool { typeSize.isAccessibilitySize || contentHeight > room }

    var body: some View {
        if let preview = shown {
            content(preview)
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s16)
                .padding(.bottom, Spacing.s8)
                .fixedSize(horizontal: false, vertical: !scrolls)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    if !scrolls { contentHeight = ceil($0 / 4) * 4 }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    SpatialTapGesture(coordinateSpace: .global).onEnded {
                        tapped = ScreenTap(place: $0.location, time: ProcessInfo.processInfo.systemUptime)
                    }
                )
                .presentationDetents([scrolls ? .large : .height(contentHeight)])
                .sheetMaterial()
                .presentationCornerRadius(Radius.sheet)
                // Unknown can be closed: the pending write belongs to the account, not to this sheet.
                .interactiveDismissDisabled(isSubmitting)
                .task(id: stepKey) { await advance() }
                .onDisappear(perform: leave)
                .onChange(of: current) { _, new in
                    if let new, !isPressing { state = flow.reduce(state, .priceUpdated(new)) }
                }
                .onChange(of: isPressing) { _, pressing in
                    if let current, !pressing { state = flow.reduce(state, .priceUpdated(current)) }
                }
                .sensoryFeedback(.impact(weight: .heavy), trigger: isSubmitting) { _, sent in
                    sent && preview.assessment.state == .danger
                }
        }
    }

    private func content(_ preview: OrderPreview) -> some View {
        let isLimit: Bool = if case .limit = preview.kind { true } else { false }
        let reading = LeverageReading(
            market: market, direction: preview.direction, kind: preview.kind, leverage: preview.leverage,
            margin: preview.margin, rules: market.rules
        )
        return VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Review", isSending: isSubmitting, close: close)
            ScrollIfNeeded(enabled: scrolls) {
                VStack(spacing: Spacing.s16) {
                    ReviewHeader(ticker: market.baseAsset, preview: preview)
                    VStack(spacing: Spacing.s12) {
                        FigureRow(label: "Leverage", value: NumberFormat.leverage(preview.leverage))
                        FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
                        FigureRow(
                            label: isLimit ? "Limit price" : "Price", value: NumberFormat.price(preview.entryPrice))
                        FigureRow(label: "Fee", value: NumberFormat.dollars(preview.fee))
                    }
                    ReviewDistanceCard(reading: reading, dayMove: session?.dayMove(symbol: market.symbol))
                    AutoCloseRows(autoClose: preview.autoClose)
                    notes
                    Text(TicketCopy.riskLine(preview))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if stale && !isBusy { WritesPausedLine() }
            confirmButton(preview)
        }
    }

    /// An order that opens in Danger is held until it fills. The others, and new figures to accept, take a tap.
    @ViewBuilder private func confirmButton(_ preview: OrderPreview) -> some View {
        if preview.assessment.state == .danger, !isBusy, !isPriceMoved {
            HoldButton(
                label: holdTitle(preview), confirmLabel: "Confirm: " + orderTitle(preview), order: preview,
                tapped: tapped, onPressing: { isPressing = $0 }, send: primaryAction
            )
            .disabled(stale || problem != nil)
            .accessibilityIdentifier("review.confirm")
        } else {
            Button(action: primaryAction) {
                BusyLabel(title: buttonTitle(preview), isBusy: isBusy)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled((stale || problem != nil) && !isBusy)
            .allowsHitTesting(!isBusy)
            .accessibilityIdentifier("review.confirm")
        }
    }

    /// `open long · $70`, inside a sentence.
    private func orderTitle(_ preview: OrderPreview) -> String {
        let title = TicketCopy.reviewButton(preview)
        return title.prefix(1).lowercased() + title.dropFirst()
    }

    private func holdTitle(_ preview: OrderPreview) -> String {
        switch state {
        case .rejected, .notSent: "Hold to try again"
        default: "Hold to " + orderTitle(preview)
        }
    }

    private var isPriceMoved: Bool {
        if case .priceMoved = state { return true }
        return false
    }

    /// One at a time: what happened to the order, then what is wrong with it, then that it is not the only one.
    @ViewBuilder private var notes: some View {
        if let note = note ?? (isBusy ? nil : problem) {
            InlineNote(text: note, identifier: "review.note")
        } else if let secondPosition, !isBusy {
            InlineNote(text: secondPosition, identifier: "review.secondPosition")
        }
    }

    private var isSubmitting: Bool {
        if case .submitting = state { return true }
        return false
    }

    private var isBusy: Bool {
        switch state {
        case .submitting, .unknown, .stillChecking: true
        default: false
        }
    }

    private var note: String? {
        switch state {
        case .priceMoved(_, let current):
            "\(market.baseAsset) moved to \(NumberFormat.price(current.entryPrice))."
                + (NumberFormat.hasLiquidationPrice(current.liquidationPrice)
                    ? " Liquidation now at "
                        + "\(NumberFormat.liquidationPrice(current.liquidationPrice, direction: current.direction))."
                    : "")
        case .rejected where refused || pendingID != nil:
            ["Not placed. Nothing was charged.", refusal].compactMap(\.self).joined(separator: " ")
        case .rejected:
            "Not placed. Nothing was charged. \(market.baseAsset) moved more than 0.5%."
        case .notSent:
            stale
                ? "Not sent. Nothing was charged. Prices are delayed."
                : "Not sent. Nothing was charged. Check your connection."
        case .unknown:
            "No answer yet. It may have opened. Follow it in Positions."
        case .stillChecking:
            "Still checking. Do not place it again."
        default:
            nil
        }
    }

    private func buttonTitle(_ preview: OrderPreview) -> String {
        let side = preview.direction == .long ? "long" : "short"
        switch state {
        case .priceMoved: return "Accept new price"
        case .rejected, .notSent: return "Try again"
        case .submitting:
            if case .limit = preview.kind { return "Placing limit \(side)\u{2026}" }
            return "Opening \(side)\u{2026}"
        case .unknown, .stillChecking: return "Checking\u{2026}"
        default: return TicketCopy.reviewButton(preview)
        }
    }

    private func primaryAction() {
        switch state {
        case .priceMoved: state = flow.reduce(state, .acceptNewPrice)
        case .rejected, .notSent: state = flow.reduce(state, .retry)
        default: state = flow.reduce(state, .confirm)
        }
    }

    /// One timer per step: the answer after submitting, the lookup after an unknown outcome.
    private var stepKey: String {
        switch state {
        case .submitting: "submitting"
        case .unknown, .stillChecking: "unknown"
        default: "idle"
        }
    }

    private func advance() async {
        switch state {
        case .submitting(let preview, let limitPrice):
            try? await Task.sleep(for: Self.answerDelay)
            guard !Task.isCancelled else { return }
            state = flow.reduce(state, venueAnswer(to: preview, limitPrice: limitPrice))
        case .unknown, .stillChecking:
            guard let session, let preview = shown else {
                try? await Task.sleep(for: Self.lookupDelay)
                guard !Task.isCancelled else { return }
                state = flow.reduce(state, .found)
                break
            }
            await follow(session, preview)
        default:
            break
        }
        if case .completed(let outcome) = state { completed(outcome) }
    }

    /// The venue's answer against the market and the account as they are now: a market order opens at this price, or
    /// not at all when it has gone past the limit it carries; one the ticket no longer allows is refused.
    private func venueAnswer(to preview: OrderPreview, limitPrice: Decimal) -> OrderFlowEvent {
        let next = answered ? .filled : answer
        answered = true
        refused = false
        guard next != .notSent, let session else { return Self.event(for: next) }
        let isCovered = TicketValidator.covers(preview, available: session.account.available)
        if !isCovered || (next != .unknown && problem != nil) {
            refused = true
            refusal = problem
            return .rejected
        }
        guard next == .filled, let mark = session.market(symbol: preview.marketSymbol)?.markPrice else {
            return Self.event(for: next)
        }
        guard session.canFill(preview.marketSymbol) else { return .notSent }
        if let filled = preview.filled(at: mark, limitPrice: limitPrice, rules: market.rules) {
            return .filledAt(filled)
        }
        // Inside the limit it carries, only an Auto close price can have stopped it.
        if preview.direction == .long ? mark <= limitPrice : mark >= limitPrice {
            refused = true
            refusal = "An Auto close price no longer fits."
        }
        return .rejected
    }

    /// The sheet goes. An order that was on its way does not go with it: the account finishes it and tells.
    private func leave() {
        if let pendingID { session?.watching.remove(pendingID) }
        if case .submitting(let preview, _) = state { session?.beginPending(.open(preview)) }
    }

    private static func event(for answer: OrderAnswer) -> OrderFlowEvent {
        switch answer {
        case .filled: .filled
        case .rejected: .rejected
        case .notSent: .notSent
        case .unknown: .timedOut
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
                switch resolution.outcome {
                case .filled: state = .completed(.openedAfterDelay(preview))
                case .rejected: state = .rejected(preview)
                case .notSent: state = .notSent(preview)
                }
                return
            }
            if session.account.pending.first(where: { $0.id == id })?.stillChecking == true {
                state = .stillChecking(preview)
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}
