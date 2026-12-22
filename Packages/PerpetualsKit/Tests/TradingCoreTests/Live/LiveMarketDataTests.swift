import Foundation
import XCTest

@testable import TradingCore

/// The live session: listing enforced from the venue, the 10 second Stale clock, writes and fills
/// off while Stale, and the gap check on Restored.
final class LiveMarketDataTests: XCTestCase, LiveSessionTesting {
    func testOnlyMarketsTheVenueListsAreShownAndWritable() async throws {
        let data = try session()
        let before = await data.state("SOL-USD")
        XCTAssertEqual(before, .loading)
        let events = await data.apply(.snapshot(try snapshot(), at: start))
        guard case .markets(let markets) = events.first else { return XCTFail("Expected the market list first") }
        XCTAssertEqual(markets.map(\.id), ["BTC-USD", "ETH-USD", "SOL-USD", "DOGE-USD", "ARB-USD"])
        let shown = await data.markets().map(\.id)
        XCTAssertEqual(shown, markets.map(\.id))
        let solWritable = await data.canWrite("SOL-USD")
        let xrpState = await data.state("XRP-USD")
        let xrpWritable = await data.canWrite("XRP-USD")
        XCTAssertTrue(solWritable)
        XCTAssertEqual(xrpState, .stale)
        XCTAssertFalse(xrpWritable)
    }

    func testMarksUpdateListedMarketsOnlyAndAnInvalidMarkKeepsTheReading() async throws {
        let data = try session()
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        let update = await data.apply(.assetContext(coin: "SOL", context: try context("187.34"), at: start + 3_000))
        XCTAssertEqual(update.count, 1)
        let price = await data.market("SOL-USD")?.markPrice
        XCTAssertEqual(price, .exact("187.34"))
        let unlisted = await data.apply(.assetContext(coin: "HYPE", context: try context("44.20"), at: start + 3_000))
        XCTAssertEqual(unlisted, [])
        let invalid = await data.apply(.assetContext(coin: "SOL", context: try context("0"), at: start + 4_000))
        XCTAssertEqual(invalid, [])
        let late = await data.apply(.assetContext(coin: "SOL", context: try context("180.00"), at: start + 1_000))
        XCTAssertEqual(late, [])
        let kept = await data.market("SOL-USD")?.markPrice
        XCTAssertEqual(kept, .exact("187.34"))
    }

