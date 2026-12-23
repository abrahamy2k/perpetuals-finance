import DesignSystem
import SwiftUI
import TradingCore

/// The New trade sheet: search and pick a market.
struct MarketPickerView: View {
    let onPick: (Market) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var results: [Market] {
        guard !query.isEmpty else { return DemoData.markets }
        return DemoData.markets.filter {
            $0.baseAsset.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List(results) { market in
                Button {
                    onPick(market)
                } label: {
                    MarketRow(market: market)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search markets")
            .navigationTitle("New trade")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Color.bgSheet)
    }
}
