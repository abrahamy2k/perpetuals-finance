import Foundation
import Observation
import TradingCore

/// The write path of Close and Add margin (flows.md §6): submitting, then filled, rejected or unknown. An unknown
/// write is handed to the account as a pending write (v2.5), so it outlives the sheet: while the sheet stays open
/// it shows the outcome here; once the sheet closes, the account reports it with a banner. A retry always fills.
@MainActor
@Observable
final class WriteFlow {
    enum Phase: Equatable {
        case editing
        case submitting
        case rejected
        case unknown
        case stillChecking
    }

    private(set) var phase = Phase.editing
    /// The resolution's own line for a rejected or not sent pending write.
    private(set) var resolvedText: String?
    private let answer: OrderAnswer
    private let session: HomeModel?
    private var answered = false
    private var pendingID: String?
    private var detached = false
    /// What is on its way, until its answer.
    private var sending: PendingWrite.Kind?

    init(answer: OrderAnswer, session: HomeModel? = nil) {
        self.answer = answer
        self.session = session
    }

    /// The sheet waits for the answer. With none, the write is the account's and the sheet can go.
    var isSubmitting: Bool { phase == .submitting }

    var isBusy: Bool { phase == .submitting || phase == .unknown || phase == .stillChecking }

    /// Runs the write. `done` applies it once the venue confirms it; `pending` is the write the account keeps if
    /// the answer is unknown, and `closeSheet` runs when that pending write fills, or finds nothing left to
    /// act on, while the sheet is open.
    func submit(
        pending: PendingWrite.Kind? = nil,
        closeSheet: @escaping @MainActor () -> Void = {},
        _ done: @escaping @MainActor () -> Void
    ) {
        guard !isBusy else { return }
        phase = .submitting
        resolvedText = nil
        sending = pending
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            // The sheet was taken away meanwhile: the account finishes it.
            guard !detached else { return }
            let next = venueAnswer
            answered = true
            sending = nil
            switch next {
            case .filled:
                done()
            case .rejected, .notSent:
                phase = .rejected
            case .unknown:
                phase = .unknown
                guard let session, let pending else {
                    try? await Task.sleep(for: .seconds(3))
                    done()
                    return
                }
                await follow(session, pending, closeSheet: closeSheet)
            }
        }
    }

    /// A second try always fills, in the demo.
    private var venueAnswer: OrderAnswer { answered ? .filled : answer }

    /// The sheet closed: the account owns the write and reports it with a banner.
    func detach() {
        detached = true
        if let session, let sending {
            self.sending = nil
            session.finish(sending, answer: venueAnswer)
        }
        // An answer that came just before the sheet left, and that nothing has shown yet, is reported here.
        guard let session, let pendingID, session.watching.remove(pendingID) != nil,
            let resolution = session.resolutions[pendingID]
        else { return }
        session.report(resolution)
    }

    private func follow(
        _ session: HomeModel, _ kind: PendingWrite.Kind, closeSheet: @escaping @MainActor () -> Void
    ) async {
        let id = session.beginPending(kind)
        pendingID = id
        session.watching.insert(id)
        while !detached {
            if let resolution = session.resolutions[id] {
                session.watching.remove(id)
                // Filled, or nothing left to act on: there is nothing to try again, so the sheet closes.
                if resolution.outcome == .filled || resolution.foundNothingLeft {
                    session.report(resolution)
                    closeSheet()
                } else {
                    resolvedText = resolution.bannerText
                    phase = .rejected
                }
                return
            }
            if session.account.pending.first(where: { $0.id == id })?.stillChecking == true {
                phase = .stillChecking
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}
