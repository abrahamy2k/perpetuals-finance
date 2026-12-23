import DesignSystem
import SwiftUI
import TradingCore
import UIKit

/// Marks the title of a sheet or of a full screen, so a notice over it knows what not to cover.
struct NoticeTitle: UIViewRepresentable {
    /// Something is being sent, or a position is being drawn as it opens: what has not shown yet waits.
    var isQuiet = false

    func makeUIView(context: Context) -> NoticeTitleView { NoticeTitleView() }
    func updateUIView(_ view: NoticeTitleView, context: Context) { view.isQuiet = isQuiet }
}

@MainActor
final class NoticeTitleView: UIView {
    private static let live = NSHashTable<NoticeTitleView>.weakObjects()
    var isQuiet = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        Self.live.add(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The one inside a view that is on screen.
    static func inside(_ view: UIView) -> NoticeTitleView? {
        live.allObjects.first { $0.window != nil && $0.isDescendant(of: view) }
    }
}

/// What happened without the person asking, while a sheet or a result is open: over it, at the top of the screen, in a
/// window of its own size, so it takes nothing from what is under it. It waits until it does not cover the title. A
/// liquidation does not wait: with no room it stands on the title until it is dismissed.
@MainActor
@Observable
final class NoticePresenter {
    /// A sheet is up, so the notice does not show at the foot of the screen behind it.
    private(set) var isCovered = false

    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var shownID: Int?
    @ObservationIgnored private var coveredSince: ContinuousClock.Instant?

    private static let gap: CGFloat = 8
    private static let clear: CGFloat = 4
    private static let maximumWidth: CGFloat = 370
    /// A sheet that closes as it sends its confirmation is on its way out before this.
    private static let settle = Duration.milliseconds(500)

    /// Follows what is in front for as long as there is a notice to show.
    func follow(_ notice: Notice?, danger: Color, dismiss: @escaping @MainActor (Int) -> Void) async {
        guard let notice else {
            hide()
            isCovered = false
            return
        }
        while !Task.isCancelled {
            place(notice, danger: danger, dismiss: dismiss)
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func place(_ notice: Notice, danger: Color, dismiss: @escaping @MainActor (Int) -> Void) {
        guard let main = Self.mainWindow, let front = Self.front(of: main) else {
            coveredSince = nil
            isCovered = false
            hide()
            return
        }
        isCovered = true
        let since = coveredSince ?? .now
        coveredSince = since
        // A question waits for its answer before anything stands over it.
        guard !(front is UIAlertController), since.duration(to: .now) >= Self.settle else { return }

        let title = front.view.flatMap(NoticeTitleView.inside)
        if shownID != notice.id, title?.isQuiet == true { return hide() }
        let width = min(main.bounds.width - Spacing.s16 * 2, Self.maximumWidth)
        let host = UIHostingController(
            rootView: OverNoticeView(notice: notice, danger: danger) { dismiss(notice.id) })
        let height = ceil(host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        let top = main.safeAreaInsets.top + Self.gap
        var y = top
        if let title {
            let row = title.convert(title.bounds, to: nil)
            if row.minY < top + height + Self.clear {
                guard notice.tone == .liquidated else { return hide() }
                y = max(top, row.maxY + Self.gap - height)
            }
        }
        let frame = CGRect(x: (main.bounds.width - width) / 2, y: y, width: width, height: height)
        if shownID == notice.id, let window {
            if window.frame != frame { window.frame = frame }
        } else {
            show(host, in: main, frame: frame, id: notice.id)
        }
    }

    private func show(_ host: UIViewController, in main: UIWindow, frame: CGRect, id: Int) {
        guard let scene = main.windowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.frame = frame
        window.windowLevel = .normal + 1
        window.backgroundColor = .clear
        window.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        shownID = id
    }

    private func hide() {
        window?.isHidden = true
        window = nil
        shownID = nil
    }

    private static var mainWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.windows
            .first { $0.windowLevel == .normal }
    }

    /// The sheet or full screen in front, unless it is leaving.
    private static func front(of window: UIWindow) -> UIViewController? {
        var front: UIViewController?
        var next = window.rootViewController?.presentedViewController
        while let shown = next, !shown.isBeingDismissed {
            front = shown
            next = shown.presentedViewController
        }
        return front
    }
}

/// The notice over a sheet: a tap or a swipe only lets it go.
private struct OverNoticeView: View {
    let notice: Notice
    let danger: Color
    let dismiss: () -> Void

    @State private var isShown = false

    var body: some View {
        Button(action: leave) {
            NoticeLabel(notice: notice, style: .wideCaption)
        }
        .buttonStyle(.press)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { if abs($0.translation.height) > 16 { leave() } }
        )
        .environment(\.dangerColor, danger)
        .opacity(isShown ? 1 : 0)
        .accessibilityLabel(notice.text)
        .accessibilityHint("Dismisses")
        .accessibilityIdentifier("notice.over")
        .onAppear {
            withAnimation(.easeOut(duration: 0.2)) { isShown = true }
            AccessibilityNotification.Announcement(notice.text).post()
        }
        .task {
            guard let hold = notice.holdSeconds else { return }
            try? await Task.sleep(for: .seconds(hold))
            if !Task.isCancelled { leave() }
        }
    }

    private func leave() {
        withAnimation(.easeIn(duration: 0.16)) {
            isShown = false
        } completion: {
            dismiss()
        }
    }
}
