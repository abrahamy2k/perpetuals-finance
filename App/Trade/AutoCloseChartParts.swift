import DesignSystem
import SwiftUI
import TradingCore

/// What the lines are read against and never move: the day's price, the entry and liquidation. The one a line runs into
/// lights while the finger asks for more.
struct AutoCloseBackdrop: View {
    let basis: AutoCloseBasis
    let source: AutoCloseChartSource
    let scale: AutoCloseScale
    let against: AutoCloseDrag.Limit?
    /// The words of the lines that are moved.
    let words: [AutoCloseLayout.Words]
    let size: CGSize

    @State private var entryWidth: CGFloat = 0
    @State private var liquidationWidth: CGFloat = 0

    @Environment(\.dangerColor) private var dangerColor
    @Environment(\.reducesMotion) private var reduceMotion

    /// The price ends where the grips begin.
    private var plotWidth: CGFloat { max(0, size.width - AutoCloseChart.grips) }

    private func y(_ price: Decimal) -> CGFloat { CGFloat(scale.share(ofPrice: price)) * size.height }

    private var entry: Decimal { basis.entryPrice ?? basis.referencePrice }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { $0.addLines(pricePath) }
                .stroke(Color.brandAccent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            rule(at: y(entry), color: .textSecondaryStrong, dash: [4, 4])
            rule(at: y(basis.liquidationPrice), color: liquidationColor, dash: [])
                .opacity(against == .liquidation ? 1 : 0.6)
            Circle()
                .fill(Color.textPrimary)
                .frame(width: 6, height: 6)
                .overlay(Circle().stroke(Color.textMuted, lineWidth: against == .current ? 4 : 0).padding(-2))
                .offset(x: plotWidth - 3, y: y(basis.referencePrice) - 3)
            labels
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: against)
        // Inside the plot, so they keep their size: the same figures are above, and VoiceOver reads the lines.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var liquidationColor: Color { source.isDanger ? dangerColor : .textPrimary }

    /// The day's price at its true size: almost flat, beside how far the lines are.
    private var pricePath: [CGPoint] {
        guard let first = source.points.first?.time, let last = source.points.last?.time, last > first else {
            return []
        }
        let span = last.timeIntervalSince(first)
        return source.points.map { point in
            CGPoint(
                x: CGFloat(point.time.timeIntervalSince(first) / span) * plotWidth,
                y: CGFloat(scale.share(ofPrice: point.price)) * size.height)
        }
    }

    private func rule(at y: CGFloat, color: Color, dash: [CGFloat]) -> some View {
        Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]) }
            .stroke(color, style: StrokeStyle(lineWidth: 1, dash: dash))
    }

    @ViewBuilder private var labels: some View {
        let isLong = basis.direction == .long
        let entryY = y(entry)
        // On the side of the entry the price is not on.
        let entryTop = y(basis.referencePrice) <= entryY ? entryY + 2 : entryY - 18
        label("Entry \(NumberFormat.price(entry))", color: .textSecondaryStrong) { entryWidth = $0 }
            .modifier(GivesWay(isCovered: isCovered(top: entryTop, width: entryWidth)))
            .offset(x: Spacing.s12, y: entryTop)
        if basis.liquidationPrice > 0 {
            let top = y(basis.liquidationPrice) + (isLong ? 2 : -18)
            label(
                "Liquidation \(NumberFormat.liquidationPrice(basis.liquidationPrice, direction: basis.direction))",
                color: source.isDanger ? dangerColor : (against == .liquidation ? .textPrimary : .textSecondaryStrong)
            ) { liquidationWidth = $0 }
            .modifier(GivesWay(isCovered: isCovered(top: top, width: liquidationWidth)))
            .offset(x: Spacing.s12, y: top)
        }
    }

    private func isCovered(top: CGFloat, width: CGFloat) -> Bool {
        width > 0
            && AutoCloseLayout.isCovered(top: Double(top), right: Double(Spacing.s12 + width), by: words)
    }

    private func label(_ text: String, color: Color, width: @escaping (CGFloat) -> Void) -> some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(color)
            .amountLine()
            .padding(.trailing, Spacing.s4)
            .background(Color.bgRaised)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width($0) }
    }
}

/// The words of a reference go while they would run into those of a line. Its own line stays.
private struct GivesWay: ViewModifier {
    let isCovered: Bool
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isCovered ? 0 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isCovered)
    }
}

/// One line with its name, its estimate and its grip. Before it is set there is no line, only the grip where it waits.
struct AutoCloseLine: View {
    let side: AutoCloseSide
    let isSet: Bool
    /// The price has gone past it: it is quieter and says no figure, since its field says why.
    let isRefused: Bool
    /// From the line to its grip, which moves away from the other one. Nil when there is no step to rest on.
    let gripOffset: CGFloat?
    /// `+$52.51`, an estimate before fees.
    let result: String?
    let isHeld: Bool
    let labelAbove: Bool
    let width: CGFloat
    let y: CGFloat
    let reportWords: (CGFloat) -> Void

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .trailing) {
            if isSet { Rectangle().fill(Color.textPrimary).opacity(isRefused ? 0.6 : 1).frame(width: width, height: 1) }
            label
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { reportWords($0) }
                .offset(x: -AutoCloseChart.grips, y: labelAbove ? -11 : 11)
            if let gripOffset { grip.padding(.trailing, Spacing.s12).offset(y: gripOffset) }
        }
        .frame(width: width, height: 44, alignment: .trailing)
        .offset(y: y - 22)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: [y, gripOffset ?? 0])
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private var label: some View {
        HStack(spacing: 6) {
            Text(side.title)
            if isSet, let result { Text(result) }
        }
        .textStyle(.wideCaption)
        .foregroundStyle(isSet && !isRefused ? Color.textPrimary : Color.textSecondaryStrong)
        .amountLine()
        .padding(.leading, 6)
        .background(Color.bgRaised.opacity(0.9))
    }

    private var grip: some View {
        VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in
                Rectangle().fill(isSet ? Color.bgCanvas : Color.textSecondaryStrong).frame(width: 12, height: 1)
            }
        }
        .frame(width: 40, height: 24)
        .background(Capsule().fill(isSet ? Color.textPrimary : Color.bgRaised))
        .overlay(Capsule().stroke(Color.textSecondaryStrong, lineWidth: isSet ? 0 : 1))
        .scaleEffect(isHeld && !reduceMotion ? 1.12 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isHeld)
    }
}
