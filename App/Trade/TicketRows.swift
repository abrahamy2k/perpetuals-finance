import DesignSystem
import SwiftUI
import TradingCore

/// Leverage, Size (with the switch to type size) and Auto close.
struct TicketRows: View {
    let model: TicketModel
    @Binding var showsLeverage: Bool
    @Binding var showsAutoClose: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    /// `TP $200.64` and `SL $160.00`, whichever are set.
    private var autoCloseParts: [String] {
        [
            model.autoClose.takeProfit.map { "TP \(NumberFormat.price($0))" },
            model.autoClose.stopLoss.map { "SL \(NumberFormat.price($0))" },
        ]
        .compactMap { $0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    orderTypeLabel
                    Spacer()
                    OrderTypeControl(isLimit: model.isLimit, choose: model.choose(limit:))
                }
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    orderTypeLabel
                    OrderTypeControl(isLimit: model.isLimit, choose: model.choose(limit:))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            Button {
                showsLeverage = true
            } label: {
                row("Leverage", NumberFormat.leverage(model.leverage), symbol: "chevron.down")
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Leverage")
            .accessibilityValue(NumberFormat.leverage(model.leverage))
            .accessibilityIdentifier("ticket.leverage")

            let other = model.mode == .margin ? model.figures.size : model.figures.margin
            Button(action: model.switchMode) {
                row(
                    model.mode == .margin ? "Size" : "Margin", NumberFormat.dollars(other),
                    symbol: "arrow.up.arrow.down")
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(model.mode == .margin ? "Size" : "Margin")
            .accessibilityValue(NumberFormat.dollars(other))
            .accessibilityHint("Type the \(model.mode == .margin ? "size" : "margin") instead")
            .accessibilityIdentifier("ticket.switch")

            // The second position notice sits between Size and Auto close (Figma 1737:11786).
            if let notice = model.secondPosition {
                InlineNotice(text: notice, identifier: "ticket.secondPosition").padding(.top, Spacing.s8)
            }

            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            autoCloseLabel
                            Spacer()
                            autoCloseToggle
                        }
                        autoCloseSummary
                    }
                } else {
                    HStack {
                        autoCloseLabel
                        Spacer()
                        autoCloseSummary
                        autoCloseToggle
                    }
                }
            }
            .frame(minHeight: 44)
        }
        // The rows card (design-system.md §19.4): opaque glass, radius 20, 16 sides.
        .padding(.horizontal, Spacing.s16)
        .padding(.vertical, Spacing.s4)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var orderTypeLabel: some View {
        Text("Order type").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
    }

    private var autoCloseLabel: some View {
        Text("Auto close").textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
    }

    @ViewBuilder private var autoCloseSummary: some View {
        let parts = autoCloseParts
        if !parts.isEmpty {
            Button {
                showsAutoClose = true
            } label: {
                // On one line, or a line each: never a price in two pieces.
                ViewThatFits(in: .horizontal) {
                    Text(parts.joined(separator: " \u{00B7} ")).lineLimit(1)
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: Spacing.s2) {
                        ForEach(parts, id: \.self) { Text($0).amountLine() }
                    }
                }
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textPrimary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            // One label, on one line or two.
            .accessibilityLabel(parts.joined(separator: " \u{00B7} "))
            .accessibilityHint("Edit Auto close")
        }
    }

    private var autoCloseToggle: some View {
        Toggle(
            "Auto close",
            isOn: Binding(
                get: { !model.autoClose.isEmpty },
                set: { on in
                    if on { showsAutoClose = true } else { model.autoClose = .none }
                }
            )
        )
        .labelsHidden()
        .tint(Color.fillPrimary)
        .accessibilityIdentifier("ticket.autoClose")
    }

    private func row(_ label: String, _ value: String, symbol: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s8) {
                Text(label).foregroundStyle(Color.textSecondary)
                Spacer()
                figure(value, symbol: symbol)
            }
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(label).foregroundStyle(Color.textSecondary)
                figure(value, symbol: symbol)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textStyle(.wideLabel)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func figure(_ value: String, symbol: String) -> some View {
        HStack(spacing: Spacing.s8) {
            Text(value).foregroundStyle(Color.textPrimary).amountLine()
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
        }
    }
}
