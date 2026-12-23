import DesignSystem
import SwiftUI
import TradingCore

/// How everything ends, on a screen of its own: the field, what it says, and its buttons at the foot. What does not fit
/// scrolls under them. It counts as something that covers the tabs, on purpose, also when it is the screen of a
/// position: an event is told above its title, and a tap only dismisses it.
struct EndingScreen: View {
    let ending: Ending
    let done: EndingButton
    var primary: EndingButton?
    /// Told the height of the buttons, so a confirmation floats over them.
    var reportFoot: (CGFloat) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                EndingContent(title: ending.title, rows: ending.rows, notes: ending.notes) {
                    EndingFigure(ending: ending)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .bottomScrollEdge(padding: Spacing.s24)
            .keepsEventsAbove()
            EndingButtons(done: done, primary: primary)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { reportFoot($0) }
        }
        .background { GrainField().ignoresSafeArea() }
    }
}

/// The title, what stands for the figure, a hairline and the rows. No check and no sentence.
struct EndingContent<Figure: View>: View {
    let title: String
    let rows: [Ending.Row]
    var notes: [String] = []
    var titleOpacity = 1.0
    var rowsOpacity = 1.0
    @ViewBuilder let figure: Figure

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s32) {
            Text(title)
                .textStyle(.titleLevelOne)
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .opacity(titleOpacity)
            figure
            VStack(alignment: .leading, spacing: Spacing.s16) {
                ForEach(rows) { FigureRow(label: $0.name, value: $0.value) }
                ForEach(notes, id: \.self) { note in
                    Text(note)
                        .textStyle(rows.isEmpty ? .wideLabel : .wideCaption)
                        .foregroundStyle(rows.isEmpty ? Color.textPrimary : Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, Spacing.s24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Color.borderSubtle).frame(height: 1) }
            .opacity(rowsOpacity)
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s8)
        .padding(.bottom, Spacing.s24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The figure of an ending with its two lines beside it, or under it when they do not fit. The figure is never cut, and
/// gets smaller only when a line of its own is too short for it. VoiceOver hears it as one phrase.
struct EndingFigure: View {
    let ending: Ending

    private var color: Color {
        switch ending.tone {
        case .gain: .textGain
        case .loss: .textLoss
        case .plain: .textPrimary
        case .quiet: .textSecondary
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s12) {
                figure.lineLimit(1).fixedSize()
                lines.lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                figure.amountLine()
                lines
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ending.spoken)
        .accessibilityIdentifier("ending.figure")
    }

    private var figure: some View {
        Text(ending.figure).textStyle(.wideBalance).foregroundStyle(color)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ending.lines, id: \.self) { Text($0) }
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondary)
    }
}

struct EndingButton {
    let title: String
    let identifier: String
    let action: () -> Void
}

/// Done on the left, and what comes next beside it, if anything does.
struct EndingButtons: View {
    let done: EndingButton
    var primary: EndingButton?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s12) { buttons }
            VStack(spacing: Spacing.s12) { buttons }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.vertical, Spacing.s8)
    }

    @ViewBuilder private var buttons: some View {
        Button(done.title, action: Haptics.acting(done.action))
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(done.identifier)
        if let primary {
            Button(primary.title, action: primary.action)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(primary.identifier)
        }
    }
}
