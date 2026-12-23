import DesignSystem
import SwiftUI
import TradingCore

/// Market detail (Figma 1487:2091): price and change, the chart, available to trade, info,
/// recent activity, then Long and Short.
struct MarketDetailView: View {
    let market: LiveMarket
    let available: Decimal
    let chart: MarketChart
    let retryChart: () -> Void
    let activity: [ActivityEntry]
    /// The open positions in this market, riskiest first.
    let positions: [PositionSnapshot]
    let openPosition: (String) -> Void
    /// While prices are Stale, Long and Short are off with their line.
    var stale = false
    var lastUpdate = Date()
    var feed = FeedMode.live
    var retryFeed: () -> Void = {}
    let back: () -> Void
    let trade: (Direction) -> Void
    /// Reports the pinned Long and Short row's height, so a confirmation floats 8 pt above it.
    var reportClearance: (CGFloat) -> Void = { _ in }

    @State private var reader = ChartReader()

    private var row: HomeOverview.MarketRow { HomeOverview.row(for: market) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s24) {
                    header
                    if feed != .live { FeedStatus(feed: feed, lastUpdate: lastUpdate, retry: retryFeed) }
                    MarketChartView(
                        symbol: market.listing.symbol, chart: chart, height: 200, stale: stale, reader: reader,
                        retry: retryChart)
                    if !positions.isEmpty { openPositions }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.s4) { availableToTrade }
                        VStack(spacing: Spacing.s2) { availableToTrade }
                    }
                    .textStyle(.wideLabel)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("market.available")
                    Divider().overlay(Color.borderSubtle)
                    info
                    Divider().overlay(Color.borderSubtle)
                    recentActivity
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.bottom, Spacing.s24)
            }
            .scrollIndicators(.hidden)
            .topScrollEdge()
            // A row under the pinned buttons fades out before it reaches them.
            .bottomScrollEdge(padding: Spacing.s24)
            .bannerScrollSpace()

            if stale { WritesPausedLine(isUnderBanner: true).padding(.horizontal, Spacing.s16) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) { tradeButtons }
                VStack(spacing: Spacing.s12) { tradeButtons }
            }
            .disabled(stale)
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s8)
            .padding(.bottom, Spacing.s8)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { reportClearance($0) }
        }
        .background(alignment: .top) {
            Image("Home/bg2")
                .resizable()
                .scaledToFill()
                .frame(height: 360)
                .overlay(Color.bgCanvas.opacity(0.7))
                .mask { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom) }
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        .background(Color.bgCanvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var openPositions: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Your position")
                .textStyle(.wideSection)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(positions, id: \.position.id) { snapshot in
                MarketPositionCard(row: PositionRow(snapshot: snapshot, baseAsset: market.listing.baseAsset)) {
                    openPosition(snapshot.position.id)
                }
            }
        }
    }

    @ViewBuilder private var availableToTrade: some View {
        Text("Available to trade:").foregroundStyle(Color.textSecondary)
        Text(NumberFormat.dollars(available)).foregroundStyle(Color.textPrimary).amountLine()
    }

    @ViewBuilder private var tradeButtons: some View {
        Button("Long") { trade(.long) }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("market.long")
        Button("Short") { trade(.short) }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("market.short")
    }

    private var header: some View {
        VStack(spacing: Spacing.s16) {
            ZStack {
                HStack(spacing: Spacing.s8) {
                    VStack(spacing: 0) {
                        Text(row.ticker).textStyle(.wideTicker).foregroundStyle(Color.textPrimary)
                        Text(row.name).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                    }
                    CoinMark(ticker: row.ticker, size: 32)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                HStack {
                    BackButton(action: back)
                    Spacer()
                }
            }
            MarketPriceView(row: row, reader: reader)
        }
        .padding(.top, Spacing.s8)
    }

    @ViewBuilder private var info: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Info").textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
            FigureRow(label: "Max leverage", value: row.leverageText)
            if let volume = market.volume24h {
                FigureRow(label: "24h volume", value: NumberFormat.compactDollars(volume))
            }
            if let high { FigureRow(label: "24h high", value: high) }
            if let interest = market.openInterest {
                FigureRow(label: "Open interest", value: NumberFormat.compactDollars(interest))
            }
            if let funding = market.fundingRatePerHour {
                FigureRow(label: "Funding", value: NumberFormat.fundingPercent(funding) + " per hour")
            }
        }
    }

    /// Never under the price beside it: a new high shows before its candle is asked for.
    private var high: String? {
        switch chart.status {
        case .ready: chart.high24h.map { NumberFormat.price(max($0, market.markPrice)) }
        case .loading: "Loading"
        case .failed: "Not available"
        }
    }

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Recent activity")
                .textStyle(.wideSection)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            let entries = activity.filter { $0.marketSymbol == market.listing.symbol }
            if entries.isEmpty {
                Text("No activity yet.")
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
            } else {
                ForEach(entries) { HistoryRowView(entry: $0) }
            }
        }
    }
}

