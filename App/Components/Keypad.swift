import DesignSystem
import SwiftUI
import TradingCore

/// The amount keypad of the Send and Trade sheets. It keeps its size under Dynamic Type, as the
/// system keyboard does, and shows the Large Content Viewer on touch and hold.
struct Keypad: View {
    /// Prefix of the keys' identifiers, so two keypads on screen stay distinct in tests.
    var identifier = "key"
    let press: (AmountInput.Key) -> Void

    private static let letters = ["", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.s8), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Spacing.s8) {
            ForEach(1...9, id: \.self) { digit in
                key(label: "\(digit)", letters: Self.letters[digit - 1], filled: true) { press(.digit(digit)) }
            }
            key(label: ".", letters: "", filled: false) { press(.decimalSeparator) }
                .accessibilityLabel("Decimal point")
            key(label: "0", letters: "", filled: true) { press(.digit(0)) }
            Button {
                press(.delete)
            } label: {
                Image(systemName: "delete.backward")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Color.iconPrimary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(KeyStyle(filled: false))
            .accessibilityLabel("Delete")
            .accessibilityIdentifier("\(identifier).delete")
            .accessibilityShowsLargeContentViewer()
        }
    }

    private func key(label: String, letters: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(label).textStyle(.keypadDigit)
                if !letters.isEmpty {
                    Text(letters).textStyle(.keypadLetters).foregroundStyle(Color.keypadLetters)
                        // Tracking also follows the last letter: the same 1.5 pt before the first keeps them centred.
                        .padding(.leading, 1.5)
                }
            }
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(KeyStyle(filled: filled))
        .accessibilityLabel(label)
        .accessibilityIdentifier("\(identifier).\(label)")
        .accessibilityShowsLargeContentViewer()
    }
}

private struct KeyStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if filled || configuration.isPressed {
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .fill(configuration.isPressed ? Color.surfaceGlassStrong : Color.surfaceGlass)
                        .strokeBorder(filled ? Color.glassRim : .clear, lineWidth: 0.5)
                }
            }
            .pressFeedback(configuration.isPressed)
    }
}
