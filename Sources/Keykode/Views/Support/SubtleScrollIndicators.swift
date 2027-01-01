import AppKit
import SwiftUI

/// Softens the native scroll indicator of the enclosing SwiftUI `ScrollView`.
struct SubtleScrollIndicators: NSViewRepresentable {
    static let scrollerOpacity: CGFloat = 0.4

    func makeNSView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.apply()
    }

    final class ProbeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let scrollView = self.enclosingScrollView else { return }
                scrollView.verticalScroller?.alphaValue = SubtleScrollIndicators.scrollerOpacity
            }
        }
    }
}
