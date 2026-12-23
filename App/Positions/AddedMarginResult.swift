import DesignSystem
import SwiftUI
import TradingCore

struct AddedMargin: Equatable {
    let amount: Decimal
    let before: PositionSnapshot
    let after: PositionSnapshot
}

/// Added (Figma 1737:11650): the room coming back, confirmed in the type. "4.3% → 6.9%": the before figure in its
/// state style and grey (the past), the after figure stepping once from the before style to its own, 620 ms in: it has
/// arrived by 360 ms, then the figure holds so the widening has something to be compared with. Then its state, because
/// a typed amount can leave it in Caution, and what changed.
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
        // From the top and the left, as every ending, with Done at the foot: the sheet keeps the height of its form.
        VStack(spacing: Spacing.s16) {
            // At accessibility sizes the sheet is full height and what does not fit scrolls above Done.
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(alignment: .leading, spacing: Spacing.s32) {
                    Text("Margin added")
                        .textStyle(.titleLevelOne)
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Margin added. \(copy.spoken)")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("addMargin.result")
                    room(copy)
                    VStack(spacing: Spacing.s16) {
                        ForEach(copy.changes) { ChangeRow(change: $0) }
                    }
                    .padding(.top, Spacing.s24)
                    .overlay(alignment: .top) { Rectangle().fill(Color.borderSubtle).frame(height: 1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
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

    /// The two figures on one line, or the after one on its own when they do not fit.
    private func room(_ copy: AddMarginResultCopy) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    past(copy).lineLimit(1).fixedSize()
                    now(copy).lineLimit(1).fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    past(copy).amountLine()
                    now(copy).amountLine()
                }
            }
            Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
            StateLine(state: added.after.assessment.state, text: added.after.assessment.meterLabel)
                .padding(.top, Spacing.s8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            copy.changeLine.replacingOccurrences(of: "\u{2192}", with: "to") + ", "
                + added.after.assessment.spokenState
        )
        .accessibilityIdentifier("addMargin.change")
    }

    private func past(_ copy: AddMarginResultCopy) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            DistanceFigure(text: copy.beforeFigure, state: added.before.assessment.state, color: .textSecondary)
            Text("\u{2192}").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
        }
    }

    /// Its final width is reserved, so the arrow and the before figure stay still as it widens.
    private func now(_ copy: AddMarginResultCopy) -> some View {
        DistanceFigure(text: copy.afterFigure, state: added.after.assessment.state, size: .screen)
            .hidden()
            .overlay(alignment: .leading) {
                DistanceFigure(text: copy.afterFigure, state: shownState, size: .screen)
            }
    }
}

/// `Margin  $200.00 → $222.00`, the past in grey. When they do not fit side by side the values go under the name, and
/// may break after the arrow.
private struct ChangeRow: View {
    let change: FigureChange

    private var values: Text {
        // The arrow never starts a line.
        let past = Text("\(change.before)\u{00A0}\u{2192} ").foregroundStyle(Color.textSecondary)
        return Text("\(past)\(change.after)")
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s12) {
                name.fixedSize()
                Spacer(minLength: 0)
                values.lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: Spacing.s4) {
                name
                values
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textStyle(.widePrice)
        .foregroundStyle(Color.textPrimary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(change.name), \(change.before) to \(change.after)")
    }

    private var name: some View {
        Text(change.name).textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
    }
}
