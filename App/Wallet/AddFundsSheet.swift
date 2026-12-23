import DesignSystem
import SwiftUI
import TradingCore

/// Add funds: three amounts, the available after, one button. Simulated USDC. It opens over a screen or over a sheet
/// that needs funds, which keeps what was typed.
struct AddFundsSheet: View {
    let session: HomeModel
    let close: () -> Void

    /// No amount is chosen for the person: the button waits for one.
    @State private var amount: Decimal?
    @State private var write: WriteFlow?

    private static let answerDelay = Duration.milliseconds(900)

    private var available: Decimal { session.account.available }
    private var phase: WriteFlow.Phase { write?.phase ?? .editing }
    private var isUnknown: Bool { phase == .unknown || phase == .stillChecking }

    var body: some View {
        let state = AddFunds.evaluate(amount, available: available)
        VStack(spacing: Spacing.s24) {
            SheetHeader(title: "Add funds", isSending: phase == .submitting, close: close)
            VStack(spacing: Spacing.s4) {
                Text(NumberFormat.wholeOrCents(amount ?? 0))
                    .textStyle(.wideBalance)
                    .foregroundStyle(Color.textPrimary)
                    .contentTransition(.numericText())
                    .accessibilityLabel("Amount, \(NumberFormat.wholeOrCents(amount ?? 0))")
                    .accessibilityIdentifier("addFunds.amount")
                Text(caption(state)).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                    .accessibilityIdentifier("addFunds.available")
            }
            HStack(spacing: Spacing.s8) {
                ForEach(AddFunds.presets, id: \.self, content: chip)
            }
            .disabled(write?.isBusy == true)
            note(state)
            button(state)
        }
        .fittedSheet()
        .interactiveDismissDisabled(phase == .submitting)
        .onDisappear { write?.detach() }
    }

    private func caption(_ state: AddFunds.State) -> String {
        if case .valid(let after) = state { return "\(NumberFormat.dollars(after)) available after" }
        return "\(NumberFormat.dollars(available)) available"
    }

    private func chip(_ preset: Decimal) -> some View {
        SheetChip(title: NumberFormat.wholeOrCents(preset), isSelected: amount == preset) {
            withAnimation(.snappy(duration: 0.2)) { amount = preset }
            if phase == .rejected { write = nil }
        }
    }

    @ViewBuilder private func note(_ state: AddFunds.State) -> some View {
        if case .limitReached(let maximum) = state {
            InlineNote(text: AddFunds.limitMessage(maximum: maximum), identifier: "addFunds.limit")
        } else if phase == .rejected {
            InlineNote(text: write?.resolvedText ?? "Not added. Nothing was charged.", identifier: "addFunds.failed")
        } else if isUnknown {
            InlineNote(
                text: "No answer yet. It may have been added. Follow it in Wallet.", identifier: "addFunds.unknown")
        }
    }

    private func button(_ state: AddFunds.State) -> some View {
        Button {
            if isUnknown { session.showWallet() } else { submit() }
        } label: {
            BusyLabel(title: title, isBusy: phase == .submitting)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!isValid(state) && !isUnknown)
        .allowsHitTesting(phase != .submitting)
        .accessibilityIdentifier("addFunds.confirm")
    }

    private var title: String {
        if isUnknown { return "View wallet" }
        guard let amount else { return "Add funds" }
        switch phase {
        case .submitting: return "Adding \(NumberFormat.wholeOrCents(amount))\u{2026}"
        case .rejected: return "Try again"
        default: return "Add \(NumberFormat.wholeOrCents(amount))"
        }
    }

    private func isValid(_ state: AddFunds.State) -> Bool {
        if case .valid = state { true } else { false }
    }

    private func submit() {
        guard let amount else { return }
        let flow = write ?? WriteFlow(answer: session.addFundsAnswer, session: session, delay: Self.answerDelay)
        write = flow
        flow.submit(
            pending: .addFunds(amount: amount), closeSheet: { close() },
            {
                // The balance rose while it was sent and the amount passes the limit now: the note says what fits.
                if session.addFunds(amount) { close() } else { write = nil }
            })
    }
}

extension View {
    /// Add funds over this screen or sheet.
    func addFundsSheet(isPresented: Binding<Bool>, session: HomeModel) -> some View {
        sheet(isPresented: isPresented) {
            AddFundsSheet(session: session) { isPresented.wrappedValue = false }
        }
    }
}