    func testStaleAfterTenSecondsTurnsWritesAndFillsOff() async throws {
        let data = try session()
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.assetContext(coin: "SOL", context: try context("187.34"), at: start + 5_000))
        let early = await data.tick(at: start + 9_999)
        XCTAssertEqual(early, [])
        let stale = await data.tick(at: start + 10_000)
        XCTAssertEqual(stale.count, 4)
        XCTAssertFalse(stale.contains(.stale(symbol: "SOL-USD", since: start + 5_000)))
        let solStillLive = await data.canWrite("SOL-USD")
        XCTAssertTrue(solStillLive)
        let later = await data.tick(at: start + 15_000)
        XCTAssertEqual(later, [.stale(symbol: "SOL-USD", since: start + 5_000)])
        let state = await data.state("SOL-USD")
        let canWrite = await data.canWrite("SOL-USD")
        let canFill = await data.canFill("SOL-USD")
        let lastMark = await data.market("SOL-USD")?.markPrice
        XCTAssertEqual(state, .stale)
        XCTAssertFalse(canWrite)
        XCTAssertFalse(canFill)
        XCTAssertEqual(lastMark, .exact("187.34"))
    }

    func testAClosedConnectionMakesEveryMarketStaleAtOnce() async throws {
        let data = try session()
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        let events = await data.apply(.disconnected(at: start + 2_000, retryInSeconds: 1))
        XCTAssertEqual(events.filter { if case .stale = $0 { return true } else { return false } }.count, 5)
        XCTAssertEqual(events.last, .disconnected(retryInSeconds: 1))
        let canWrite = await data.canWrite("BTC-USD")
        XCTAssertFalse(canWrite)
        let refresh = await data.apply(.refreshFailed(at: start + 3_000))
        XCTAssertEqual(refresh, [.refreshFailed])
    }

    /// A snapshot counts as of its request time; a newer socket mark stays, the venue's rules apply.
    func testAnOlderSnapshotKeepsTheNewerSocketPrice() async throws {
        let data = try session()
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.assetContext(coin: "SOL", context: try context("187.34"), at: start + 5_000))
        let events = await data.apply(.snapshot(try snapshot(), at: start + 3_000))
        XCTAssertFalse(events.contains { $0.isPrice(of: "SOL-USD") })
        XCTAssertTrue(events.contains { $0.isPrice(of: "BTC-USD") })
        let sol = await data.market("SOL-USD")
        XCTAssertEqual(sol?.markPrice, .exact("187.34"))
        XCTAssertEqual(sol?.maxLeverage, 20)
    }

    /// A listener that joins a running session first gets its current state.
    func testALateListenerGetsTheCurrentState() async throws {
        let data = try session()
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let stream = data.events(autostart: false)
        var iterator = stream.makeAsyncIterator()
        guard case .markets(let markets) = await iterator.next() else { return XCTFail("Expected the markets first") }
        XCTAssertEqual(markets.count, 5)
        guard case .stale(let symbol, let since) = await iterator.next() else { return XCTFail("Expected Stale") }
        XCTAssertEqual(symbol, "BTC-USD")
        XCTAssertEqual(since, start)
    }

    /// When the last listener leaves, the session stops and closes its socket.
    func testTheLastListenerLeavingClosesTheSocket() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let data = try session(sockets: sockets)
        let listener = collectMarketEvents(data.events()) { _ in false }
        let connected = await eventually { await sockets.opened.count == 1 }
        XCTAssertTrue(connected)
        listener.cancel()
        let socketValue = await sockets.opened.first
        let socket = try XCTUnwrap(socketValue)
        let closed = await eventually { await socket.isClosed }
        XCTAssertTrue(closed)
    }

    /// The whole session over fakes: the snapshot lists the markets, socket marks arrive, the socket
    /// closes and every market goes Stale, then the session stops.
    func testSessionRunsTheClientAndReportsStaleOnClose() async throws {
        let data = try session(messages: try Fixtures.messages("active-asset-ctx"))
        var events: [MarketDataEvent] = []
        for await event in data.events() {
            events.append(event)
        }
        guard case .markets(let markets) = events.first else { return XCTFail("Expected the market list first") }
        XCTAssertEqual(markets.count, 5)
        let prices = events.compactMap { event -> String? in
            if case .price(let market, _) = event { return "\(market.id) \(market.markPrice)" }
            return nil
        }
        XCTAssertEqual(prices.suffix(2), ["SOL-USD 187.34", "BTC-USD 118150"])
        XCTAssertEqual(events.last, .disconnected(retryInSeconds: 1))
        let state = await data.state("SOL-USD")
        XCTAssertEqual(state, .stale)
    }

    func testVenueErrorsReachTheSession() async throws {
        let data = try session()
        let events = await data.apply(.venueError("Invalid subscription", at: 0))
        XCTAssertEqual(events, [.venueError("Invalid subscription")])
    }

    /// Every price feed caller shares the session's one socket, and a closed socket reads Stale.
    func testPriceFeedCallersShareOneSocketAndSeeStaleOnClose() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(
            [try Fixtures.messages("active-asset-ctx").map(SocketStep.message) + [.hang]], clock: clock
        )
        let data = try session(sockets: sockets)
        let feed = VenueFeed(session: data)
        // Listens for Stale for the whole test, so the session keeps running between the tick readers.
        let stale = Task {
            for await symbol in feed.stale(for: ["SOL-USD"]) { return symbol }
            return ""
        }
        _ = await eventually { await data.hasListeners }
        // A reader that joins late gets the latest price only, so each one reads until the last price of the script.
        let first = Task {
            var ticks: [PriceTick] = []
            for await tick in feed.ticks(for: ["SOL-USD"]) {
                ticks.append(tick)
                if tick.price == .exact("187.34") { break }
            }
            return ticks
        }
        let second = Task {
            var ticks: [PriceTick] = []
            for await tick in feed.ticks(for: ["BTC-USD"]) {
                ticks.append(tick)
                if tick.price == .exact("118150.0") { break }
            }
            return ticks
        }
        let solTicks = await first.value
        let btcTicks = await second.value
        let sol: [Decimal] = [.exact("187.01"), .exact("187.34")]
        let btc: [Decimal] = [.exact("118142.72"), .exact("118150.0")]
        XCTAssertEqual(solTicks.map(\.price), Array(sol.suffix(solTicks.count)))
        XCTAssertEqual(btcTicks.map(\.price), Array(btc.suffix(btcTicks.count)))
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 1)

        let socketValue = await sockets.opened.first

        let socket = try XCTUnwrap(socketValue)
        socket.close()
        let staleSymbol = await stale.value
        XCTAssertEqual(staleSymbol, "SOL-USD")
        await data.stop()
    }
}

extension MarketDataEvent {
    /// A price event, for one symbol or for any when `symbol` is nil.
    func isPrice(of symbol: String?) -> Bool {
        guard case .price(let market, _) = self else { return false }
        return symbol == nil || market.id == symbol
    }
}

extension Array where Element == MarketDataEvent {
    /// The events from the first Restored on, leaving out the state a new listener is given first.
    var fromRestored: [MarketDataEvent] {
        Array(
            drop { event in
                if case .restored = event { return false }
                return true
            })
    }
}

/// Collects a session's events in their own task until `done` holds or the stream ends.
func collectMarketEvents(
    _ stream: AsyncStream<MarketDataEvent>,
    until done: @escaping @Sendable ([MarketDataEvent]) -> Bool
) -> Task<[MarketDataEvent], Never> {
    Task {
        var events: [MarketDataEvent] = []
        for await event in stream {
            events.append(event)
            if done(events) { break }
        }
        return events
    }
}
