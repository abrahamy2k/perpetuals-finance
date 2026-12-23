import Foundation
import Observation
import TradingCore

/// The Send USDC flow (flows.md §5 I): amount, address, review, then a result.
@MainActor
@Observable
final class SendModel: Identifiable {
    enum Step: Hashable {
        case amount
        case address
        case review
    }

    private(set) var step = Step.amount
    private(set) var input = AmountInput()
    var addressText = ""
    private(set) var isSending = false
    private var hasEnded = false

    /// The account's balance now: it keeps moving behind the sheet.
    var available: Decimal { balance() }
    @ObservationIgnored private let balance: () -> Decimal
    /// The account's check for a send still being checked: same amount to the same address is blocked (flows.md §6).
    @ObservationIgnored var pendingDuplicate: (Decimal, ArbitrumAddress) -> String? = { _, _ in nil }

    /// `Your $250.00 send to 0x8f3C…A91e is still being checked. Wait for it.`
    var duplicateNotice: String? {
        guard let amount = input.value, let address = addressState.address else { return nil }
        return pendingDuplicate(amount, address)
    }
    /// The outcome the demo produces. Sent unless a demo scenario forces another one.
    private let outcome: SendOutcome
    private let sendingDelay: Duration

    init(available: @escaping () -> Decimal, outcome: SendOutcome = .sent, sendingDelay: Duration = .milliseconds(900))
    {
        balance = available
        self.outcome = outcome
        self.sendingDelay = sendingDelay
    }

    var amountState: SendAmountState {
        .evaluate(input.value, available: available)
    }

    var maximum: Decimal {
        SendRules.maximum(available: available)
    }

    var isMaxSelected: Bool {
        input.value == maximum && maximum > 0
    }

    var addressState: AddressFieldState {
        .evaluate(addressText)
    }

    /// The figures on Review. They stay when the balance falls below them; `canSend` then turns Send off.
    var quote: SendQuote? {
        guard let amount = input.value, amount > 0, let address = addressState.address else { return nil }
        return SendQuote(amount: amount, available: available, address: address)
    }

    /// False when the balance no longer covers the send. Once it has ended the balance includes it, so the closing
    /// sheet does not read as short.
    var canSend: Bool { hasEnded || amountState.canContinue }

    func press(_ key: AmountInput.Key) {
        input.press(key)
    }

    func selectMax() {
        input.paste(NumberFormat.dollars(maximum))
    }

    func continueFromAmount() {
        guard amountState.canContinue else { return }
        step = .address
    }

    func continueFromAddress() {
        guard addressState.address != nil, duplicateNotice == nil else { return }
        step = .review
    }

    /// Opens on Review with the figures of a send that is known not to have happened.
    func restore(from quote: SendQuote) {
        input.paste(NumberFormat.dollars(quote.amount))
        addressText = quote.address.text
        step = .review
    }

    func send() async -> SendOutcome? {
        guard quote != nil, canSend, !isSending else { return nil }
        isSending = true
        try? await Task.sleep(for: sendingDelay)
        isSending = false
        hasEnded = true
        return outcome
    }
}

/// A finished send, shown full screen once the sheet has gone.
struct SendResult: Identifiable {
    let outcome: SendOutcome
    let quote: SendQuote
    let id = UUID()
}
