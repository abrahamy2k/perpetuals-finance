import DesignSystem
import SwiftUI
import TradingCore

/// Auto close: one price for each side in a grouped card. The chips under it set the active side by its return on
/// margin. A side with a price says its return and result; a price on the wrong side says where it has to be.
struct AutoCloseSheet: View {
    typealias Side = AutoCloseSide

    enum Source: Hashable {
        case price
        case returnOnMargin
    }

    let basis: AutoCloseBasis
    /// The day's price of an open position: with it the two prices are lines on a chart, moved by hand.
    let points: [PricePoint]
    let isDanger: Bool
    let finish: (AutoClose?) -> Void

    private let editing: Bool
    @State private var inputs: [Side: (source: Source, input: AmountInput)]
    @State private var active = Side.takeProfit
    /// What the keypad types: the side's price, or its return once a chip has set it.
    @State private var kind = Source.price
    /// One place, two ways to say the same thing: the lines, or the keypad once a field is touched.
    @State private var isTyping: Bool
    /// The sheet stands on its content, so it grows by a line when a side gets its note.
    @State private var contentHeight: CGFloat = 560
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.sheetRoom) private var room
    @Environment(\.pricesStale) private var stale

    init(
        basis: AutoCloseBasis,
        current: AutoClose,
        points: [PricePoint] = [],
        isDanger: Bool = false,
        finish: @escaping (AutoClose?) -> Void
    ) {
        self.basis = basis
        self.points = points
        self.isDanger = isDanger
        _isTyping = State(initialValue: points.isEmpty)
        self.finish = finish
        editing = !current.isEmpty
        _inputs = State(
            initialValue: [
                .takeProfit: (.price, Self.input(current.takeProfit)),
                .stopLoss: (.price, Self.input(current.stopLoss)),
            ])
    }

    /// A price that is set or placed, with every decimal it is shown with and any more it was typed with.
    private static func input(_ price: Decimal?) -> AmountInput {
        var input = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 6)
        if let price { input.fill(price, scale: min(6, max(NumberFormat.priceScale(for: price), -price.exponent))) }
        return input
    }

    private static let returnInput = AmountInput(maxIntegerDigits: 5, maxFractionDigits: 2)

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
        return issue.flatMap { AutoCloseForm.message(for: $0, basis) }
    }

    /// What stands under a side: the error, or `+50% · +$35.03 before fees`. Nothing for an empty side.
    private func note(_ side: Side) -> String? {
        if let error = error(side) { return error }
        let values = read(side)
        guard let price = values.price, let ret = values.ret else { return nil }
        return [AutoCloseForm.returnText(ret), AutoCloseForm.result(at: price, basis)]
            .compactMap(\.self).joined(separator: " \u{00B7} ")
    }

    /// Too tall for the phone at this text size: the figures scroll and the buttons stay.
    private var scrolls: Bool { typeSize.isAccessibilitySize || contentHeight > room }

    var body: some View {
        Group {
            if scrolls {
                VStack(spacing: Spacing.s16) {
                    header
                    ScrollView { fields }.scrollBounceBehavior(.basedOnSize)
                    controls
                }
                .padding(.bottom, Spacing.s8)
            } else {
                VStack(spacing: Spacing.s16) {
                    header
                    fields
                    controls
                }
                .padding(.bottom, Spacing.s8)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    contentHeight = ceil($0)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .padding(.horizontal, Spacing.s16)
        .presentationDetents([scrolls ? .large : .height(contentHeight)])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }

    private var header: some View {
        SheetHeader(title: "Auto close", action: modeLink) { finish(nil) }.padding(.top, Spacing.s16)
    }

    private var modeLink: TextLink? {
        guard !points.isEmpty else { return nil }
        return TextLink(title: isTyping ? "Chart" : "Type", identifier: "autoClose.mode") { isTyping.toggle() }
    }

    private var fields: some View {
        VStack(spacing: Spacing.s8) {
            VStack(spacing: 0) {
                row(.takeProfit)
                row(.stopLoss)
            }
            .padding(.horizontal, Spacing.s16)
            .background(Color.surfaceQuiet, in: card)
            .overlay(card.strokeBorder(Color.glassRim, lineWidth: 0.5))
            if isTyping { chips } else { chart.padding(.top, Spacing.s8) }
        }
    }

    private var chart: some View {
        AutoCloseChart(
            basis: basis, autoClose: autoClose, refused: Set(Side.allCases.filter { error($0) != nil }),
            points: points, isDanger: isDanger
        ) { side, price in
            inputs[side] = (.price, Self.input(price))
            active = side
            kind = .price
        }
        .disabled(stale)
    }

    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.card, style: .continuous) }

    @ViewBuilder private var controls: some View {
        // Where there is a chart the keypad takes its place, over the buttons, so these never move.
        if isTyping, !points.isEmpty { keypad }
        if stale { WritesPausedLine() }
        HStack(spacing: Spacing.s12) {
            if editing {
                Button("Remove") { finish(AutoClose.none) }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(stale)
                    .accessibilityIdentifier("autoClose.remove")
            }
            Button("Set") { finish(autoClose) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(autoClose.isEmpty || !AutoCloseForm.issues(autoClose, basis).isEmpty || stale)
                .accessibilityIdentifier("autoClose.set")
        }
        if points.isEmpty { keypad }
    }

    private var keypad: some View {
        Keypad(identifier: "autoClose.key", typed: inputs[active]?.input.display ?? "") { key in
            // Typing into the other figure of a side starts that figure afresh.
            var input = kind == .price ? Self.input(nil) : Self.returnInput
            if let entry = inputs[active], entry.source == kind { input = entry.input }
            input.press(key)
            inputs[active] = (kind, input)
        }
    }

    private func row(_ side: Side) -> some View {
        let note = note(side)
        return VStack(alignment: .trailing, spacing: Spacing.s4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) {
                    title(side).fixedSize()
                    Spacer(minLength: 0)
                    field(side).frame(width: 148)
                }
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    title(side)
                    field(side)
                }
            }
            if let note {
                Text(note)
                    .textStyle(.wideCaption)
                    .foregroundStyle(error(side) == nil ? Color.textMuted : Color.textSecondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("autoClose.\(side.key).note")
            }
        }
        .padding(.vertical, Spacing.s8)
    }

    private func title(_ side: Side) -> some View {
        Text(side.title).textStyle(.wideLabel).foregroundStyle(Color.textPrimary).accessibilityHidden(true)
    }

    private func field(_ side: Side) -> some View {
        let text: String = {
            guard let entry = inputs[side], !entry.input.isEmpty else { return "" }
            if entry.source == .price { return entry.input.display }
            return read(side).price.map { NumberFormat.price($0) } ?? ""
        }()
        let isActive = isTyping && active == side
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Button {
            active = side
            kind = .price
            isTyping = true
        } label: {
            Text(text.isEmpty ? "$0.00" : text)
                .textStyle(.wideLabel)
                .monospacedDigit()
                .foregroundStyle(text.isEmpty ? Color.textMuted : Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, Spacing.s12)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .trailing)
                .background(Color.surfaceNote, in: shape)
                .overlay(shape.strokeBorder(isActive ? Color.brandAccent : .clear, lineWidth: 2))
                // 44 pt to the finger, 40 to the eye.
                .contentShape(Rectangle().inset(by: -2))
        }
        .buttonStyle(.press)
        .accessibilityLabel("\(side.title) price, \(text.isEmpty ? "empty" : text)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("autoClose.\(side.key).price")
    }

    /// The returns of the active side.
    private var chips: some View {
        let ret = inputs[active]?.source == .returnOnMargin ? read(active).ret : nil
        let targets = active == .takeProfit ? AutoCloseForm.takeProfitChips : AutoCloseForm.stopLossChips
        return HStack(spacing: Spacing.s8) {
            ForEach(targets, id: \.self) { target in
                let selected = ret == target
                Button {
                    var input = Self.returnInput
                    input.fill(abs(target) * 100, scale: 0)
                    inputs[active] = (.returnOnMargin, input)
                    kind = .returnOnMargin
                } label: {
                    Text(AutoCloseForm.returnText(target))
                        .textStyle(.labelChip)
                        .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, Spacing.s8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceGlass))
                        .overlay(Capsule().strokeBorder(selected ? .clear : Color.borderGlass, lineWidth: 1))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(active.title) return")
    }
}
