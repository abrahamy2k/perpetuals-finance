import Foundation
import XCTest

@testable import TradingCore

/// The client against recorded shapes: no network, a fake endpoint and a fake socket.
final class HyperliquidClientTests: XCTestCase {
    private struct FakeHTTP: VenueHTTP {
        let snapshot: Data
        let candles: Data

        func post(_ body: Data) async throws -> Data {
            String(bytes: body, encoding: .utf8)?.contains("candleSnapshot") == true ? candles : snapshot
        }
    }

    /// Plays its messages once, then reports a closed connection. Records what was sent.
    private actor FakeSocket: VenueSocket, VenueSocketFactory {
        private var pending: [String]
        private(set) var sent: [String] = []

        init(messages: [String]) {
            pending = messages
        }

        func connect() async throws -> any VenueSocket { self }

        func send(_ text: String) async throws {
            sent.append(text)
        }

        func receive() async throws -> String {
            guard !pending.isEmpty else { throw URLError(.networkConnectionLost) }
            return pending.removeFirst()
        }

        nonisolated func close() {}
    }

    private struct Stop: Error {}

    private func client(socket: FakeSocket) throws -> HyperliquidClient {
        HyperliquidClient(
            http: FakeHTTP(
                snapshot: try Fixtures.response("meta-and-asset-ctxs"),
                candles: try Fixtures.response("candle-snapshot")),
            sockets: socket,
            now: { 42 },
            sleep: { seconds in
                // Heartbeat and refresh wait until the connection ends; a reconnect wait ends the run.
                guard seconds >= HyperliquidClient.pingSeconds else { throw Stop() }
                try await Task.sleep(nanoseconds: 60_000_000_000)
            }
        )
    }

    func testSnapshotThenSubscriptionsThenContextsThenBackoff() async throws {
        let socket = FakeSocket(messages: try Fixtures.messages("active-asset-ctx"))
        var events: [VenueClientEvent] = []
        for await event in try client(socket: socket).events(coins: ["SOL", "BTC"]) {
            events.append(event)
        }
        let sent = await socket.sent
        XCTAssertEqual(
            sent, [HyperliquidAPI.subscribeMessage(coin: "SOL"), HyperliquidAPI.subscribeMessage(coin: "BTC")])
        XCTAssertEqual(events.count, 5)
        guard case .snapshot(let snapshot, 42) = events.first else { return XCTFail("Expected a snapshot first") }
        XCTAssertEqual(snapshot.meta.universe.count, 8)
        let coins = events.compactMap { event -> String? in
            if case .assetContext(let coin, _, _) = event { return coin }
            return nil
        }
        XCTAssertEqual(coins, ["SOL", "BTC", "SOL"])
        XCTAssertEqual(events.last, .disconnected(at: 42, retryInSeconds: 1))
    }

    func testCandlesAreFetchedAndParsed() async throws {
        let candles = try await client(socket: FakeSocket(messages: [])).candles(
            HyperliquidAPI.dayCandlesBody(coin: "SOL", now: 1_797_516_300_000)
        )
        XCTAssertEqual(candles.count, 5)
    }

    /// The live feed emits only valid venue marks, mapped to our symbols; never a demo price.
    func testVenueFeedEmitsValidMarksForOurMarkets() async throws {
        let socket = FakeSocket(messages: try Fixtures.messages("active-asset-ctx"))
        let markets = try ["SOL-USD", "BTC-USD"].map { try XCTUnwrap(DemoData.market($0)) }
        let feed = VenueFeed(client: try client(socket: socket), markets: markets)
        var ticks: [PriceTick] = []
        for await tick in feed.ticks(for: ["SOL-USD", "BTC-USD"]) {
            ticks.append(tick)
        }
        XCTAssertEqual(ticks.map(\.symbol), ["BTC-USD", "SOL-USD", "SOL-USD", "BTC-USD"])
        XCTAssertEqual(
            ticks.map(\.price), [.exact("118142.72"), .exact("187.01"), .exact("187.34"), .exact("118150.0")])
        XCTAssertEqual(ticks.map(\.sequence), [1, 2, 3, 4])
    }
}
