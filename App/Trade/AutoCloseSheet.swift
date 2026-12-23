import DesignSystem
import SwiftUI
import TradingCore

/// Auto close: one card with a price for each side, and under it its return and its result before fees.
/// On an open position the two lines on the chart set the same prices by hand. Typing one brings the keypad in the
/// chart's place, with the returns that are asked for most.
struct AutoCloseSheet: View {
    typealias Side = AutoCloseSide

    /// What a side holds: the price typed or dragged, or the return a chip asked for, whose price follows it.
    private struct Entry {
        var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 6)
        var chip: Decimal?

        /// A price that was set or dragged: the figures are always those of the price that is shown.
        init(_ price: Decimal?) {
            if let price { input.fill(NumberFormat.fixedPlain(price, scale: NumberFormat.priceScale(for: price))) }
        }

        init(chip: Decimal) { self.chip = chip }
    }

    let basis: AutoCloseBasis
    /// The day's price, to set the lines by hand. Without it the sheet has only its keypad.
    let chart: AutoCloseChartSource?
    let finish: (AutoClose?) -> Void

    private let editing: Bool
    @State private var entries: [Side: Entry]
    @State private var active = Side.takeProfit
    @State private var typing: Bool
    /// What a finger asked of a line last.
    @State private var asked: AutoCloseDrag.Ask?
    @State private var contentHeight: CGFloat = 600
    @Environment(\.pricesStale) private var stale
    @Environment(\.dynamicTypeSize) private var typeSize

    init(
        basis: AutoCloseBasis,
        current: AutoClose,
        chart: AutoCloseChartSource? = nil,
        finish: @escaping (AutoClose?) -> Void
    ) {
        self.basis = basis
        self.chart = chart
        _typing = State(initialValue: chart == nil)
        self.finish = finish
        editing = !current.isEmpty
        _entries = State(initialValue: [
            .takeProfit: Entry(current.takeProfit), .stopLoss: Entry(current.stopLoss),
        ])
    }

    /// The price of a side and its return on margin.
    private func read(_ side: Side) -> (price: Decimal?, ret: Decimal?) {
        guard let entry = entries[side] else { return (nil, nil) }
        if let chip = entry.chip { return (AutoCloseForm.price(forReturn: chip, basis), chip) }
        guard let price = entry.input.value, price > 0 else { return (nil, nil) }
        return (price, AutoCloseForm.returnOnMargin(atPrice: price, basis))
    }

    private var autoClose: AutoClose {
        AutoClose(takeProfit: read(.takeProfit).price, stopLoss: read(.stopLoss).price)
    }

    private func error(_ side: Side) -> String? {
        let issues = AutoCloseForm.issues(autoClose, basis)
        let issue = issues.first { issue in
            switch issue {
            case .takeProfitWrongSide: side == .takeProfit
            case .stopLossWrongSide, .stopLossBeyondLiquidation: side == .stopLoss
            default: false
            }
        }
        guard let issue else { return nil }
        return AutoCloseForm.message(for: issue, basis)
    }

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Auto close") { finish(nil) }
                .overlay(alignment: typeSize.isAccessibilitySize ? .topTrailing : .trailing) { modeLink }
            // At the largest text the sheet is full height and the card scrolls over what sets it.
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) { card }
            if chart != nil {
                Group {
                    if typing {
                        VStack(spacing: Spacing.s8) {
                            chips
                            keypad
                        }
                    } else {
                        lines
                    }
                }
                .frame(height: Self.entryHeight, alignment: .top)
                if stale { WritesPausedLine() }
                buttons
            } else {
                chips
                if stale { WritesPausedLine() }
                buttons
                keypad
            }
        }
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
    }

    /// The chart with its reason, or the chips and the keypad: one height, so the sheet does not move between them.
    private static let entryHeight: CGFloat = 276

    /// Type brings the keypad and its chips, Chart brings the lines back.
    @ViewBuilder private var modeLink: some View {
        if chart != nil {
            TextLink(title: typing ? "Chart" : "Type", identifier: "autoClose.mode") {
                typing.toggle()
                asked = nil
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    @ViewBuilder private var lines: some View {
        if let chart {
            AutoCloseChart(
                basis: basis, values: shownPrices, source: chart, refused: refused, asked: $asked,
                reason: asked.flatMap { dragReason($0.side) } ?? dragReason(.stopLoss)
            ) { side, step in
                entries[side] = Entry(AutoCloseDrag.price(atStep: step, basis))
                active = side
            }
            .disabled(stale)
        }
    }

    private var keypad: some View { Keypad(identifier: "autoClose.key", press: press) }

    private var buttons: some View {
        HStack(spacing: Spacing.s12) {
            if editing {
                Button("Remove", action: Haptics.acting { finish(AutoClose.none) })
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("autoClose.remove")
            }
            Button("Set", action: Haptics.acting { finish(autoClose) })
                .buttonStyle(PrimaryButtonStyle())
                .disabled(autoClose.isEmpty || !AutoCloseForm.issues(autoClose, basis).isEmpty || stale)
                .accessibilityIdentifier("autoClose.set")
        }
    }

    private var refused: Set<Side> { Set(Side.allCases.filter { error($0) != nil }) }

    /// Why a dragged line went no further, at the price of now, or that a stop has no step to rest on.
    private func dragReason(_ side: Side) -> String? {
        guard chart != nil, !typing else { return nil }
        if let asked, asked.side == side, error(side) == nil, let reason = AutoCloseDrag.stop(asked, basis)?.reason {
            return reason
        }
        return side == .stopLoss && AutoCloseDrag.range(side, basis) == nil ? AutoCloseDrag.noStep : nil
    }

    private var shownPrices: [Side: Decimal] {
        var prices: [Side: Decimal] = [:]
        for side in Side.allCases { prices[side] = read(side).price }
        return prices
    }

    /// What is typed after a chip starts afresh.
    private func press(_ key: AmountInput.Key) {
        var entry = entries[active] ?? Entry(nil)
        if entry.chip != nil { entry = Entry(nil) }
        entry.input.press(key)
        entries[active] = entry
    }

    // MARK: The card

    private var card: some View {
        VStack(spacing: 0) {
            row(.takeProfit)
            Rectangle().fill(Color.borderSubtle).frame(height: 1)
            row(.stopLoss)
        }
        .padding(.horizontal, Spacing.s16)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// The price field stands beside its name, or under it and as wide as the card from the largest usual text on.
    private func row(_ side: Side) -> some View {
        let isWide = typeSize >= .xxxLarge
        let layout =
            isWide
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s4))
            : AnyLayout(HStackLayout(spacing: Spacing.s12))
        return VStack(alignment: .trailing, spacing: Spacing.s4) {
            layout {
                Text(side.title)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                field(side).frame(width: isWide ? nil : 148)
            }
            note(side)
        }
        .padding(.vertical, Spacing.s8)
    }

    /// The return and the result, or what is wrong with the price. Its room is always there, so the sheet stays still.
    private func note(_ side: Side) -> some View {
        // At the largest text the reason a line stopped is read here, where it fits.
        let wrong = error(side) ?? (typeSize.isAccessibilitySize ? dragReason(side) : nil)
        return ZStack(alignment: .trailing) {
            Text(" ")
            if let wrong {
                Text(wrong).foregroundStyle(Color.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.6)
            } else {
                let parts = figures(side)
                ViewThatFits(in: .horizontal) {
                    Text(parts.joined(separator: " \u{00B7} ")).lineLimit(1)
                    VStack(alignment: .trailing, spacing: 0) { ForEach(parts, id: \.self) { Text($0) } }
                }
                .foregroundStyle(Color.textSecondary)
                // The field says them.
                .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.trailing)
        .textStyle(.wideCaption)
        .accessibilityIdentifier("autoClose.\(side == .takeProfit ? "tp" : "sl").note")
    }

    private func figures(_ side: Side) -> [String] {
        let values = read(side)
        guard let price = values.price, let ret = values.ret, error(side) == nil else { return [] }
        return AutoCloseForm.figures(at: price, return: ret, basis)
    }

    private func field(_ side: Side) -> some View {
        let price = read(side).price
        let entry = entries[side]
        let isTyped = entry?.chip == nil && entry?.input.isEmpty == false
        let text = isTyped ? entry?.input.display ?? "" : price.map { NumberFormat.price($0) } ?? ""
        let isActive = typing && active == side
        let isWrong = error(side) != nil
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Button {
            active = side
            typing = true
            asked = nil
        } label: {
            Text(text.isEmpty ? "$0.00" : text)
                .textStyle(.wideLabel)
                .foregroundStyle(text.isEmpty ? Color.textMuted : Color.textPrimary)
                .amountLine()
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .trailing)
                .padding(.horizontal, Spacing.s12)
                .background(Color.surfaceGlass, in: shape)
                .overlay(
                    shape.stroke(
                        isWrong ? Color.textPrimary : (isActive ? Color.brandAccent : Color.borderGlass),
                        lineWidth: isWrong || isActive ? 2 : 0.5)
                )
                .contentShape(Rectangle().inset(by: -Spacing.s2))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(
            (["\(side.title) price", text.isEmpty ? "empty" : text] + (error(side).map { [$0] } ?? figures(side)))
                .joined(separator: ", ")
        )
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("autoClose.\(side == .takeProfit ? "tp" : "sl").price")
    }

    // MARK: The chips

    /// The returns asked for most, for the side that is being typed.
    private var chips: some View {
        HStack(spacing: Spacing.s8) {
            ForEach(active == .takeProfit ? AutoCloseForm.takeProfitChips : AutoCloseForm.stopLossChips, id: \.self) {
                chip($0)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(active.title) return")
    }

    private func chip(_ target: Decimal) -> some View {
        let isChosen = entries[active]?.chip == target
        return Button {
            entries[active] = Entry(chip: target)
            asked = nil
        } label: {
            Text(NumberFormat.signedPercent(target).replacingOccurrences(of: ".00", with: ""))
                .textStyle(.labelChip)
                .foregroundStyle(isChosen ? Color.bgCanvas : Color.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background { ChipSurface(isSelected: isChosen) }
                .contentShape(Rectangle().inset(by: -Spacing.s4))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
