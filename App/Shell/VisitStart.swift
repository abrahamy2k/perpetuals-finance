import Foundation
import Observation
import TradingCore

/// How a visit gets its prices, under the splash. Live prices are asked for once, and when they do not answer the
/// person chooses: try again, or example prices. A visit never goes from one to the other by itself.
@MainActor
@Observable
final class VisitStart {
    /// The app of the visit, once it has prices.
    private(set) var model: HomeModel?
    private(set) var hasFailed = false
    /// Counts tries, so each one runs by itself.
    private(set) var attempt = 0

    private let configuration: LaunchConfiguration
    @ObservationIgnored private var feed: LiveFeed?

    init(configuration: LaunchConfiguration) {
        self.configuration = configuration
        switch configuration.prices {
        case .live: break
        case .snapshot: open(on: .saved)
        case .table: open(on: .table(configuration.scenario ?? .standard))
        }
    }

    /// Asks for live prices; scripted ones are already there. False when they did not answer.
    func prepare() async -> Bool {
        guard model == nil else { return true }
        switch configuration.startFixture {
        case .waiting?:
            try? await Task.sleep(for: .seconds(3_600))
            return false
        case .failed?:
            hasFailed = true
            return false
        case nil:
            let feed = LiveFeed(
                client: HyperliquidClient(http: URLSessionVenueHTTP(), sockets: URLSessionVenueSockets()))
            self.feed = feed
            let isReady = await feed.start()
            guard !Task.isCancelled else { return false }
            hasFailed = !isReady
            return isReady
        }
    }

    /// The splash is about to leave: the example positions are placed around the prices of this moment, so the first
    /// figures on screen are their own.
    func openLive() {
        guard model == nil, let feed else { return }
        open(on: .live(feed))
    }

    func tryAgain() {
        hasFailed = false
        attempt += 1
    }

    func openExamples() {
        feed = nil
        open(on: .saved)
    }

    private func open(on source: PriceSource) {
        let prices = PriceBoard(
            source: source, holds: configuration.scenario != nil, mode: configuration.feed, marks: configuration.marks,
            chartStatus: configuration.chartStatus)
        let model = HomeModel(prices: prices, whileAway: configuration.whileAway)
        model.resolveOutcome = configuration.resolveOutcome
        model.resolveAfter = configuration.resolveAfter
        model.writeAnswer = configuration.orderAnswer
        model.addFundsFails = configuration.addFundsFails
        model.addFundsUnknown = configuration.addFundsUnknown
        self.model = model
    }
}
