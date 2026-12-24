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
/// text/primary stepping once from the before style to its own, 620 ms in: the sheet settles in about 420 ms, then
/// the figure holds for 200 ms so the widening has something to be compared with. Then the rows and the note.
struct AddedMarginResult: View {
    let added: AddedMargin
    let done: () -> Void
    let measured: (CGFloat) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var arrived = false
    @AccessibilityFocusState private var titleIsFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The state whose style the after figure takes: the one before until the step, its own from the first frame
    /// under Reduce Motion.
    private var shownState: RiskState {
        arrived || reduceMotion ? added.after.assessment.state : added.before.assessment.state
    }

    var body: some View {
        let copy = AddMarginResultCopy(amount: added.amount, before: added.before, after: added.after)
        ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
            VStack(spacing: Spacing.s24) {
                VStack(spacing: Spacing.s16) {
                    Text("Margin added")
                        .textStyle(.wideTitle)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleIsFocused)
                        .accessibilityHint(copy.headline + " " + copy.note)
                        .accessibilityIdentifier("addMargin.result")
                        .background(NoticeTitle(isQuiet: !arrived && !reduceMotion))
                    change(copy)
                }
                VStack(spacing: Spacing.s12) {
                    FigureRow(label: "Margin", value: copy.marginRow)
                    FigureRow(label: "Leverage", value: copy.leverageRow)
                    FigureRow(label: "Liquidation price", value: copy.liquidationRow)
                }
                Button("Done", action: done)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("addMargin.done")
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s24)
            .padding(.bottom, Spacing.s8)
            .fixedSize(horizontal: false, vertical: !typeSize.isAccessibilitySize)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                measured(ceil($0 / 4) * 4)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Cancelled when the sheet closes, so an early Done never steps.
        .onAppear { titleIsFocused = true }
        .task {
            try? await Task.sleep(for: .milliseconds(620))
            guard !Task.isCancelled else { return }
            arrived = true
        }
    }
    /// The after figure at display size in its state's width; the before figure smaller and grey, the past.
    private func change(_ copy: AddMarginResultCopy) -> some View {
        VStack(spacing: Spacing.s2) {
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
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            DistanceState(reading: PositionReading(snapshot: added.after)).padding(.top, Spacing.s8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.changeLine.replacingOccurrences(of: "\u{2192}", with: "to"))
        .accessibilityValue(added.after.assessment.label ?? TicketCopy.noWarning)
        .accessibilityIdentifier("addMargin.change")
    }
}
