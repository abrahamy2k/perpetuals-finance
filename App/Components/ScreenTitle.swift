import DesignSystem
import SwiftUI

/// The title of a tab's own screen: large, on the margin, and gone with the content.
struct ScreenTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .textStyle(.wideTitle)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One switch for the money of Home and Wallet: the same eye always, and what it hides shows as dots.
struct HideBalanceButton: View {
    @Binding var isHidden: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { isHidden.toggle() }
        } label: {
            Image("UI/eye").resizable().frame(width: 20, height: 20)
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 32, height: 32)
                .background(Color.fillSecondary, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(isHidden ? "Show balance" : "Hide balance")
    }
}

/// The search field of Markets and the picker.
struct SearchField: View {
    @Binding var query: String
    let identifier: String

    var body: some View {
        HStack(spacing: Spacing.s8) {
            Image("UI/search").resizable().frame(width: 18, height: 18)
                .foregroundStyle(Color.textSecondary)
                .accessibilityHidden(true)
            TextField("Search", text: $query)
                .textStyle(.bodyLarge)
                .foregroundStyle(Color.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, Spacing.s16)
        .frame(minHeight: 44)
        .background(Color.surfaceGlass, in: Capsule())
    }
}
