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
            Text("Arbitrum address")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)

            field

            if state == .invalid {
                Text("Not a valid Arbitrum address.")
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textLoss)
                    .accessibilityIdentifier("send.address.invalid")
            }
            pasteButton.padding(.top, Spacing.s8)
        }
        // A valid one says nothing to the eye; it is still said to VoiceOver.
        .onChange(of: state) { _, new in
            if new.address != nil {
                AccessibilityNotification.Announcement("Valid address").post()
            } else if new == .invalid {
                AccessibilityNotification.Announcement("Not a valid Arbitrum address.").post()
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
            .accessibilityLabel("Arbitrum address")
            .accessibilityIdentifier("send.address")
    }

    private var borderColor: Color {
        switch state {
        case .invalid: .textPrimary
        default: preferences.increaseContrast ? .borderStrong : .borderGlass
        }
    }
}
