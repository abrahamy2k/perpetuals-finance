import DesignSystem
import SwiftUI
import TradingCore

/// Market detail (Figma 1487:2091): price and change, the chart, available to trade, info,
/// recent activity, then Long and Short.
struct MarketDetailView: View {
    let market: LiveMarket
    let available: Decimal
    let activity: [ActivityEntry]
    /// While prices are Stale, Long and Short are off with their line.
    var stale = false
    var lastUpdate = Date()
    let back: () -> Void
    let trade: (Direction) -> Void
    /// Reports the pinned Long and Short row's height, so a confirmation floats 8 pt above it.
    var reportClearance: (CGFloat) -> Void = { _ in }

    private var row: HomeOverview.MarketRow { HomeOverview.row(for: market) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s24) {
                    header
                    if stale { StaleNote(lastUpdate: lastUpdate) }
                    PriceChart(values: TradeDemo.chart(for: market.market))
                        .frame(height: 200)
                        .accessibilityLabel("Price chart, last 24 hours")
                        .accessibilityValue("\(row.changeText)")
                    HStack(spacing: Spacing.s4) {
                        Text("Available to trade:").foregroundStyle(Color.textSecondary)
                        Text(NumberFormat.dollars(available)).foregroundStyle(Color.brandAccentSoft)
                    }
                    .textStyle(.wideLabel)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    Divider().overlay(Color.borderSubtle)
                    info
                    Divider().overlay(Color.borderSubtle)
                    recentActivity
                }
                .padding(.horizontal, Spacing.s16)
                .padding(.bottom, Spacing.s24)
            }
            .scrollIndicators(.hidden)
            .bannerScrollSpace()

            if stale { WritesPausedLine().padding(.horizontal, Spacing.s16) }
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
            HStack(alignment: .center, spacing: Spacing.s12) {
                Text(row.priceText)
                    .textStyle(.wideBalance)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                ChangeChip(text: row.changeText, isGain: row.isGain)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
        .padding(.top, Spacing.s8)
    }

    @ViewBuilder private var info: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            Text("Info").textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
            FigureRow(label: "Max leverage", value: row.leverageText)
            if market.listing.baseAsset == "SOL" {
                let stats = DemoData.solStats
                FigureRow(label: "24h volume", value: NumberFormat.compactDollars(stats.volume24h))
                FigureRow(label: "24h high", value: NumberFormat.price(stats.high24h))
                FigureRow(label: "Open interest", value: NumberFormat.compactDollars(stats.openInterest))
                FigureRow(
                    label: "Funding",
                    value: NumberFormat.fundingPercent(stats.fundingRatePerHour) + " per hour"
                )
            }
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
                Text("No \(market.listing.symbol) activity yet.")
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
            } else {
                ForEach(entries) { HistoryRowView(entry: $0) }
            }
        }
    }
}

/// History row titles, as flows.md §8 words them.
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
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}

/// The 24 hour price line with a soft fill, ending on a dot at the mark.
struct PriceChart: View {
    let values: [Double]
    /// P2 only: gridlines, entry and liquidation (flows.md §5 N). Without it the chart keeps its own fit.
    var references: ChartReferences?

    var body: some View {
        GeometryReader { proxy in
            let points = normalised(in: proxy.size)
            ZStack(alignment: .topLeading) {
                if let references { ChartReferenceLayer(references: references, y: { y($0, in: proxy.size) }) }
                if let last = points.last {
                    if references == nil {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: last.y))
                            path.addLine(to: CGPoint(x: proxy.size.width, y: last.y))
                        }
                        .stroke(Color.borderGlass, lineWidth: 1)
                    }
                    Path { path in
                        path.addLines(points)
                        path.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                        path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.10), Color.white.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    Path { path in path.addLines(points) }
                        .stroke(Color.textPrimary, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    Circle()
                        .fill(Color.textPrimary)
                        .frame(width: 6, height: 6)
                        .position(last)
                }
            }
        }
    }

    /// The vertical position of a price: on the references' domain when set, else the line's own fit.
    private func y(_ value: Double, in size: CGSize) -> CGFloat {
        if let references {
            let low = references.domainLow
            let span = max(references.domainHigh - low, .ulpOfOne)
            return size.height * CGFloat(1 - (value - low) / span)
        }
        guard let low = values.min(), let high = values.max() else { return size.height / 2 }
        let span = max(high - low, .ulpOfOne)
        return size.height * 0.15 + size.height * 0.5 * CGFloat(1 - (value - low) / span)
    }

    /// With references, a right gutter holds the gridline prices, so the line and its dot stay clear of them and
    /// the dot ends whole inside the plot.
    static let labelGutter: CGFloat = 64

    private func normalised(in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let width = references == nil ? size.width * 0.8 : max(0, size.width - Self.labelGutter - 4)
        return values.enumerated().map { index, value in
            CGPoint(x: width * CGFloat(index) / CGFloat(values.count - 1), y: y(value, in: size))
        }
    }
}

