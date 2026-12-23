import DesignSystem
import SwiftUI
import TradingCore

/// Auto close: each side takes a price or a return on margin, linked.
/// Chips set the return. The dollar result shows "before fees" once the size is known.
/// On an open position the two lines on the chart say the same thing by hand, in the keypad's place.
struct AutoCloseSheet: View {
    typealias Side = AutoCloseSide

    enum Source: Hashable {
        case price
        case returnOnMargin
    }

    struct Field: Hashable {
        let side: Side
        let source: Source
    }

    let basis: AutoCloseBasis
    /// The day's price, to set the lines by hand. Without it the sheet has only its keypad.
    let chart: AutoCloseChartSource?
    let finish: (AutoClose?) -> Void

    private let editing: Bool
    @State private var inputs: [Side: (source: Source, input: AmountInput)]
    @State private var active = Field(side: .takeProfit, source: .price)
    @State private var typing: Bool
    /// What a finger asked of a line last.
    @State private var asked: AutoCloseDrag.Ask?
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
        _inputs = State(initialValue: [
            .takeProfit: Self.typed(current.takeProfit), .stopLoss: Self.typed(current.stopLoss),
        ])
    }

    /// A price that was set or dragged: the figures are always those of the price that is shown.
    private static func typed(_ price: Decimal?) -> (source: Source, input: AmountInput) {
        var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 6)
        if let price { input.fill(NumberFormat.fixedPlain(price, scale: NumberFormat.priceScale(for: price))) }
        return (.price, input)
    }

    /// The side's price and return, one typed and one derived.
    private func read(_ side: Side) -> (price: Decimal?, ret: Decimal?) {
        guard let entry = inputs[side], let value = entry.input.value, value > 0 else { return (nil, nil) }
        switch entry.source {
        case .price:
            return (value, AutoCloseForm.returnOnMargin(atPrice: value, basis))
        case .returnOnMargin:
            let ret = side == .stopLoss ? -value / 100 : value / 100
            return (AutoCloseForm.price(forReturn: ret, basis), ret)
        }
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
            ScrollView {
                VStack(spacing: Spacing.s24) {
                    section(.takeProfit, title: "Take profit", chips: AutoCloseForm.takeProfitChips)
                    section(.stopLoss, title: "Stop loss", chips: AutoCloseForm.stopLossChips)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if stale { WritesPausedLine() }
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
            entry
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .presentationDetents([.large])
        .sheetMaterial(scrolls: true)
        .presentationCornerRadius(Radius.sheet)
    }

    private var isTyping: Bool { typing || chart == nil }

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

    @ViewBuilder private var entry: some View {
        if let chart, !typing {
            AutoCloseChart(
                basis: basis, values: shownPrices, source: chart, refused: refused, asked: $asked,
                reason: asked.flatMap { dragReason($0.side) } ?? dragReason(.stopLoss)
            ) { side, step in
                inputs[side] = Self.typed(AutoCloseDrag.price(atStep: step, basis))
                active = Field(side: side, source: .price)
            }
            .disabled(stale)
        } else {
            Keypad(identifier: "autoClose.key", press: press)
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

    private func press(_ key: AmountInput.Key) {
        var entry = inputs[active.side] ?? (.price, AmountInput())
        if entry.source != active.source {
            entry = (
                active.source, AmountInput(maxIntegerDigits: 7, maxFractionDigits: active.source == .price ? 6 : 2)
            )
        }
        entry.input.press(key)
        inputs[active.side] = entry
    }

    /// A chip sets the return.
    private func choose(_ target: Decimal, _ side: Side) {
        var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 2)
        input.fill(NumberFormat.fixedPlain(abs(target) * 100, scale: 0))
        inputs[side] = (.returnOnMargin, input)
        active = Field(side: side, source: .returnOnMargin)
        asked = nil
    }

    private func section(_ side: Side, title: String, chips: [Decimal]) -> some View {
        let values = read(side)
        // At the largest text sizes the reason a line stopped is read here, where it fits.
        let error = error(side)
        let note = error ?? (typeSize.isAccessibilitySize ? dragReason(side) : nil)
        let result = values.price.flatMap { note == nil ? AutoCloseForm.result(at: $0, basis) : nil }
        return VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer()
                if isTyping {
                    Text("Chips set the return on margin").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                }
            }
            HStack(spacing: Spacing.s12) {
                field(Field(side: side, source: .price), label: "\(title) price", isError: error != nil)
                field(Field(side: side, source: .returnOnMargin), label: "Return", isError: false)
            }
            Group {
                if let note {
                    Label(note, systemImage: "exclamationmark.circle").foregroundStyle(Color.textPrimary)
                } else if let result, let price = values.price {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(result)
                            Spacer()
                            Text("At \(NumberFormat.price(price))")
                        }
                        VStack(alignment: .leading, spacing: Spacing.s2) {
                            Text(result)
                            Text("At \(NumberFormat.price(price))").amountLine()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(Color.textSecondary)
                } else {
                    Text(" ")
                }
            }
            .textStyle(.wideCaption)
            .accessibilityIdentifier("autoClose.\(side == .takeProfit ? "tp" : "sl").note")
            // The chips come with the keypad. The lines take their room.
            HStack(spacing: Spacing.s8) {
                ForEach(isTyping ? chips : [], id: \.self) { target in
                    let selected = inputs[side]?.source == .returnOnMargin && values.ret == target
                    Button {
                        choose(target, side)
                    } label: {
                        Text(NumberFormat.signedPercent(target).replacingOccurrences(of: ".00", with: ""))
                            .textStyle(.labelChip)
                            .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                            .padding(.horizontal, Spacing.s12)
                            .frame(minWidth: 52, minHeight: 36)
                            .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func field(_ field: Field, label: String, isError: Bool) -> some View {
        let values = read(field.side)
        let entry = inputs[field.side]
        let text: String = {
            if let entry, entry.source == field.source {
                if entry.input.isEmpty { return "" }
                if field.source == .price { return entry.input.display }
                return (field.side == .stopLoss ? NumberFormat.minusSign : "+") + entry.input.text + "%"
            }
            if field.source == .price { return values.price.map { NumberFormat.price($0) } ?? "" }
            return values.ret.map { NumberFormat.signedPercent($0) } ?? ""
        }()
        let isActive = typing && active == field
        return VStack(alignment: .leading, spacing: Spacing.s4) {
            Text(label).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            Button {
                active = field
                typing = true
                asked = nil
            } label: {
                Text(text.isEmpty ? (field.source == .price ? "$0.00" : "0%") : text)
                    .textStyle(.wideLabel)
                    .foregroundStyle(text.isEmpty ? Color.textMuted : Color.textPrimary)
                    .amountLine()
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .padding(.horizontal, Spacing.s12)
                    .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            .stroke(
                                isError ? Color.textPrimary : (isActive ? Color.brandAccent : Color.borderGlass),
                                lineWidth: isError || isActive ? 2 : 0.5
                            )
                    }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("\(label), \(text.isEmpty ? "empty" : text)")
            .accessibilityAddTraits(isActive ? .isSelected : [])
            .accessibilityIdentifier(
                "autoClose.\(field.side == .takeProfit ? "tp" : "sl").\(field.source == .price ? "price" : "return")")
        }
    }
}
