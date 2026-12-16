import Foundation
import XCTest

/// Venue responses written from Hyperliquid's public docs (doc derived, not recorded from the venue).
/// Each file carries its provenance; the venue's own payload is under `response` or `messages`.
enum Fixtures {
    static func file(_ name: String) throws -> [String: Any] {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/hyperliquid"),
            "Missing fixture \(name). Run scripts/sync-vectors.sh"
        )
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        return try XCTUnwrap(object as? [String: Any])
    }

    /// The venue payload of a fixture, as the bytes the venue would send.
    static func response(_ name: String) throws -> Data {
        let payload = try XCTUnwrap(try file(name)["response"])
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// Socket messages of a fixture, each as the text the venue would send.
    static func messages(_ name: String) throws -> [String] {
        let messages = try XCTUnwrap(try file(name)["messages"] as? [Any])
        return try messages.map {
            try XCTUnwrap(String(bytes: try JSONSerialization.data(withJSONObject: $0), encoding: .utf8))
        }
    }

    static func isDocDerived(_ name: String) throws -> Bool {
        let provenance = try XCTUnwrap(try file(name)["provenance"] as? [String: Any])
        return provenance["kind"] as? String == "doc derived"
    }
}
