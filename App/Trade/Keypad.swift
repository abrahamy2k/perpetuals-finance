import DesignSystem
import SwiftUI
import TradingCore

/// The amount keypad: digits, the decimal point and delete, on glass keys.
struct Keypad: View {
    let onKey: (AmountInput.Key) -> Void

    private let rows: [[AmountInput.Key?]] = [
        [.digit(1), .digit(2), .digit(3)],
        [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)],
        [.decimalSeparator, .digit(0), .delete],
    ]

    var body: some View {
        GlassEffectContainer(spacing: Spacing.s8) {
            VStack(spacing: Spacing.s8) {
                ForEach(rows.indices, id: \.self) { row in
                    HStack(spacing: Spacing.s8) {
                        ForEach(rows[row].indices, id: \.self) { column in
                            if let key = rows[row][column] {
                                keyButton(key)
                            }
                        }
                    }
                }
            }
        }
    }

    private func keyButton(_ key: AmountInput.Key) -> some View {
        Button {
            onKey(key)
        } label: {
            label(for: key)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .modifier(KeyGlass(isDigit: isDigit(key)))
        .accessibilityLabel(accessibilityName(for: key))
    }

    @ViewBuilder private func label(for key: AmountInput.Key) -> some View {
        switch key {
        case .digit(let digit): Text("\(digit)")
        case .decimalSeparator: Text(".")
        case .delete: Image(systemName: "delete.left")
        }
    }

    private func isDigit(_ key: AmountInput.Key) -> Bool {
        if case .digit = key { return true }
        return false
    }

    private func accessibilityName(for key: AmountInput.Key) -> String {
        switch key {
        case .digit(let digit): "\(digit)"
        case .decimalSeparator: "Decimal point"
        case .delete: "Delete"
        }
    }
}

/// Digit keys sit on glass; the point and delete stay bare, as on the system keypad.
private struct KeyGlass: ViewModifier {
    let isDigit: Bool

    func body(content: Content) -> some View {
        if isDigit {
            content.glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.md))
        } else {
            content
        }
    }
}
