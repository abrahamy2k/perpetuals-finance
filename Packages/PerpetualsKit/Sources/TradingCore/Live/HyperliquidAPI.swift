import Foundation

/// Hyperliquid's public, read only endpoints and the messages the client sends and reads.
/// Nothing here signs a request, places an order or reads an account.
public enum HyperliquidAPI {
    public static var infoURL: URL? { URL(string: "https://api.hyperliquid.xyz/info") }
    public static var socketURL: URL? { URL(string: "wss://api.hyperliquid.xyz/ws") }

    /// The venue keeps only its latest 5,000 candles of an interval.
    public static let candleLimit: Int64 = 5_000
    private static let minute: Int64 = 60_000

    // MARK: Requests

    /// `POST /info` body for the universe, margin tables and every asset context.
    public static func metaAndAssetContextsBody() -> Data {
        Data(#"{"type":"metaAndAssetCtxs"}"#.utf8)
    }

    /// `POST /info` body for candles of one coin between two epoch millisecond times.
    public static func candleSnapshotBody(coin: String, interval: CandleInterval, start: Int64, end: Int64) -> Data {
        let request = CandleRequest(
            type: "candleSnapshot",
            req: CandleRequestBody(coin: coin, interval: interval.rawValue, startTime: start, endTime: end)
        )
        return (try? encoder.encode(request)) ?? Data()
    }

    /// A chart's first request: the last hour in one minute candles.
    public static func hourCandlesBody(coin: String, now: Int64) -> Data {
        candleSnapshotBody(coin: coin, interval: .oneMinute, start: now - 60 * minute, end: now)
    }

    /// A chart's second request, which also gives the 24 hour high: the last 24 hours in five minute candles.
    public static func dayCandlesBody(coin: String, now: Int64) -> Data {
        candleSnapshotBody(coin: coin, interval: .fiveMinutes, start: now - 24 * 60 * minute, end: now)
    }

    /// Candles covering a Stale gap: one minute candles, or 15 minute ones past 5,000 minutes.
    public static func gapInterval(staleSince: Int64, restoredAt: Int64) -> CandleInterval {
        restoredAt - staleSince > candleLimit * minute ? .fifteenMinutes : .oneMinute
    }

    /// Subscribes the socket to one market's asset context (mark, previous day price, funding, volume).
    public static func subscribeMessage(coin: String) -> String {
        subscription(method: "subscribe", coin: coin)
    }

    public static func unsubscribeMessage(coin: String) -> String {
        subscription(method: "unsubscribe", coin: coin)
    }

    /// Keeps the socket open: the venue closes a connection that sends nothing for 60 seconds.
    public static let pingMessage = #"{"method":"ping"}"#

    private static func subscription(method: String, coin: String) -> String {
        let message = SubscriptionMessage(
            method: method, subscription: Subscription(type: "activeAssetCtx", coin: coin))
        let data = (try? encoder.encode(message)) ?? Data()
        return String(bytes: data, encoding: .utf8) ?? ""
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

private struct CandleRequestBody: Encodable {
    let coin: String
    let interval: String
    let startTime: Int64
    let endTime: Int64
}

private struct CandleRequest: Encodable {
    let type: String
    let req: CandleRequestBody
}

private struct Subscription: Encodable {
    let type: String
    let coin: String
}

private struct SubscriptionMessage: Encodable {
    let method: String
    let subscription: Subscription
}

public enum CandleInterval: String, Hashable, Sendable {
    case oneMinute = "1m"
    case fiveMinutes = "5m"
    case fifteenMinutes = "15m"
}

/// A message read from the socket: `{"channel": ..., "data": ...}`.
public enum VenueMessage: Hashable, Sendable {
    /// The venue acknowledged a subscription.
    case subscribed(coin: String?)
    /// A market's asset context. `ctx.validMark` is `nil` when the mark is missing or unusable.
    case assetContext(coin: String, context: VenueAssetContext)
    case pong
    /// The venue reported an error for a request.
    case error(String)
    /// A channel this client does not use.
    case other(channel: String)

    /// Reads one socket message. Malformed text, or an asset context without a coin, is `nil` and ignored.
    public static func parse(_ text: String) -> VenueMessage? {
        let data = Data(text.utf8)
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { return nil }
        switch envelope.channel {
        case "pong":
            return .pong
        case "subscriptionResponse":
            let response = try? JSONDecoder().decode(Wrapped<SubscriptionData>.self, from: data)
            return .subscribed(coin: response?.data.subscription?.coin)
        case "activeAssetCtx":
            guard let update = try? JSONDecoder().decode(Wrapped<AssetContextData>.self, from: data) else {
                return nil
            }
            return .assetContext(coin: update.data.coin, context: update.data.ctx)
        case "error":
            let error = try? JSONDecoder().decode(Wrapped<String>.self, from: data)
            return .error(error?.data ?? "")
        default:
            return .other(channel: envelope.channel)
        }
    }

    private struct Envelope: Decodable {
        let channel: String
    }

    private struct Wrapped<Payload: Decodable>: Decodable {
        let data: Payload
    }

    private struct SubscriptionData: Decodable {
        let subscription: SubscribedCoin?
    }

    private struct AssetContextData: Decodable {
        let coin: String
        let ctx: VenueAssetContext
    }
}

private struct SubscribedCoin: Decodable {
    let coin: String?
}
