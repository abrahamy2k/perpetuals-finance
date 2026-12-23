import DesignSystem
import SwiftUI

/// The teal primary button of sheets and results. Disabled, it turns grey and keeps its label.
struct PrimaryButtonStyle: ButtonStyle {
    /// Disabled beside a disabled secondary (Add margin and Close on a position): both read the same, hollow.
    var hollowWhenDisabled = false
    /// Told when a finger lands on it and when it lifts or leaves.
    var pressed: ((Bool) -> Void)?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        if hollowWhenDisabled && !isEnabled {
            HollowDisabledLabel(label: configuration.label)
        } else {
            filled(configuration).givesWay(configuration.isPressed)
                .onChange(of: configuration.isPressed) { _, isDown in pressed?(isDown) }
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
                        : Color.surfaceGlass
                )
            )
            .contentShape(Capsule())
    }
}

/// The quiet button beside a primary one, as Done on a result.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        if isEnabled {
            filled(configuration).givesWay(configuration.isPressed)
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
    }
}

/// Button / Secondary, State=Disabled: no glass fill and no glass effect, a 1 pt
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

/// The round close button at the leading edge of a sheet header.
struct SheetCloseButton: View {
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 44, height: 44)
                .background(Color.fillSecondary, in: Circle())
                .overlay(Circle().stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Close")
    }
}

/// A sheet header: close at the leading edge, the title centred. At the accessibility sizes the title takes a line of
/// its own under the buttons, from the left.
struct SheetHeader: View {
    let title: String
    /// False while something is being sent: the sheet waits for the answer.
    var canClose = true
    let close: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                closeButton
                titleText.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            ZStack {
                titleText.padding(.horizontal, 56)
                closeButton
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .textStyle(.brandSheetTitle)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private var closeButton: some View {
        HStack {
            SheetCloseButton(close: close).disabled(!canClose)
            Spacer()
        }
    }
}

/// A label and value row, as on Review and Sent.
struct FigureRow: View {
    let label: String
    let value: String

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
        // Labels sit on glass in sheets: secondary on glass is white at 72%.
        Text(label).textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
    }

    private var valueText: some View {
        Text(value).textStyle(.widePrice).foregroundStyle(Color.textPrimary)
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
        .buttonStyle(PressStyle())
        .accessibilityIdentifier(identifier ?? title)
    }
}
