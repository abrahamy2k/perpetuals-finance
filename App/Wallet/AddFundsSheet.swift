import DesignSystem
import SwiftUI
import TradingCore

/// W2 Add funds (Figma 1528:4454): presets or the keypad, simulated USDC credited instantly.
/// States: Default, Adding, Added, Limit reached, Failed.
struct AddFundsSheet: View {
    let available: Decimal
    let fails: Bool
    let add: (Decimal) -> Void
    let close: () -> Void
    /// Opens the Wallet, where an add with no answer shows as Pending.
    let viewWallet: () -> Void
    /// `-add-funds-unknown`: no answer, so the add is handed to the account and shows in Wallet as Pending.
    var unknown = false
    var pending: (Decimal) -> Void = { _ in }

    @State private var input: AmountInput
    @State private var isUnknown = false
    @State private var isAdding = false
    @State private var failed = false
    @State private var contentHeight: CGFloat = 520
    @Environment(\.dynamicTypeSize) private var typeSize

    init(
        available: Decimal,
        fails: Bool,
        add: @escaping (Decimal) -> Void,
        close: @escaping () -> Void,
        viewWallet: @escaping () -> Void,
        unknown: Bool = false,
        pending: @escaping (Decimal) -> Void = { _ in }
    ) {
        self.unknown = unknown
        self.pending = pending
        self.available = available
        self.fails = fails
        self.add = add
        self.close = close
        self.viewWallet = viewWallet
        // No preset is selected: the primary waits for a chosen amount (flows.md §5 H).
        _input = State(initialValue: AmountInput())
    }

    /// Over any screen of the visit, with the answers its launch asked for.
    init(model: HomeModel, close: @escaping () -> Void, viewWallet: @escaping () -> Void) {
        self.init(
            available: model.account.available, fails: model.addFundsFails,
            add: { if model.addFunds($0) { close() } }, close: close, viewWallet: viewWallet,
            unknown: model.addFundsUnknown, pending: { model.beginPending(.addFunds(amount: $0)) })
    }

    var body: some View {
        let state = AddFunds.evaluate(input.value, available: available)
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Add funds", canClose: !isAdding, close: close)
            VStack(spacing: Spacing.s4) {
                Text(input.display)
                    .textStyle(.wideBalance)
                    .foregroundStyle(Color.textPrimary)
                    .amountLine()
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("addFunds.amount")
                switch state {
                case .valid(let after):
                    Text("Available after: \(NumberFormat.dollars(after))")
                        .textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                case .limitReached(let maximum):
                    Text(AddFunds.limitMessage(maximum: maximum))
                        .textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("addFunds.limit")
                case .empty:
                    Text("\(NumberFormat.dollars(available)) available").textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                }
            }
            HStack(spacing: Spacing.s8) {
                ForEach(AddFunds.presets, id: \.self) { preset in
                    let selected = input.value == preset
                    Button {
                        input.clear()
                        input.paste(NumberFormat.fixedPlain(preset, scale: 0))
                        failed = false
                    } label: {
                        Text(NumberFormat.wholeOrCents(preset))
                            .textStyle(.labelChip)
                            .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                            .padding(.horizontal, Spacing.s16)
                            .frame(minHeight: 36)
                            .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            if isUnknown {
                Text(
                    "We could not confirm this. The funds may have been added. Checking your balance. "
                        + "You can close this. It stays in Wallet as Pending until it clears."
                )
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("addFunds.unknown")
            }
            if failed {
                Text("Not added. Nothing was charged. Try again.")
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityIdentifier("addFunds.failed")
            }
            Button {
                if isUnknown { return viewWallet() }
                guard case .valid = state, let amount = input.value else { return }
                Task { await submit(amount) }
            } label: {
                HStack(spacing: Spacing.s8) {
                    if isAdding { ProgressView().tint(Color.textPrimary) }
                    Text(buttonTitle)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!isValid(state) && !isUnknown)
            .allowsHitTesting(!isAdding)
            .accessibilityIdentifier("addFunds.confirm")
            Keypad(identifier: "addFunds.key") { key in
                input.press(key)
                failed = false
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
        .interactiveDismissDisabled(isAdding)
    }

    private var buttonTitle: String {
        if isUnknown { return "View wallet" }
        guard let value = input.value, value > 0 else { return "Add funds" }
        let amount = NumberFormat.wholeOrCents(value)
        if isAdding { return "Adding \(amount)\u{2026}" }
        if failed { return "Try again" }
        return "Add \(amount)"
    }

    private func isValid(_ state: AddFunds.State) -> Bool {
        if case .valid = state { return true }
        return false
    }

    private func submit(_ amount: Decimal) async {
        isAdding = true
        try? await Task.sleep(for: .milliseconds(700))
        isAdding = false
        if fails && !failed {
            failed = true
            return
        }
        if unknown {
            isUnknown = true
            pending(amount)
            return
        }
        add(amount)
    }
}
