import DesignSystem
import SwiftUI
import TradingCore

/// The point being read: a line, a mark on the price and a small label with its time. It is also what VoiceOver
/// adjusts, one point at a time.
struct ChartPointLayer: View {
    let reader: ChartReader
    /// What the chart shows when a reading begins.
    let shown: ChartSeries
    let plotter: ChartPlotter
    /// The label carries the price too, where no big price does.
    let showsPrice: Bool

    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// At the most, a character of the label.
    @ScaledMetric(relativeTo: .footnote) private var character: CGFloat = 8.8

    var body: some View {
        ZStack(alignment: .topLeading) {
            ChartTouchSurface(
                move: { reader.move(to: $0, over: shown) },
                tap: { reader.tap(at: $0, over: shown) },
                end: { reader.end() }
            )
            if let point = reader.point {
                drawn(point)
                    .opacity(reader.isOn ? 1 : 0)
                    .animation(fade, value: reader.isOn)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: plotter.size.width, height: plotter.size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChartTouch.name(shown.range))
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction(adjust)
        .accessibilityIdentifier("chart.point")
        .sensoryFeedback(.selection, trigger: reader.lightTicks)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.8), trigger: reader.firmTicks)
        .onDisappear { reader.end() }
    }

    /// In 120 ms, out 180.
    private var fade: Animation? {
        reduceMotion ? nil : .easeOut(duration: reader.isOn ? 0.12 : 0.18)
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment: reader.step(1, over: shown)
        case .decrement: reader.step(-1, over: shown)
        @unknown default: break
        }
    }

    private var spoken: String {
        guard let point = reader.past ?? shown.points.last else { return "" }
        let time = ChartTouch.timeText(point.time, now: Date(), range: shown.range)
        return ChartTouch.spoken(price: price(point), time: time)
    }

    private func price(_ point: PricePoint) -> String {
        NumberFormat.price(PriceHistory.decimal(point.price))
    }

    private func drawn(_ point: PricePoint) -> some View {
        let place = plotter.place(point)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.textMuted)
                .frame(width: 1, height: plotter.size.height)
                .offset(x: place.x - 0.5)
            Circle().fill(Color.textPrimary)
                .frame(width: 10, height: 10)
                .padding(Spacing.s2)
                .background(Color.bgCanvas, in: Circle())
                .offset(x: place.x - 7, y: place.y - 7)
            label(point, at: place)
        }
        .frame(width: plotter.size.width, height: plotter.size.height, alignment: .topLeading)
    }

    /// Beside the point's line, on the side with more room. A price and another day need more than half a plot: near
    /// the middle the label stays inside, over the line, and under the point when that is up there too.
    private func label(_ point: PricePoint, at place: CGPoint) -> some View {
        let time = reader.timeText ?? ""
        let line = showsPrice ? price(point) + " \u{00B7} " + time : time
        let width = plotter.size.width
        let isRight = place.x >= width / 2
        let needed = min(width, CGFloat(line.count) * character + Spacing.s8)
        let room = max(needed, (isRight ? place.x : width - place.x) - 9)
        let isUnder = showsPrice && place.y < plotter.size.height * 0.16
        return words(line, price: price(point), time: time)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textPrimary)
            .amountLine()
            .padding(.horizontal, Spacing.s4)
            .background(Color.bgCanvas.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .frame(width: room, alignment: isRight ? .topTrailing : .topLeading)
            .offset(x: isRight ? 0 : width - room, y: isUnder ? place.y + Spacing.s8 : 0)
    }

    /// On one line. Only at the accessibility sizes the price and its time are one over the other.
    @ViewBuilder private func words(_ line: String, price: String, time: String) -> some View {
        if showsPrice, typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                Text(price)
                Text(time)
            }
        } else {
            Text(line)
        }
    }
}

/// What came after the point dims to 30%: the mask of the line and its fill.
struct ChartDimMask: View {
    let reader: ChartReader
    let plotter: ChartPlotter

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        let point = reader.point.map { plotter.place($0).x } ?? plotter.size.width
        HStack(spacing: 0) {
            Rectangle().frame(width: min(max(0, point), plotter.size.width))
            Rectangle()
                .opacity(reader.isOn ? 0.3 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: reader.isOn ? 0.12 : 0.18), value: reader.isOn)
        }
    }
}

/// The big price of a market. While a point of the chart is being read it is the price at that point and the change is
/// from the start of the range; the chart's label carries the time.
struct MarketPriceView: View {
    let row: HomeOverview.MarketRow
    let reader: ChartReader

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        ZStack {
            figures
                .id(reader.isOn)
                .transition(.opacity)
        }
        .animation(reduceMotion || reader.isOn ? nil : .easeOut(duration: 0.18), value: reader.isOn)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("market.price")
    }

    @ViewBuilder private var figures: some View {
        if typeSize.isAccessibilitySize {
            // Side by side only at full size: a price that had to shrink takes a line of its own instead.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Spacing.s12) {
                    price.fixedSize()
                    change
                }
                VStack(spacing: Spacing.s8) {
                    price.amountLine()
                    change
                }
            }
        } else {
            HStack(alignment: .center, spacing: Spacing.s12) {
                price.amountLine()
                change
            }
        }
    }

    private var priceText: String {
        reader.past.map { NumberFormat.price(PriceHistory.decimal($0.price)) } ?? row.priceText
    }

    private var price: some View {
        Text(priceText)
            .textStyle(.wideBalance)
            .foregroundStyle(Color.textPrimary)
            .accessibilityLabel(
                reader.past == nil
                    ? priceText : ChartTouch.spoken(price: priceText, time: reader.timeText ?? ""))
    }

    @ViewBuilder private var change: some View {
        if reader.past != nil, let index = reader.index, let change = ChartTouch.change(reader.points, at: index) {
            ChangeChip(text: NumberFormat.signedPercent(change), isGain: change == 0 ? nil : change > 0)
        } else {
            ChangeChip(text: row.changeText, isGain: row.isGain)
        }
    }
}
