import Foundation
import Observation

/// The write path of Close and Add margin (flows.md §6): submitting, then filled, rejected or unknown;
/// an unknown write is found by its client ID a moment later. A retry always fills.
@MainActor
@Observable
final class WriteFlow {
    enum Phase: Equatable {
        case editing
        case submitting
        case rejected
        case unknown
    }

    private(set) var phase = Phase.editing
    private let answer: OrderAnswer
    private var answered = false

    init(answer: OrderAnswer) {
        self.answer = answer
    }

    var isBusy: Bool { phase == .submitting || phase == .unknown }

    /// Runs the write; `done` applies it once the venue confirms it (or it is found).
    func submit(_ done: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        phase = .submitting
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            let next: OrderAnswer = answered ? .filled : answer
            answered = true
            switch next {
            case .filled:
                done()
            case .rejected, .notSent:
                phase = .rejected
            case .unknown:
                phase = .unknown
                try? await Task.sleep(for: .seconds(3))
                done()
            }
        }
    }
}
