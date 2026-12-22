import Foundation

/// How a pending write resolves over time, by its client order ID (flows.md §6 step 5): found → filled, refused →
/// rejected, no record once the expiry has passed → not sent; no lookup answer for 60 s → still checking, then
/// slower lookups. Times in milliseconds from submit.
public enum PendingResolver {
    public enum Answer: String, Sendable {
        case found
        case refused
        case noRecord
        case noAnswer
    }

    public enum Status: String, Sendable {
        case checking
        case stillChecking
        case filled
        case rejected
        case notSent
    }

    public struct Rules: Sendable {
        public var expiryMs: Int
        public var lookupEveryMs: Int
        public var stillCheckingAfterMs: Int
        public var slowLookupEveryMs: Int

        public init(
            expiryMs: Int = 30_000,
            lookupEveryMs: Int = 2_000,
            stillCheckingAfterMs: Int = 60_000,
            slowLookupEveryMs: Int = 10_000
        ) {
            self.expiryMs = expiryMs
            self.lookupEveryMs = lookupEveryMs
            self.stillCheckingAfterMs = stillCheckingAfterMs
            self.slowLookupEveryMs = slowLookupEveryMs
        }
    }

    public struct Lookup: Sendable {
        public let at: Int
        public let answer: Answer

        public init(at: Int, answer: Answer) {
            self.at = at
            self.answer = answer
        }
    }

    public struct Result: Hashable, Sendable {
        public let status: Status
        public let at: Int
        /// The lookup interval while it is still unresolved; nil once it is.
        public let lookupEveryMs: Int?
    }

    public static func resolve(rules: Rules = Rules(), submittedAt: Int, unknownAt: Int, lookups: [Lookup]) -> Result {
        var status = Status.checking
        var statusAt = unknownAt
        var lastAnswerAt = unknownAt
        for lookup in lookups {
            switch lookup.answer {
            case .found: return Result(status: .filled, at: lookup.at, lookupEveryMs: nil)
            case .refused: return Result(status: .rejected, at: lookup.at, lookupEveryMs: nil)
            case .noRecord:
                lastAnswerAt = lookup.at
                if lookup.at - submittedAt >= rules.expiryMs {
                    return Result(status: .notSent, at: lookup.at, lookupEveryMs: nil)
                }
            case .noAnswer:
                if status == .checking, lookup.at - lastAnswerAt >= rules.stillCheckingAfterMs {
                    status = .stillChecking
                    statusAt = lastAnswerAt + rules.stillCheckingAfterMs
                }
            }
        }
        let every = status == .stillChecking ? rules.slowLookupEveryMs : rules.lookupEveryMs
        return Result(status: status, at: statusAt, lookupEveryMs: every)
    }
}
