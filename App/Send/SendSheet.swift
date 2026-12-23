import DesignSystem
import SwiftUI
import TradingCore

/// The Send USDC sheet: an amount, an address, then what is sent. Each step is as tall as what it holds.
struct SendSheet: View {
    @Bindable var model: SendModel
    let session: HomeModel
    let close: () -> Void
    let finished: (SendOutcome, SendQuote) -> Void

    @State private var addingFunds = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Spacing.s24) {
            SheetHeader(title: model.step == .review ? "Review" : "Send USDC", isSending: model.isSending, close: close)
            switch model.step {
            case .amount where model.maximum == 0: nothingToSend
            case .amount: SendAmountStep(model: model)
            case .address: SendAddressStep(model: model)
            case .review: SendReviewStep(model: model, finished: finished)
            }
        }
        .fittedSheet()
        .animation(reduceMotion ? nil : .snappy, value: model.step)
        // Each step is a new page of the sheet: VoiceOver starts it at the top.
        .onChange(of: model.step) { AccessibilityNotification.ScreenChanged().post() }
        .interactiveDismissDisabled(model.isSending)
        // The balance no longer covers the amount: the first step comes back and says so.
        .onChange(of: model.canSend, initial: true) { _, can in
            if !can { model.returnToAmount() }
        }
        .addFundsSheet(isPresented: $addingFunds, session: session)
    }

    private var nothingToSend: some View {
        VStack(spacing: Spacing.s24) {
            Text("Nothing available to send.")
                .textStyle(.bodyDefault)
                .foregroundStyle(Color.textSecondaryStrong)
                .padding(.vertical, Spacing.s24)
                .accessibilityIdentifier("send.nothing")
            Button("Add funds") { addingFunds = true }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("send.addFunds")
        }
    }
}

// MARK: - Amount

private struct SendAmountStep: View {
    let model: SendModel

    var body: some View {
        VStack(spacing: Spacing.s24) {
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
                    .foregroundStyle(Color.textSecondaryStrong)
                    .accessibilityIdentifier("send.available")
            }

            Button(action: model.selectMax) {
                Text("Max")
                    .textStyle(.wideCaption)
                    .foregroundStyle(model.isMaxSelected ? Color.bgCanvas : Color.textPrimary)
                    .padding(.horizontal, Spacing.s16)
                    .frame(minHeight: 28)
                    .background(Capsule().fill(model.isMaxSelected ? Color.brandAccent : Color.surfaceGlass))
                    .overlay(
                        Capsule().strokeBorder(model.isMaxSelected ? .clear : Color.borderGlass, lineWidth: 1)
                    )
                    .padding(Spacing.s8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(-Spacing.s8)
            .accessibilityAddTraits(model.isMaxSelected ? .isSelected : [])

            if let note { InlineNote(text: note, identifier: "send.amount.message") }

            Button("Continue", action: model.continueFromAmount)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.amountState.canContinue)

            Keypad(typed: model.input.display, press: model.press)
        }
    }

    private var note: String? {
        model.amountState.message(available: model.available)
            ?? (model.isMaxSelected ? "Plus a \(NumberFormat.dollars(SendRules.networkFee)) network fee." : nil)
    }
}

// MARK: - Address

private struct SendAddressStep: View {
    @Bindable var model: SendModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s16) {
            Text(model.input.value.map { NumberFormat.dollars($0) } ?? "")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .frame(maxWidth: .infinity)

            AddressField(text: $model.addressText, state: model.addressState)

            note(
                "Send only to an address that accepts USDC on Arbitrum, or the funds can be lost. "
                    + "Sends cannot be reversed."
            )
            if let notice = model.duplicateNotice {
                note(notice).accessibilityIdentifier("send.duplicate")
            }
            Button("Continue", action: model.continueFromAddress)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.addressState.address == nil || model.duplicateNotice != nil)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(NoteGround())
    }
}

// MARK: - Review

private struct SendReviewStep: View {
    let model: SendModel
    let finished: (SendOutcome, SendQuote) -> Void

    var body: some View {
        if let quote = model.quote {
            VStack(spacing: Spacing.s24) {
                VStack(spacing: Spacing.s4) {
                    Text(NumberFormat.wholeOrCents(quote.amount))
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(SendRules.network)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                }
                .accessibilityElement(children: .combine)

                VStack(spacing: Spacing.s12) {
                    FigureRow(label: "Network fee", value: NumberFormat.dollars(quote.fee))
                    // Whole: it is what the person checks, and it cannot be reversed.
                    HStack(alignment: .top, spacing: Spacing.s16) {
                        Text("To").foregroundStyle(Color.textSecondaryStrong)
                        Text(quote.address.text)
                            .speechSpellsOutCharacters()
                            .foregroundStyle(Color.textPrimary)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .textStyle(.wideLabel)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("send.review.to")
                    FigureRow(label: "Total", value: NumberFormat.dollars(quote.total))
                }
                .padding(.vertical, Spacing.s4)
                .modifier(NoteGround())

                Button {
                    Task { await send(quote) }
                } label: {
                    BusyLabel(title: model.isSending ? "Sending\u{2026}" : quote.sendTitle, isBusy: model.isSending)
                }
                .buttonStyle(PrimaryButtonStyle())
                .allowsHitTesting(!model.isSending)
                .accessibilityIdentifier("send.submit")
            }
            // Try again on a send that did not go out: it is sent as soon as this opens.
            .task { if model.sendsAtOnce { await send(quote) } }
        }
    }

    private func send(_ quote: SendQuote) async {
        if let outcome = await model.send() { finished(outcome, quote) }
    }
}
