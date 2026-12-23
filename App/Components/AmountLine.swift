import SwiftUI

extension View {
    /// An amount never breaks and never ends in dots. It stays on one line, and gets smaller when the line is too
    /// short. At accessibility sizes give it a line of its own first, so it rarely has to.
    func amountLine() -> some View {
        lineLimit(1).minimumScaleFactor(0.5)
    }
}
