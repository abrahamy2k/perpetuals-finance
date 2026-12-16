import Foundation
import XCTest

@testable import TradingCore

/// Shared setup for the live session tests: a session over fakes, the fixtures and two SOL positions.
protocol LiveSessionTesting {}

extension LiveSessionTesting {
    var start: Int64 { 1_797_516_000_000 }
    var restoredAt: Int64 { 1_797_516_300_000 }

    func session(
        messages: [String] = [],
        positions: [Position] = [],
        sockets: ScriptedSockets? = nil,
        endpoint: FakeEndpoint? = nil
    ) throws -> LiveMarketData {
        let clock = FakeClock()
        let scripted = sockets ?? ScriptedSockets([messages.map(SocketStep.message) + [.drop]], clock: clock)
        let client = HyperliquidClient(
            http: try endpoint ?? FakeEndpoint(),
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

    func snapshot() throws -> VenueSnapshot {
        try JSONDecoder().decode(VenueSnapshot.self, from: Fixtures.response("meta-and-asset-ctxs"))
    }

    func context(_ mark: String) throws -> VenueAssetContext {
        let json =
            #"{"markPx":"\#(mark)","prevDayPx":"188.42","funding":"0.000041","openInterest":"1","dayNtlVlm":"1"}"#
        return try JSONDecoder().decode(VenueAssetContext.self, from: Data(json.utf8))
    }

    var solLong: Position {
        Position(
            id: "sol-long", marketSymbol: "SOL-USD", direction: .long, leverage: 33, margin: 100, size: 3_300,
            entryPrice: .exact("187.01")
        )
    }

    var solShort: Position {
        Position(
            id: "sol-short", marketSymbol: "SOL-USD", direction: .short, leverage: 5, margin: 70, size: 350,
            entryPrice: .exact("187.01")
        )
    }

    /// A listener that does not start the session, registered before the test drives `apply`.
    func listen(_ data: LiveMarketData) async -> AsyncStream<MarketDataEvent> {
        let stream = data.events(autostart: false)
        _ = await eventually { await data.hasListeners }
        return stream
    }
}

extension LiveMarketData {
    /// Waits, for at most about a second, until no gap check is pending.
    func settleRestores() async {
        for _ in 0..<500 where !restoring.isEmpty {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }
}
