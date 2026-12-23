import DesignSystem
import SwiftUI
import TradingCore

/// The corner of the cards and of the quiet group, as the ticket's rows card.
let positionRadius: CGFloat = 20
/// Between a card's lines, and around its figure.
private let lineGap: CGFloat = 6
private let figureGap: CGFloat = 10

/// A position in Caution or Danger: the distance to liquidation is its headline. Caution is a grey word with its
/// threshold; only Danger takes colour and the triangle, and the figure itself stays white.
struct PositionCardView: View {
    @Environment(\.dangerColor) private var dangerColor
    let row: PositionRow
    /// Entry and time beside a twin, or the write being checked.
    var note: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                PositionName(row: row, style: .wideTicker)
                figure
                state
                PositionResult(row: row, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: Spacing.s12) {
                    HStack(spacing: Spacing.s8) {
                        CoinMark(ticker: row.ticker, size: 24)
                        PositionName(row: row, style: .wideTicker)
                    }
                    Spacer(minLength: 0)
                    PositionResult(row: row, alignment: .trailing).padding(.top, Spacing.s2)
                }
                figure.padding(.top, lineGap)
                state.padding(.top, figureGap)
            }
            if let note { PositionNote(text: note).padding(.top, lineGap) }
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: positionRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: positionRadius, style: .continuous).stroke(
                Color.borderStrong, lineWidth: 0.5)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var figure: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: figureGap))
        return layout {
            Text(row.distanceText).textStyle(.wideFigure).foregroundStyle(Color.textPrimary)
            VStack(alignment: .leading, spacing: 0) {
                Text("to liquidation")
                if let price = row.priceText { Text(price) }
            }
            .textStyle(.wideCaption)
            .foregroundStyle(Color.textSecondaryStrong)
        }
        .amountLine()
    }

    /// The word is what the price says now. On its way back to Safe the card stays, with this line empty.
    private var state: some View {
        stateWord.frame(minHeight: TextStyleToken.wideCaption.lineHeight, alignment: .leading)
    }

    @ViewBuilder private var stateWord: some View {
        if let label = row.rowLabel {
            HStack(alignment: .firstTextBaseline, spacing: lineGap) {
                if row.state == .danger {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                }
                // The card shows the short label; VoiceOver keeps the full one.
                Text(label).textStyle(.wideCaption).accessibilityLabel(row.stateWord ?? label)
            }
            .foregroundStyle(row.state == .danger ? dangerColor : Color.textSecondaryStrong)
        } else {
            Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
        }
    }
}

/// A Safe position: a quiet row. Its liquidation price is one tap away, and on the card the moment it leaves Safe.
struct PositionQuietRow: View {
    let row: PositionRow
    var note: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    text
                    PositionResult(row: row, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: Spacing.s12) {
                    CoinMark(ticker: row.ticker)
                    VStack(alignment: .leading, spacing: 0) { text }
                    Spacer(minLength: 0)
                    PositionResult(row: row, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.vertical, 14)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var text: some View {
        PositionName(row: row, style: .wideCardTitle)
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            Text(row.distanceText).foregroundStyle(Color.textPrimary)
            Text("to liquidation").foregroundStyle(Color.textSecondaryStrong)
        }
        .textStyle(.wideCaption)
        .amountLine()
        if let note { PositionNote(text: note) }
    }
}

/// `DOGE-USD Long 10X`; the side goes under the pair when both do not fit.
private struct PositionName: View {
    let row: PositionRow
    let style: TextStyleToken

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) { words }
            VStack(alignment: .leading, spacing: 0) { words }
        }
    }

    @ViewBuilder private var words: some View {
        Text(row.symbol).textStyle(style).foregroundStyle(Color.textPrimary).lineLimit(1)
        Text(row.sideText).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong).lineLimit(1)
    }
}

private struct PositionResult: View {
    let row: PositionRow
    let alignment: HorizontalAlignment

    private var color: Color {
        switch row.isGain {
        case true?: .textGain
        case false?: .textLoss
        case nil: .textSecondary
        }
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(row.pnlText).textStyle(.widePrice)
            Text(row.returnText).textStyle(.wideChange)
        }
        .foregroundStyle(color)
        .amountLine()
        .layoutPriority(1)
    }
}

private struct PositionNote: View {
    let text: String

    var body: some View {
        Text(text).textStyle(.wideChange).foregroundStyle(Color.textSecondaryStrong)
    }
}

extension View {
    /// One row of the open positions' quiet group: the group is drawn by its rows, so a position that changes form
    /// stays the same element, for the eye and for VoiceOver.
    func quietGroupRow(isFirst: Bool, isLast: Bool) -> some View {
        background { QuietGroupEdge(isFirst: isFirst, isLast: isLast) }
    }

    /// The quiet group: lesser than a card, for what needs no attention now.
    func quietGroup() -> some View {
        let shape = RoundedRectangle(cornerRadius: positionRadius, style: .continuous)
        return background(Color.bgRaised.opacity(0.55), in: shape)
            .overlay { shape.stroke(Color.borderSubtle, lineWidth: 0.5) }
    }
}

/// A row's share of the quiet group: its ground, both sides of the rim, the top as rim or divider, and the bottom under
/// the last row only.
private struct QuietGroupEdge: View {
    let isFirst: Bool
    let isLast: Bool

    var body: some View {
        GeometryReader { proxy in
            let edge = edge(proxy.size)
            ZStack {
                edge.fill(Color.bgRaised.opacity(0.55))
                edge.stroke(Color.borderSubtle, lineWidth: 0.5)
            }
        }
    }

    /// Open at the bottom unless it is the last: the next row draws the line between them.
    private func edge(_ size: CGSize) -> Path {
        let top = isFirst ? positionRadius : 0
        let bottom = isLast ? positionRadius : 0
        let (right, down) = (size.width, size.height)
        return Path { path in
            path.move(to: CGPoint(x: 0, y: down - bottom))
            corner(&path, at: CGPoint(x: 0, y: 0), to: CGPoint(x: right, y: 0), radius: top)
            corner(&path, at: CGPoint(x: right, y: 0), to: CGPoint(x: right, y: down), radius: top)
            path.addLine(to: CGPoint(x: right, y: down - bottom))
            guard isLast else { return }
            corner(&path, at: CGPoint(x: right, y: down), to: CGPoint(x: 0, y: down), radius: bottom)
            corner(&path, at: CGPoint(x: 0, y: down), to: CGPoint(x: 0, y: 0), radius: bottom)
        }
    }

    /// Goes to a corner and round it, towards the next one.
    private func corner(_ path: inout Path, at corner: CGPoint, to next: CGPoint, radius: CGFloat) {
        if radius > 0 {
            path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
        } else {
            path.addLine(to: corner)
        }
    }
}
