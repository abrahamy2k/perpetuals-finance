import DesignSystem
import SwiftUI
import TradingCore

/// Field / Address (Figma 1671:13299): Empty, Valid, Invalid. Paste uses the system Paste button,
/// so reading the clipboard never asks for permission. No scan: there is no camera in this build.
struct AddressField: View {
    @Binding var text: String
    let state: AddressFieldState

    @FocusState private var isFocused: Bool
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            Text("To \u{00B7} \(SendRules.network) address")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)

            field

            switch state {
            case .empty:
                pasteButton
            case .valid:
                Text("Valid Arbitrum address")
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                Button {
                    text = ""
                    isFocused = true
                } label: {
                    Text("Paste a different address")
                        .textStyle(.brandLink)
                        .foregroundStyle(Color.brandAccentSoft)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            case .invalid:
                Label {
                    Text("This is not a valid Arbitrum address. Check it and paste it again.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textPrimary)
                .accessibilityIdentifier("send.address.invalid")
            }
        }
    }

    private var pasteButton: some View {
        let binding = $text
        return PasteButton(payloadType: String.self) { strings in
            guard let first = strings.first else { return }
            Task { @MainActor in binding.wrappedValue = first }
        }
        .buttonBorderShape(.capsule)
        .labelStyle(.titleOnly)
        .controlSize(.large)
        .tint(Color.surfaceTintStrongOpaque)
        .frame(maxWidth: .infinity)
    }

    private var field: some View {
        TextField("Paste or type an address", text: $text, axis: .vertical)
            .textStyle(.bodyDefault)
            .foregroundStyle(Color.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .submitLabel(.done)
            .focused($isFocused)
            .onChange(of: text) { _, new in
                // Return ends editing: an address never holds a line break.
                guard new.contains("\n") else { return }
                text = new.replacingOccurrences(of: "\n", with: "")
                isFocused = false
            }
            .lineLimit(1...3)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(minHeight: 48)
            .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    .stroke(borderColor, lineWidth: state == .invalid ? 1 : 0.5)
            )
            .accessibilityLabel("To, \(SendRules.network) address")
            .accessibilityIdentifier("send.address")
    }

    private var borderColor: Color {
        switch state {
        case .invalid: .textPrimary
        default: preferences.increaseContrast ? .borderStrong : .borderGlass
        }
    }
}
