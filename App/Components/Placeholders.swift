import DesignSystem
import SwiftUI

/// A screen that is not built yet, so the dock can be tried end to end.
struct PlaceholderScreen: View {
    let title: String

    var body: some View {
        VStack(alignment: .leading) {
            Text(title)
                .textStyle(.titleScreen)
                .foregroundStyle(Color.textPrimary)
            Spacer()
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A sheet that is not built yet.
struct PlaceholderSheet: View {
    let title: String

    var body: some View {
        NavigationStack {
            Color.clear
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
    }
}
