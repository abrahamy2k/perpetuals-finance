import Foundation

/// One real answer of the venue, saved on 22 December 2026 and cut to the product's markets. It goes through the same
/// parser and the same rules as a live answer, so example prices and live prices are never read by two rules.
public enum SavedPrices {
    /// The day of the saved prices, as the copy names it.
    public static let day = "22 December 2026"

    private struct File: Decodable {
        let answer: VenueSnapshot
    }

    public static let markets: [LiveMarket] = {
        guard let url = Bundle.module.url(forResource: "snapshot-2026-12-22", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { return [] }
        return LiveMarkets.listed(in: file.answer)
    }()
}
