import DesignSystem
import SwiftUI
import TradingCore

struct AddedMargin: Equatable {
    let amount: Decimal
    let before: PositionSnapshot
    let after: PositionSnapshot
}

/// P4 Added (Figma 1737:11650): the room coming back, confirmed in the type. "4.3% → 6.9% to
/// liquidation": the before figure in its state style and text/secondary (the past), the after figure in
/// text/primary stepping once from the before style to its own, 620 ms in: it has arrived by 360 ms, then
/// the figure holds so the widening has something to be compared with. Then the rows and the note.
struct AddedMarginResult: View {
    let added: AddedMargin
    let done: () -> Void

    @State private var arrived = false
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The state whose style the after figure takes: the one before until the step, its own from the first frame
    /// under Reduce Motion.
    private var shownState: RiskState {
        arrived || reduceMotion ? added.after.assessment.state : added.before.assessment.state
    }

    var body: some View {
        let copy = AddMarginResultCopy(amount: added.amount, before: added.before, after: added.after)
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s8))
        VStack(spacing: Spacing.s16) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Color.brandAccentSoft)
                .frame(width: 52, height: 52)
                .background(Color.surfaceGlass, in: Circle())
                .accessibilityHidden(true)
            Text(copy.headline)
                .textStyle(.brandButton)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("addMargin.result")
            // The after figure at display size (40 pt, capped at 64) in its state width; the before figure smaller
            // and grey, the past.
            layout {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    DistanceFigure(text: copy.beforeFigure, state: added.before.assessment.state, color: .textSecondary)
                    Text("\u{2192}").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                    // The row reserves the final width, so the arrow and the before figure stay still as it widens.
                    DistanceFigure(text: copy.afterFigure, state: added.after.assessment.state, size: .display)
                        .hidden()
                        .overlay(alignment: .leading) {
                            DistanceFigure(text: copy.afterFigure, state: shownState, size: .display)
                        }
                }
                Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
            .amountLine()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(copy.changeLine.replacingOccurrences(of: "\u{2192}", with: "to"))
            .accessibilityIdentifier("addMargin.change")
            VStack(spacing: Spacing.s12) {
                FigureRow(label: "Margin", value: copy.marginRow)
                FigureRow(label: "Leverage", value: copy.leverageRow)
                FigureRow(label: "State", value: copy.stateRow)
            }
            Text(copy.note)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Done", action: Haptics.acting(done))
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("addMargin.done")
        }
        // Cancelled when the sheet closes, so an early Done never steps.
        .task {
            try? await Task.sleep(for: .milliseconds(620))
            guard !Task.isCancelled else { return }
            arrived = true
        }
    }
}
