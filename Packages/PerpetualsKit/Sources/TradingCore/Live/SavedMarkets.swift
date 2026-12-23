import Foundation

/// One real answer of the venue, saved on 22 December 2026 and cut to the app's markets. It goes through the same
/// decoder and the same rules as a live answer, so example prices and live prices never read by two rules.
public enum SavedMarkets {
    /// The day of the saved prices, as the copy names it.
    public static let day = "22 December 2026"

    public static func load() -> [LiveMarket] {
        guard let url = Bundle.module.url(forResource: "snapshot-2026-12-22", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let saved = try? JSONDecoder().decode(Saved.self, from: data)
        else { return [] }
        return LiveMarkets.listed(in: saved.answer)
    }

    private struct Saved: Decodable {
        let answer: VenueSnapshot
    }
}
