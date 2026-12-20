import Foundation

/// Send USDC (flow I): USDC on Arbitrum, the network the venue uses for deposits and withdrawals.
/// Funds are simulated in the demo; nothing leaves the device.
public enum SendRules {
    public static let network = "USDC on Arbitrum"
    /// The venue's flat withdrawal fee, added to the amount and taken from available.
    public static let networkFee: Decimal = 1
    public static let minimumSend: Decimal = 5

    /// The most that can be sent: available minus the network fee, never below zero.
    public static func maximum(available: Decimal) -> Decimal {
        max(available - networkFee, 0)
    }
}

/// What the amount step allows.
public enum SendAmountState: Hashable, Sendable {
    case empty
    case valid
    case belowMinimum
    case aboveAvailable

    public static func evaluate(_ amount: Decimal?, available: Decimal) -> SendAmountState {
        guard let amount, amount > 0 else { return .empty }
        if amount + SendRules.networkFee > available { return .aboveAvailable }
        if amount < SendRules.minimumSend { return .belowMinimum }
        return .valid
    }

    public var canContinue: Bool { self == .valid }

    /// The line under the amount, when there is one.
    public func message(available: Decimal) -> String? {
        switch self {
        case .empty, .valid:
            nil
        case .belowMinimum:
            "The smallest send is \(NumberFormat.dollars(SendRules.minimumSend))."
        case .aboveAvailable:
            "You can send up to \(NumberFormat.dollars(SendRules.maximum(available: available))). "
                + "The \(NumberFormat.dollars(SendRules.networkFee)) network fee comes out of your available balance."
        }
    }
}

/// An address on Arbitrum: `0x` and 40 hexadecimal digits.
public struct ArbitrumAddress: Hashable, Sendable {
    public let text: String

    /// Reads typed or pasted text. Surrounding spaces and line breaks are ignored. `nil` when it is not an address.
    public init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 42, trimmed.hasPrefix("0x") || trimmed.hasPrefix("0X") else { return nil }
        let digits = trimmed.dropFirst(2)
        guard digits.allSatisfy(\.isHexDigit) else { return nil }
        text = "0x" + digits
    }

    /// The first 6 and last 4 characters, as in `0x8f3C…A91e`.
    public var short: String {
        String(text.prefix(6)) + "\u{2026}" + String(text.suffix(4))
    }
}

/// Where the address field stands.
public enum AddressFieldState: Hashable, Sendable {
    case empty
    case valid(ArbitrumAddress)
    case invalid

    public static func evaluate(_ text: String) -> AddressFieldState {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }
        return ArbitrumAddress(text).map(AddressFieldState.valid) ?? .invalid
    }

    public var address: ArbitrumAddress? {
        if case .valid(let address) = self { return address }
        return nil
    }
}

/// The figures of a send, as Review and Sent show them.
public struct SendQuote: Hashable, Sendable {
    public let amount: Decimal
    public let fee: Decimal
    public let total: Decimal
    public let availableBefore: Decimal
    public let availableAfter: Decimal
    public let address: ArbitrumAddress

    public init(amount: Decimal, available: Decimal, address: ArbitrumAddress) {
        self.amount = amount
        fee = SendRules.networkFee
        total = amount + SendRules.networkFee
        availableBefore = available
        availableAfter = available - amount - SendRules.networkFee
        self.address = address
    }

    /// The button on Review: whole dollars when the amount is whole, `Send $250`.
    public var sendTitle: String {
        "Send " + NumberFormat.wholeOrCents(amount)
    }

    /// The history row this send adds: `Sent USDC · To 0x8f3C…A91e · −$251.00`, neutral, fee included.
    public var activity: ActivityEntry {
        ActivityEntry(
            id: "send-\(address.text)-\(total)", kind: .sent(to: address.text), marketSymbol: nil, amount: -total)
    }
}

/// How a send ended, with the truth rules of flows.md §6: "Nothing was charged" only when that is known.
public enum SendOutcome: String, CaseIterable, Hashable, Sendable {
    case sent
    case notSent
    case rejected
    case unknown

    /// The result title: `$250.00 sent` when it went through.
    public func title(amount: Decimal) -> String {
        switch self {
        case .sent: NumberFormat.dollars(amount) + " sent"
        case .notSent, .rejected: "Not sent"
        case .unknown: "We could not confirm this send"
        }
    }

    public var body: String? {
        switch self {
        case .sent: nil
        case .notSent: "Nothing was charged. Check your connection."
        case .rejected: "Nothing was charged. The network did not accept this send. Try again."
        case .unknown: "It may have gone through. Checking your balance; this continues in Wallet."
        }
    }

    /// Try again only when the send is known not to have happened.
    public var canRetry: Bool {
        self == .notSent || self == .rejected
    }

    /// Whether the balance changes: only a confirmed send moves money.
    public var movesFunds: Bool {
        self == .sent
    }
}

extension NumberFormat {
    /// `$250` for a whole amount, `$250.50` otherwise.
    public static func wholeOrCents(_ amount: Decimal, separators: Separators = .us) -> String {
        let text = dollars(amount, separators: separators)
        let zeroCents = localise(".00", separators)
        return text.hasSuffix(zeroCents) ? String(text.dropLast(zeroCents.count)) : text
    }
}
