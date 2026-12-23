import DesignSystem
import SwiftUI

/// The teal primary button of sheets and results. Disabled, it turns grey and keeps its label;
/// the grey is opaque, so a teal button behind a glass sheet never shows through it.
struct PrimaryButtonStyle: ButtonStyle {
    /// Disabled beside a disabled secondary (P2 Add margin and Close): both read the same, hollow (§19.2).
    var hollowWhenDisabled = false
    /// A press has begun, or is over: the figures it acts on stand still between the two.
    var onPressing: ((Bool) -> Void)?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        if hollowWhenDisabled && !isEnabled {
            HollowDisabledLabel(label: configuration.label)
        } else {
            filled(configuration)
        }
    }

    private func filled(_ configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.brandButton)
            .foregroundStyle(isEnabled ? Color.textPrimary : Color.textMuted)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Spacing.s16)
            .background(
                Capsule().fill(
                    isEnabled
                        ? (configuration.isPressed ? Color.fillPrimaryPressed : Color.fillPrimary)
                        : Color.surfaceTintStrongOpaque
                )
            )
            .contentShape(Capsule())
            .pressFeedback(configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in onPressing?(pressed) }
    }
}

/// The quiet button beside a primary one, as Done on a result.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        if isEnabled {
            filled(configuration)
        } else {
            HollowDisabledLabel(label: configuration.label)
        }
    }

    private func filled(_ configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.brandButton)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Spacing.s16)
            .background(
                Capsule().fill(configuration.isPressed ? Color.surfaceGlassStrong : Color.surfaceTintStrongOpaque)
            )
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
            .contentShape(Capsule())
            .pressFeedback(configuration.isPressed)
    }
}

/// Button / Secondary, State=Disabled (design-system.md §19.2): no glass fill and no glass effect, a 1 pt
/// border/subtle outline, the label in text/muted (5.3:1 on canvas). The same under Reduce Transparency.
private struct HollowDisabledLabel<Label: View>: View {
    let label: Label

    var body: some View {
        label
            .textStyle(.brandButton)
            .foregroundStyle(Color.textMuted)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Spacing.s16)
            .overlay(Capsule().stroke(Color.borderSubtle, lineWidth: 1))
            .contentShape(Capsule())
    }
}

/// A round glass button with one of the app's own icons: close on a sheet, back on a pushed screen.
struct RoundGlassButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("UI/\(icon)")
                .resizable()
                .frame(width: 20, height: 20)
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .roundGlass(in: Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }
}

/// A sheet header, 44 pt high: close at the leading edge, the title centred.
struct SheetHeader: View {
    let title: String
    /// A word at the trailing edge that changes how the sheet is used.
    var action: TextLink?
    /// What the sheet sent has no answer yet: it cannot be left.
    var isSending = false
    let close: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .textStyle(.brandSheetTitle)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 56)
            HStack {
                RoundGlassButton(icon: "x", label: "Close", action: close)
                    .disabled(isSending)
                    .opacity(isSending ? 0.5 : 1)
                Spacer()
                action
            }
        }
        .frame(minHeight: 44)
        .background(NoticeTitle(isQuiet: isSending))
    }
}

/// A label and value row, as on Review and Sent.
struct FigureRow: View {
    let label: String
    let value: String
    var tone = Color.textPrimary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                labelText
                Spacer(minLength: Spacing.s12)
                valueText
            }
            VStack(alignment: .leading, spacing: Spacing.s2) {
                labelText
                valueText
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var labelText: some View {
        // Labels sit on glass in sheets: secondary on glass is white at 72% (design-system.md §14).
        Text(label).textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
    }

    private var valueText: some View {
        Text(value).textStyle(.widePrice).foregroundStyle(tone)
            .accessibilityLabel(value.hasPrefix("\u{2022}") ? "Hidden" : value)
    }
}

/// An inline text action in the accent, with a 44 pt target around its words.
struct TextLink: View {
    let title: String
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .textStyle(.brandLink)
                .foregroundStyle(Color.brandAccentSoft)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityIdentifier(identifier ?? title)
    }
}
