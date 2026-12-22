import DesignSystem
import SwiftUI
import TradingCore

/// T3 Auto close (flows.md §6 and §8): each side takes a price or a return on margin, linked.
/// Chips set the return. The dollar result shows "before fees" once the size is known.
struct AutoCloseSheet: View {
    enum Side: Hashable {
        case takeProfit
        case stopLoss
    }

    enum Source: Hashable {
        case price
        case returnOnMargin
    }

    struct Field: Hashable {
        let side: Side
        let source: Source
    }

    let basis: AutoCloseBasis
    let finish: (AutoClose?) -> Void

    private let editing: Bool
    @State private var inputs: [Side: (source: Source, input: AmountInput)]
    @State private var active = Field(side: .takeProfit, source: .price)
    @Environment(\.pricesStale) private var stale

    init(basis: AutoCloseBasis, current: AutoClose, finish: @escaping (AutoClose?) -> Void) {
        self.basis = basis
        self.finish = finish
        editing = !current.isEmpty
        func start(_ price: Decimal?) -> (source: Source, input: AmountInput) {
            var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 6)
            if let price { input.paste(NumberFormat.fixedPlain(price, scale: NumberFormat.priceScale(for: price))) }
            return (.price, input)
        }
        _inputs = State(initialValue: [.takeProfit: start(current.takeProfit), .stopLoss: start(current.stopLoss)])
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
        guard let issue, let price = read(side).price else { return nil }
        return AutoCloseForm.message(for: issue, basis, at: price)
    }

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Auto close") { finish(nil) }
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
            Keypad(identifier: "autoClose.key") { key in
                var entry = inputs[active.side] ?? (.price, AmountInput())
                if entry.source != active.source {
                    entry = (
                        active.source,
                        AmountInput(maxIntegerDigits: 7, maxFractionDigits: active.source == .price ? 6 : 2)
                    )
                }
                entry.input.press(key)
                inputs[active.side] = entry
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .presentationDetents([.large])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }

    private func section(_ side: Side, title: String, chips: [Decimal]) -> some View {
        let values = read(side)
        let error = error(side)
        let result = values.price.flatMap { error == nil ? AutoCloseForm.result(at: $0, basis) : nil }
        return VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).textStyle(.wideSection).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Chips set the return on margin").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            }
            HStack(spacing: Spacing.s12) {
                field(Field(side: side, source: .price), label: "\(title) price", isError: error != nil)
                field(Field(side: side, source: .returnOnMargin), label: "Return", isError: false)
            }
            Group {
                if let error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(Color.textPrimary)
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
            HStack(spacing: Spacing.s8) {
                ForEach(chips, id: \.self) { target in
                    let selected = inputs[side]?.source == .returnOnMargin && values.ret == target
                    Button {
                        var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 2)
                        input.paste(NumberFormat.fixedPlain(abs(target) * 100, scale: 0))
                        inputs[side] = (.returnOnMargin, input)
                        active = Field(side: side, source: .returnOnMargin)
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
        let isActive = active == field
        return VStack(alignment: .leading, spacing: Spacing.s4) {
            Text(label).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            Button {
                active = field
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