/// History row titles: what happened, then the side.
enum ActivityText {
    // One case per event kind: a flat switch reads better split than nested.
    // swiftlint:disable:next cyclomatic_complexity
    static func title(_ entry: ActivityEntry) -> String {
        switch entry.kind {
        case .opened(let direction, _, _, _): "Opened \(direction.rawValue)"
        case .closed(let direction, _, _, _, _): "Closed \(direction.rawValue)"
        case .stopLoss(let direction, _, _, _, _): "Stop loss \u{00B7} \(direction.rawValue)"
        case .funding: "Funding"
        case .deposit: "Add funds"
        case .reward: "Reward"
        case .sent: "Sent USDC"
        case .marginAdded: "Margin added"
        case .liquidated(let direction, _): "Liquidated \u{00B7} \(direction.rawValue)"
        case .limitPlaced(let direction, _): "Limit \(direction.rawValue) placed"
        case .orderCancelled(let direction, _): "Limit \(direction.rawValue) cancelled"
        case .notCompleted(let title): title
        case .autoClosed(let takeProfit, let direction, _, _):
            "\(takeProfit ? "Take profit" : "Stop loss") \u{00B7} \(direction.rawValue)"
        }
    }

    /// `SOL-USD 5X · 2h ago`, `To 0x8f3C…A91e · Just now`, `USDC · 4d ago`.
    static func detail(_ entry: ActivityEntry, now: Date) -> String {
        guard let at = entry.at else { return place(entry) }
        return place(entry) + " \u{00B7} " + RelativeTime.text(at, now: now)
    }

    /// The detail without its time: `SOL-USD 5X`, `To 0x8f3C…A91e`, `USDC`.
    static func place(_ entry: ActivityEntry) -> String {
        let leverage: Int? =
            switch entry.kind {
            case .opened(_, let leverage, _, _), .closed(_, let leverage, _, _, _), .stopLoss(_, let leverage, _, _, _),
                .marginAdded(_, let leverage), .liquidated(_, let leverage), .autoClosed(_, _, let leverage, _),
                .limitPlaced(_, let leverage), .orderCancelled(_, let leverage):
                leverage
            default: nil
            }
        var text: String
        if case .sent(let address) = entry.kind {
            text = "To " + (ArbitrumAddress(address)?.short ?? address)
        } else {
            text = entry.marketSymbol ?? "USDC"
        }
        if let leverage { text += " \(leverage)X" }
        return text
    }

    /// The row's figure: the size for an open, the margin moved, or the signed result.
    static func amount(_ entry: ActivityEntry) -> String {
        switch entry.kind {
        case .opened(_, _, let size, _): NumberFormat.dollars(size)
        case .marginAdded, .limitPlaced, .orderCancelled: NumberFormat.dollars(entry.amount)
        default: NumberFormat.signedDollars(entry.amount)
        }
    }
}

/// The change beside a price: gain or loss text on a quiet tinted capsule.
struct ChangeChip: View {
    let text: String
    let isGain: Bool?

    var body: some View {
        let color: Color =
            switch isGain {
            case true?: .textGain
            case false?: .textLoss
            case nil: .textSecondary
            }
        Text(text)
            .textStyle(.wideChange)
            .foregroundStyle(color)
            .amountLine()
            .padding(.horizontal, Spacing.s8)
            .padding(.vertical, Spacing.s4)
            .background(color.opacity(0.14), in: Capsule())
    }
}

/// The round back button of pushed screens.
struct BackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 36, height: 36)
                .background(Color.fillSecondary, in: Circle())
                .overlay(Circle().stroke(Color.borderGlass, lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Back")
    }
}
