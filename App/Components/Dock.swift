import DesignSystem
import SwiftUI

/// The dock: four labelled tabs in a glass pill and Trade in its own glass circle, with the icon and
/// the name it has on Home. The plus means Add funds, nowhere else.
struct Dock: View {
    @Binding var selection: AppTab
    let newTrade: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: Spacing.s12) {
            HStack(spacing: Spacing.s12) {
                HStack(spacing: 0) {
                    ForEach(AppTab.allCases) { tab in
                        DockTab(tab: tab, isSelected: tab == selection) { selection = tab }
                    }
                }
                .padding(.horizontal, Spacing.s4)
                .frame(height: 64)
                .dockGlass(in: Capsule())

                Button(action: newTrade) {
                    Image("UI/trade")
                        .resizable()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(Color.iconPrimary)
                        .frame(width: 64, height: 64)
                        .contentShape(Circle())
                }
                .buttonStyle(.press)
                .dockGlass(in: Circle())
                .accessibilityLabel("Trade")
                .accessibilityShowsLargeContentViewer {
                    Label {
                        Text("Trade")
                    } icon: {
                        Image("UI/trade")
                    }
                }
            }
        }
        .enters(9)
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .background(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: Color.bgCanvas.opacity(0), location: 0),
                    .init(color: Color.bgCanvas, location: 0.28),
                    .init(color: Color.bgCanvas, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
}

private struct DockTab: View {
    let tab: AppTab
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: Spacing.s4) {
                Image(tab.icon)
                    .resizable()
                    .frame(width: 24, height: 24)
                Text(tab.title)
                    .textStyle(.brandTabLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.brandAccentSoft : Color.textSecondaryStrong)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.brandAccent.opacity(0.28))
                        .frame(width: 56, height: 44)
                        .blur(radius: 7)
                        .offset(y: -8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(tab.title)
            } icon: {
                Image(tab.icon)
            }
        }
        .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
    }
}
