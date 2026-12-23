import DesignSystem
import SwiftUI
import TradingCore

/// Home's away event line (design-system.md §18.5): liquidated keeps the Danger triangle in risk colour; take
/// profit and stop loss have no glyph and read in text/secondary. Trailing View; it stays until View or 24 h.
struct AwayLineView: View {
    @Environment(\.dangerColor) private var dangerColor
    @Environment(\.dynamicTypeSize) private var typeSize
    let slot: HomeSlot
    let view: () -> Void

    private var isLiquidation: Bool {
        if case .away(let event) = slot { return event.kind == .liquidated }
        return false
    }

    var body: some View {
        // At accessibility sizes the text wraps and View moves under it, as on the risk line.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s8))
            : AnyLayout(HStackLayout(spacing: Spacing.s8))
        return layout {
            // At accessibility sizes the triangle sits above the text, so the text wraps across the full width.
            let inner =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s8))
            inner {
                if isLiquidation {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(dangerColor)
                        .accessibilityHidden(true)
                }
                // At accessibility sizes it breaks at the dot, as the ticket's line does, so no line starts with one.
                Text(typeSize.isAccessibilitySize ? stackedText : slot.text)
                    .textStyle(.wideLabel)
                    .foregroundStyle(isLiquidation ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.9)
                    .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            Button(action: view) {
                Text("View")
                    .textStyle(.brandLink)
                    .foregroundStyle(Color.brandAccentSoft)
                    // Under the text at accessibility sizes, it starts where the text does.
                    .padding(.leading, typeSize.isAccessibilitySize ? 0 : Spacing.s12)
                    .padding(.trailing, Spacing.s12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        }
        .padding(.leading, Spacing.s16)
        .padding(.trailing, Spacing.s4)
        .padding(.vertical, Spacing.s4)
        // Stacked at accessibility sizes, the card would hug its text: it fills the column, as the delayed card does.
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.awayLine")
    }

    private var stackedText: String { slot.text.replacingOccurrences(of: " \u{00B7} ", with: "\n") }

    private var accessibilityText: String {
        if case .away(let event) = slot { return event.bannerText }
        return slot.text + "."
    }
}

/// A status banner in Home's layout (design-system.md §18.6): Prices delayed, or not updating with Try again.
struct HomeStatusBanner: View {
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.s8) {
            Label(text, systemImage: "clock")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.s8)
            if let retry {
                TextLink(title: "Try again", identifier: "feed.retry", action: retry)
            }
        }
        .padding(.horizontal, Spacing.s12)
        .padding(.vertical, Spacing.s4)
        .frame(minHeight: 44)
        .background(Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.status")
    }
}

/// Card / WhileYouWereAway (design-system.md §18.5): what ended while the app was closed, in the event's sentence.
/// View opens it and takes the card away.
struct WhileAwayCard: View {
    let events: [AwayEvent]
    let view: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            Text("While you were away").textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let text = AwayEvent.whileAwayText(events) {
                Text(text)
                    .textStyle(.wideLabel)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: view) {
                Text("View")
                    .textStyle(.brandLink)
                    .foregroundStyle(Color.brandAccentSoft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(events.count == 1 ? "View position" : "View positions")
            .accessibilityIdentifier("home.whileAway.view")
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.whileAway")
    }
}
