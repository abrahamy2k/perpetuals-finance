import DesignSystem
import SwiftUI
import TradingCore

/// The Send USDC sheet: Amount, Address and Review on fitted detents (Figma 1667:8508). With nothing available it
/// offers Add funds, over itself. Late prices do not stop it: a send does not depend on them.
struct SendSheet: View {
    @Bindable var model: SendModel
    let close: () -> Void
    let finished: (SendOutcome, SendQuote) -> Void
    let session: HomeModel
    /// Leaves for Wallet, where an Add funds with no answer waits.
    let showWallet: () -> Void

    @State private var addingFunds = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var detent: PresentationDetent {
        if typeSize.isAccessibilitySize { return .large }
        switch model.step {
        case .amount: return .height(590)
        case .address: return .height(model.duplicateNotice == nil ? 500 : 560)
        // Taller by the notice when the balance falls below the send.
        case .review: return .height(model.canSend ? 470 : 534)
        }
    }

    var body: some View {
        VStack(spacing: Spacing.s24) {
            SheetHeader(
                title: model.step == .review ? "Review send" : "Send USDC", canClose: !model.isSending, close: close)
            switch model.step {
            case .amount: SendAmountStep(model: model, addFunds: { addingFunds = true })
            case .address: SendAddressStep(model: model)
            case .review: SendReviewStep(model: model, finished: finished)
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(.snappy, value: model.step)
        .presentationDetents([detent])
        .sheetMaterial(isSending: model.isSending)
        .presentationCornerRadius(Radius.sheet)
        .interactiveDismissDisabled(model.isSending)
        .sheet(isPresented: $addingFunds) {
            AddFundsSheet(
                model: session, close: { addingFunds = false },
                viewWallet: {
                    addingFunds = false
                    showWallet()
                })
        }
    }
}

// MARK: - Amount

private struct SendAmountStep: View {
    let model: SendModel
    let addFunds: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: Spacing.s16) {
            // At accessibility sizes the text scrolls above Continue and the keypad, so none of it is cut.
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) { VStack(spacing: Spacing.s16) { amount } }

            Group {
                if model.maximum > 0 {
                    Button("Continue", action: model.continueFromAmount)
                        .disabled(!model.amountState.canContinue)
                } else {
                    Button("Add funds", action: addFunds)
                        .accessibilityIdentifier("send.addFunds")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, Spacing.s8)

            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Keypad(press: model.press)
        }
    }

    @ViewBuilder private var amount: some View {
        VStack(spacing: Spacing.s4) {
            Text(model.input.display)
                .textStyle(.wideBalance)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .accessibilityLabel("Amount, \(model.input.display)")
                .accessibilityIdentifier("send.amount")
            Text("\(NumberFormat.dollars(model.available)) available")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("send.available")
        }

        Button(action: model.selectMax) {
            Text("Max")
                .textStyle(.labelChip)
                .foregroundStyle(model.isMaxSelected ? Color.bgCanvas : Color.textPrimary)
                .padding(.horizontal, Spacing.s16)
                .frame(minHeight: 32)
                .background(Capsule().fill(model.isMaxSelected ? Color.brandAccentSoft : Color.fillSecondary))
                .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(model.maximum <= 0)
        .accessibilityAddTraits(model.isMaxSelected ? .isSelected : [])

        if model.isMaxSelected {
            Text(SendRules.feeLine)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
        } else if let message = model.amountState.message(available: model.available) {
            Label {
                Text(message).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle")
            }
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textPrimary)
            .padding(Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .accessibilityIdentifier("send.amount.message")
        }
    }
}

// MARK: - Address

private struct SendAddressStep: View {
    @Bindable var model: SendModel

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s16) {
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(alignment: .leading, spacing: Spacing.s16) { address }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if let notice = model.duplicateNotice {
                InlineNotice(text: notice, identifier: "send.duplicate")
            }
            Button("Continue", action: model.continueFromAddress)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.addressState.address == nil || model.duplicateNotice != nil)
        }
    }

    @ViewBuilder private var address: some View {
        Text(model.input.value.map { NumberFormat.dollars($0) } ?? "")
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity)

        AddressField(text: $model.addressText, state: model.addressState)

        Text(
            "Send only to an address that accepts USDC on Arbitrum, or the funds can be lost. "
                + "Sends cannot be reversed."
        )
        .textStyle(.wideLabel)
        .foregroundStyle(Color.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
    }
}

// MARK: - Review

private struct SendReviewStep: View {
    let model: SendModel
    let finished: (SendOutcome, SendQuote) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let quote = model.quote {
            VStack(spacing: Spacing.s16) {
                ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                    VStack(spacing: Spacing.s16) { figures(quote) }
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                // The balance fell below this send while it was open: the same line as on the amount.
                if !model.canSend, !model.isSending, let message = model.amountState.message(available: model.available)
                {
                    InlineNotice(text: message, identifier: "send.review.message")
                }
                Button {
                    Task {
                        if let outcome = await model.send() { finished(outcome, quote) }
                    }
                } label: {
                    if model.isSending {
                        HStack(spacing: Spacing.s8) {
                            ProgressView().tint(Color.textPrimary)
                            Text("Sending\u{2026}")
                        }
                    } else {
                        Text(quote.sendTitle)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canSend && !model.isSending)
                .allowsHitTesting(!model.isSending)
                .accessibilityIdentifier("send.submit")
            }
        }
    }

    @ViewBuilder private func figures(_ quote: SendQuote) -> some View {
        VStack(spacing: Spacing.s4) {
            Text(NumberFormat.wholeOrCents(quote.amount))
                .textStyle(.wideBalance)
                .foregroundStyle(Color.textPrimary)
                .amountLine()
            Text(SendRules.network)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
        }
        .accessibilityElement(children: .combine)

        VStack(spacing: Spacing.s12) {
            // Whole, to be checked against where it came from.
            FigureRow(label: "To", value: quote.address.text)
            FigureRow(label: "Network fee", value: NumberFormat.dollars(quote.fee))
            FigureRow(label: "Total", value: NumberFormat.dollars(quote.total))
        }
        .padding(Spacing.s16)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}
