import Foundation
import XCTest

@testable import TradingCore

/// The live session: listing enforced from the venue, the 10 second Stale clock, writes and fills
/// off while Stale, and the gap check on Restored.
final class LiveMarketDataTests: XCTestCase {
    private let start: Int64 = 1_797_516_000_000
    private let restoredAt: Int64 = 1_797_516_300_000

    private func session(
        messages: [String] = [],
        positions: [Position] = [],
        sockets: ScriptedSockets? = nil
    ) throws -> LiveMarketData {
        let clock = FakeClock()
        let scripted = sockets ?? ScriptedSockets([messages.map(SocketStep.message) + [.drop]], clock: clock)
        let client = HyperliquidClient(
            http: try FakeEndpoint(),
            sockets: scripted,
            now: { 0 },
            wait: { wait in
                guard case .backoff = wait else { return try await WaitLog.forever() }
                throw Stop()
            }
        )
        return LiveMarketData(
            client: client,
            now: { 0 },
            sleep: { _ in try await WaitLog.forever() },
            openPositions: { symbol in positions.filter { $0.marketSymbol == symbol } }
        )
    }

    private func snapshot() throws -> VenueSnapshot {
        try JSONDecoder().decode(VenueSnapshot.self, from: Fixtures.response("meta-and-asset-ctxs"))
    }

    private func context(_ mark: String) throws -> VenueAssetContext {
        let json =
            #"{"markPx":"\#(mark)","prevDayPx":"188.42","funding":"0.000041","openInterest":"1","dayNtlVlm":"1"}"#
        return try JSONDecoder().decode(VenueAssetContext.self, from: Data(json.utf8))
    }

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

    /// Restored reads the gap's candles and runs the liquidation check on each open position.
    func testRestoredRunsTheGapCheckOnOpenPositions() async throws {
        let long = Position(
            id: "sol-long", marketSymbol: "SOL-USD", direction: .long, leverage: 33, margin: 100, size: 3_300,
            entryPrice: .exact("187.01")
        )
        let short = Position(
            id: "sol-short", marketSymbol: "SOL-USD", direction: .short, leverage: 5, margin: 70, size: 350,
            entryPrice: .exact("187.01")
        )
        let data = try session(positions: [long, short])
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let events = await data.apply(.assetContext(coin: "SOL", context: try context("187.00"), at: restoredAt))

        guard
            case .restored(let symbol, let gap) = events.first(where: { if case .restored = $0 { true } else { false } }
            )
        else { return XCTFail("Expected Restored") }
        XCTAssertEqual(symbol, "SOL-USD")
        XCTAssertEqual(gap.staleSince, start)
        XCTAssertEqual(gap.restoredAt, restoredAt)
        XCTAssertEqual(gap.candles.count, 5)

        let solValue = await data.market("SOL-USD")

        let sol = try XCTUnwrap(solValue)
        let line = long.liquidationPrice(rules: sol.rules)
        XCTAssertEqual(NumberFormat.liquidationPrice(line, direction: .long), "$186.00")
        XCTAssertTrue(
            events.contains(
                .gapChecked(
                    positionID: "sol-long", symbol: "SOL-USD",
                    outcome: .liquidated(price: line, at: 1_797_516_180_000, basis: .candle)
                )
            ))
        XCTAssertTrue(events.contains(.gapChecked(positionID: "sol-short", symbol: "SOL-USD", outcome: .notLiquidated)))
        let writable = await data.canWrite("SOL-USD")
        XCTAssertTrue(writable)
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

    /// M2: every price feed caller shares the session's one socket, and a closed socket reads Stale.
    func testPriceFeedCallersShareOneSocketAndSeeStaleOnClose() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(
            [try Fixtures.messages("active-asset-ctx").map(SocketStep.message) + [.hang]], clock: clock
        )
        let data = try session(sockets: sockets)
        let feed = VenueFeed(session: data)
        let first = Task {
            var ticks: [PriceTick] = []
            for await tick in feed.ticks(for: ["SOL-USD"]) {
                ticks.append(tick)
                if ticks.count == 2 { break }
            }
            return ticks
        }
        let second = Task {
            var ticks: [PriceTick] = []
            for await tick in feed.ticks(for: ["BTC-USD"]) {
                ticks.append(tick)
                if ticks.count == 2 { break }
            }
            return ticks
        }
        let solTicks = await first.value
        let btcTicks = await second.value
        XCTAssertEqual(solTicks.map(\.price), [.exact("187.01"), .exact("187.34")])
        XCTAssertEqual(btcTicks.map(\.price), [.exact("118142.72"), .exact("118150.0")])
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 1)

        let stale = Task {
            for await symbol in feed.stale(for: ["SOL-USD"]) { return symbol }
            return ""
        }
        _ = await eventually { true }
        let socketValue = await sockets.opened.first

        let socket = try XCTUnwrap(socketValue)
        socket.close()
        let staleSymbol = await stale.value
        XCTAssertEqual(staleSymbol, "SOL-USD")
        await data.stop()
    }
}
