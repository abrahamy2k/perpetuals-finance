import DesignSystem
import SwiftUI
import TradingCore

/// A button at the foot of an ending.
struct EndingAction {
    let title: String
    let identifier: String
    let action: () -> Void
}

/// How everything ends, one layout on the grain field: the title, one figure with its two lines, a hairline, the rows
/// and the buttons at the foot. No check and no sentence.
struct EndingView<Reading: View>: View {
    let words: EndingWords
    let done: EndingAction
    var primary: EndingAction?
    /// The rows of a position that opens come in after its distance is drawn.
    var birth: MeterBirth?
    /// In place of the figure: the distance of a position that has opened.
    @ViewBuilder let reading: Reading

    @AccessibilityFocusState private var titleIsFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s32) {
                Text(words.title)
                    .textStyle(.wideTitle)
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleIsFocused)
                    .accessibilityIdentifier("ending.title")
                    .background(NoticeTitle(isQuiet: birth?.hasLanded == false))
                if !words.figure.isEmpty { figure }
                reading
                VStack(alignment: .leading, spacing: Spacing.s16) {
                    Rectangle().fill(Color.borderSubtle).frame(height: 1).padding(.bottom, Spacing.s8)
                    ForEach(words.rows, id: \.label) { FigureRow(label: $0.label, value: $0.value) }
                    ForEach(words.notes, id: \.self) { note in
                        Text(note)
                            .textStyle(words.rows.isEmpty ? .wideLabel : .wideCaption)
                            .foregroundStyle(words.rows.isEmpty ? Color.textPrimary : Color.textSecondaryStrong)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("ending.note")
                    }
                }
                .follows(birth)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.s16)
            .padding(.top, Spacing.s32)
            .padding(.bottom, Spacing.s24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        // On the grain field, as every full screen (design-system.md §18.7).
        .background { GrainField().ignoresSafeArea() }
        .onAppear { titleIsFocused = true }
        .onChange(of: words.title) { titleIsFocused = true }
    }

    private var figure: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s12) { figureParts }
            VStack(alignment: .leading, spacing: 0) { figureParts }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken)
        .accessibilityIdentifier("ending.figure")
    }

    @ViewBuilder private var figureParts: some View {
        Text(words.figure)
            .textStyle(.wideBalance)
            .foregroundStyle(tone)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(words.lines, id: \.self) { Text($0) }
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondaryStrong)
        .fixedSize()
    }

    private var tone: Color {
        switch words.tone {
        case .gain: .textGain
        case .loss: .textLoss
        case .plain: .textPrimary
        case .quiet: .textSecondary
        }
    }

    /// At the foot whatever the height, with the rest passing under them.
    private var buttons: some View {
        HStack(spacing: Spacing.s12) {
            Button(done.title, action: done.action)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(done.identifier)
            if let primary {
                Button(primary.title, action: primary.action)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier(primary.identifier)
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s24)
        .padding(.bottom, Spacing.s8)
        .background {
            LinearGradient(
                stops: [
                    .init(color: Color.bgCanvas.opacity(0), location: 0), .init(color: Color.bgCanvas, location: 0.3),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
}

extension EndingView where Reading == EmptyView {
    init(words: EndingWords, done: EndingAction, primary: EndingAction? = nil) {
        self.init(words: words, done: done, primary: primary) { EmptyView() }
    }
}
