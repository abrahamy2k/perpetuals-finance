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
    /// What the step needs, title and margins included.
    @State private var needed: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One height for each step, with room for the lines that come and go in it, and more when larger text needs it.
    private var detent: PresentationDetent {
        if typeSize.isAccessibilitySize { return .large }
        let usual: CGFloat =
            switch model.step {
            case .amount: 590
            case .address: 500
            case .review: 470
            }
        return .height(max(usual, ceil(needed / 4) * 4))
    }

    /// The title is 44 pt, with 24 under it, and the margins are 16 and 8.
    private func fit(_ step: CGFloat) { needed = step + 92 }

    var body: some View {
        VStack(spacing: Spacing.s24) {
            SheetHeader(
                title: model.step == .review ? "Review send" : "Send USDC", canClose: !model.isSending, close: close)
            switch model.step {
            case .amount: SendAmountStep(model: model, addFunds: { addingFunds = true }, fit: fit)
            case .address: SendAddressStep(model: model, fit: fit)
            case .review: SendReviewStep(model: model, finished: finished, fit: fit)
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

/// What is read at the top and what is pressed at the bottom. Neither is ever pressed together, and it tells how much
/// both need. At accessibility sizes the text scrolls above the rest, so none of it is cut.
private struct SendStep<Top: View, Bottom: View>: View {
    var alignment = HorizontalAlignment.center
    let fit: (CGFloat) -> Void
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom

    @State private var topHeight: CGFloat = 0
    @State private var bottomHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: alignment, spacing: Spacing.s16) {
            if typeSize.isAccessibilitySize {
                ScrollIfNeeded(enabled: true) { VStack(alignment: alignment, spacing: Spacing.s16) { top } }
            } else {
                VStack(alignment: alignment, spacing: Spacing.s16) { top }
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        topHeight = $0
                        report()
                    }
                Spacer(minLength: 0)
            }
            VStack(spacing: Spacing.s16) { bottom }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    bottomHeight = $0
                    report()
                }
        }
    }

    private func report() {
        guard topHeight > 0, bottomHeight > 0 else { return }
        fit(topHeight + bottomHeight + 2 * Spacing.s16)
    }
}

// MARK: - Amount

private struct SendAmountStep: View {
    let model: SendModel
    let addFunds: () -> Void
    let fit: (CGFloat) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SendStep(fit: fit) {
            amount
            if !typeSize.isAccessibilitySize { button }
        } bottom: {
            if typeSize.isAccessibilitySize { button }
            Keypad(press: model.press)
        }
    }

    private var button: some View {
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
    let fit: (CGFloat) -> Void

    var body: some View {
        SendStep(alignment: .leading, fit: fit) {
            address
        } bottom: {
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
    let fit: (CGFloat) -> Void

    var body: some View {
        if let quote = model.quote {
            SendStep(fit: fit) {
                figures(quote)
            } bottom: {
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
