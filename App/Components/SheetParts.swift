import DesignSystem
import SwiftUI

/// The ground of a note: white at 6% on whatever it stands on.
struct NoteGround: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, Spacing.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceNote, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

/// A note in a sheet: why an amount does not go through, or what happened to it.
struct InlineNote: View {
    let text: String
    var identifier = "note"

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s8) {
            TablerIcon(name: "info-circle")
            Text(text).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondaryStrong)
        .modifier(NoteGround())
        .transition(.opacity)
    }
}

/// An amount chip of a sheet, 44 pt high.
struct SheetChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .textStyle(.labelChip)
                .foregroundStyle(isSelected ? Color.bgCanvas : Color.textPrimary)
                .padding(.horizontal, Spacing.s16)
                .frame(minWidth: 72, minHeight: 44)
                .background(Capsule().fill(isSelected ? Color.textPrimary : Color.surfaceGlass))
                .overlay(Capsule().strokeBorder(isSelected ? .clear : Color.borderGlass, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .opacity(isEnabled || isSelected ? 1 : 0.4)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The label of a button that sends, with its spinner while there is no answer.
struct BusyLabel: View {
    let title: String
    let isBusy: Bool

    var body: some View {
        HStack(spacing: Spacing.s8) {
            if isBusy { ProgressView().tint(Color.textPrimary) }
            Text(title)
        }
    }
}

/// A sheet as tall as what it holds, on the sheet's glass.
private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = 480
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
            content
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s16)
                .padding(.bottom, Spacing.s8)
                .fixedSize(horizontal: false, vertical: !typeSize.isAccessibilitySize)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    height = ceil($0 / 4) * 4
                }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .height(height)])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }
}

extension View {
    func fittedSheet() -> some View { modifier(FittedSheet()) }
}
