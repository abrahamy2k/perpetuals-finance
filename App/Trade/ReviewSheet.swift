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
    let rules: TradingRules
    /// The ticket's preview at the latest price. A move of 0.50% or a state change asks for new figures.
    let current: OrderPreview?
    var secondPosition: String?
    let answer: OrderAnswer
    let completed: (OrderOutcome) -> Void
    let close: () -> Void
    /// The account the unknown order is handed to, so it outlives this sheet (flows.md §6 v2.5).
    var session: HomeModel?

    @State private var state: OrderFlowState
    @State private var answered = false
    /// Refused because the balance no longer covers the order.
    @State private var refused = false
    /// The client order ID once the order is unknown and pending in the account.
    @State private var pendingID: String?
    /// The measured height of the content, so the sheet fits it with no empty space.
    @State private var contentHeight: CGFloat = 560
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pricesStale) private var stale

    private let flow = OrderFlow()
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
                .onDisappear { if let pendingID { session?.watching.remove(pendingID) } }
                .onChange(of: current) { _, new in
                    if let new { state = flow.reduce(state, .priceUpdated(new)) }
                }
        }
    }

    private func content(_ preview: OrderPreview) -> some View {
        let side = preview.direction == .long ? "Long" : "Short"
        let isLimit: Bool = if case .limit = preview.kind { true } else { false }
        let reading = LeverageReading(
            market: market, direction: preview.direction, kind: preview.kind, leverage: preview.leverage,
            margin: preview.margin, rules: rules
        )
        return VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Review order", close: close)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    header(preview, side: side)
                    VStack(spacing: Spacing.s12) {
                        FigureRow(label: "Leverage", value: NumberFormat.leverage(preview.leverage))
                        FigureRow(label: "Size", value: NumberFormat.dollars(preview.size))
                        FigureRow(label: isLimit ? "Fee at the fill" : "Fee", value: NumberFormat.dollars(preview.fee))
                        FigureRow(
                            label: isLimit ? "Limit price" : "\(preview.marketSymbol) price",
                            value: NumberFormat.price(preview.entryPrice)
                        )
                    }
                    ReviewDistanceCard(reading: reading)
                    autoCloseRows(preview.autoClose)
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
            }
            secondPositionNotice
            if stale && !isBusy { WritesPausedLine() }
            Button(action: Haptics.acting(primaryAction)) {
                HStack(spacing: Spacing.s8) {
                    if isBusy { ProgressView().tint(Color.textPrimary) }
                    Text(buttonTitle(preview))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(stale && !isBusy)
            .allowsHitTesting(!isBusy)
            .accessibilityIdentifier("review.confirm")
            if case .unknown = state {
                checkingLine
            } else if case .stillChecking = state {
                checkingLine
            }
        }
    }

    private func header(_ preview: OrderPreview, side: String) -> some View {
        let amount = Text(NumberFormat.wholeOrCents(preview.margin))
            .textStyle(.wideBalance)
            .foregroundStyle(Color.textPrimary)
            .amountLine()
        return ViewThatFits(in: .horizontal) {
            HStack {
                marketAndSide(preview, side: side)
                Spacer()
                amount
            }
            VStack(alignment: .leading, spacing: Spacing.s4) {
                marketAndSide(preview, side: side)
                amount
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func marketAndSide(_ preview: OrderPreview, side: String) -> some View {
        HStack(spacing: Spacing.s12) {
            CoinMark(ticker: market.baseAsset, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(preview.marketSymbol).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                Text(side).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
            }
        }
    }

    @ViewBuilder private func autoCloseRows(_ autoClose: AutoClose) -> some View {
        if !autoClose.isEmpty {
            VStack(spacing: Spacing.s12) {
                if let tp = autoClose.takeProfit {
                    FigureRow(label: "Take profit", value: NumberFormat.price(tp))
                }
                if let sl = autoClose.stopLoss {
                    FigureRow(label: "Stop loss", value: NumberFormat.price(sl))
                }
            }
        }
    }

    @ViewBuilder private var secondPositionNotice: some View {
        if let secondPosition {
            InlineNotice(text: secondPosition, identifier: "review.secondPosition")
        }
    }

    private var isSubmitting: Bool {
        if case .submitting = state { return true }
        return false
    }

    private var checkingLine: some View {
        Text("You can close this. It stays in Positions as Pending until it clears.")
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondary)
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
            "\(market.baseAsset) moved to \(NumberFormat.price(current.entryPrice)) while you were reviewing. "
                + "Your liquidation price is now "
                + "\(NumberFormat.liquidationPrice(current.liquidationPrice, direction: current.direction))."
        case .rejected where refused || pendingID != nil:
            "Not placed. Nothing was charged."
        case .rejected:
            "Not placed. Nothing was charged. \(market.baseAsset) moved more than 0.5% before it filled."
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
        case .submitting(let preview, _):
            try? await Task.sleep(for: Self.answerDelay)
            guard !Task.isCancelled else { return }
            // The balance as it is now: a limit order may have filled and taken its fee meanwhile.
            if let session { refused = !TicketValidator.covers(preview, available: session.account.available) }
            let next: OrderAnswer = refused ? .rejected : answered ? .filled : answer
            answered = true
            state = flow.reduce(state, Self.event(for: next))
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

/// The distance on an opaque card above the rows: figure, state word, meter and liquidation price.
private struct ReviewDistanceCard: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: LeverageReading

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            if typeSize.isAccessibilitySize {
                // The Full meter as a stack: the figure, its words, then the state.
                DistanceLine(text: reading.distanceText, state: reading.state)
                stateLabel
            } else {
                HStack(alignment: .firstTextBaseline) {
                    stateLabel
                    Spacer(minLength: Spacing.s8)
                    DistanceLine(text: reading.distanceText, state: reading.state)
                }
            }
            DistanceMeter(reading: reading).frame(height: 12)
            Text(reading.liquidationText).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.card")
    }

    private var stateLabel: some View {
        HStack(spacing: Spacing.s8) {
            if reading.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
            }
            Text(reading.stateWord).textStyle(.bodyStrong)
        }
        .foregroundStyle(reading.state == .danger ? dangerColor : Color.textPrimary)
    }
}

/// A scroll view at accessibility sizes, plain content otherwise, so a fitted sheet can measure it.
struct ScrollIfNeeded<Content: View>: View {
    let enabled: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if enabled {
            ScrollView { content }.scrollBounceBehavior(.basedOnSize)
        } else {
            content
        }
    }
}
