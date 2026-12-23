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

extension View {
    /// The Home field, faded, behind the top of Markets and Wallet. It stays while the content scrolls away.
    func fieldBackground(height: CGFloat) -> some View {
        background(alignment: .top) { TopField(height: height) }
            .background(Color.bgCanvas.ignoresSafeArea())
    }
}

private struct TopField: View {
    let height: CGFloat
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        if !preferences.reduceTransparency {
            Color.clear
                .frame(height: height)
                .overlay(alignment: .top) { Image("Home/field-top").resizable().scaledToFill().frame(height: 650) }
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0), .init(color: .black, location: 0.3),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom)
                }
                .opacity(preferences.increaseContrast ? 0.45 : 0.8)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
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
