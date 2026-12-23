import DesignSystem
import SwiftUI

/// The dock: four labelled tabs in a glass pill and Trade in its own glass circle, with the icon Home uses.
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
                .buttonStyle(.plain)
                .dockGlass(in: Circle())
                .accessibilityLabel("Trade")
                .accessibilityIdentifier("dock.trade")
                .accessibilityShowsLargeContentViewer {
                    Label {
                        Text("Trade")
                    } icon: {
                        Image("UI/trade")
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .background(alignment: .top) {
            // Content fades into the field before it reaches the dock.
            FieldSlice()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.28),
                            .init(color: .black, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .ignoresSafeArea(edges: .bottom)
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
                    Capsule()
                        .fill(Color.brandAccent.opacity(0.24))
                        .frame(width: 56, height: 44)
                        .blur(radius: 8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