/// What the P2 chart reads against: the core's scale, the entry and the liquidation price.
struct ChartReferences: Equatable {
    let scale: ChartScale
    let entry: Decimal
    let liquidation: Decimal
    let direction: Direction
    let isDanger: Bool

    var domainLow: Double { NSDecimalNumber(decimal: scale.domainLow).doubleValue }
    var domainHigh: Double { NSDecimalNumber(decimal: scale.domainHigh).doubleValue }

    /// Added to the chart's summary: `Entry $0.2340. Liquidation $0.2118, 4.3% below the mark.`
    func accessibilitySummary(mark: Decimal) -> String {
        let distance = mark > 0 ? abs(mark - liquidation) / mark : 0
        return "Entry \(NumberFormat.price(entry)). Liquidation "
            + "\(NumberFormat.liquidationPrice(liquidation, direction: direction)), "
            + "\(NumberFormat.riskPercent(distance)) \(direction == .long ? "below" : "above") the mark."
    }
}

/// Gridlines with their prices, the dashed entry and the liquidation line or its edge label (design-system.md §19.3).
/// No new colour: only the liquidation in Danger takes risk/danger.
private struct ChartReferenceLayer: View {
    @Environment(\.dangerColor) private var dangerColor
    let references: ChartReferences
    let y: (Double) -> CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let plot = max(0, width - PriceChart.labelGutter)
            ZStack(alignment: .topLeading) {
                ForEach(references.scale.gridlines, id: \.self) { price in
                    let line = y(NSDecimalNumber(decimal: price).doubleValue)
                    Path { $0.addLines([CGPoint(x: 0, y: line), CGPoint(x: width, y: line)]) }
                        .stroke(Color.borderSubtle, lineWidth: 1)
                    // In the right gutter, where the price line never reaches.
                    Text(NumberFormat.price(price))
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: PriceChart.labelGutter - 4, alignment: .trailing)
                        .offset(x: plot, y: line - 16)
                }
                let entry = y(NSDecimalNumber(decimal: references.entry).doubleValue)
                Path { $0.addLines([CGPoint(x: 0, y: entry), CGPoint(x: plot, y: entry)]) }
                    .stroke(Color.textMuted, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                label("Entry \(NumberFormat.price(references.entry))", color: .textSecondaryStrong)
                    .offset(x: 4, y: entry - 18)
                liquidation(plot: plot, height: proxy.size.height)
            }
        }
        .accessibilityHidden(true)
    }

    /// A reference label on a canvas backing, so no line runs through its words.
    private func label(_ text: String, color: Color) -> some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(color)
            .padding(.horizontal, Spacing.s4)
            .background(Color.bgCanvas.opacity(0.85), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    @ViewBuilder private func liquidation(plot: CGFloat, height: CGFloat) -> some View {
        // risk/danger (heat/500, heat/400 under Increase Contrast) only in Danger; grey otherwise.
        let color = references.isDanger ? dangerColor : Color.textSecondaryStrong
        if let edge = references.scale.edgeLabel {
            label(edge, color: .textSecondaryStrong)
                .offset(x: 4, y: references.direction == .long ? height - 18 : 0)
        } else {
            let line = y(NSDecimalNumber(decimal: references.liquidation).doubleValue)
            Path { $0.addLines([CGPoint(x: 0, y: line), CGPoint(x: plot, y: line)]) }
                .stroke(color, lineWidth: 1)
            // Below a long's line (the price sits above it), above a short's.
            let text =
                "Liquidation \(NumberFormat.liquidationPrice(references.liquidation, direction: references.direction))"
            label(text, color: color)
                .offset(x: 4, y: references.direction == .long ? line + 3 : line - 18)
        }
    }
}
