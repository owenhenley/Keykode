import AppKit
import SwiftUI

private struct ReduceTransparencyOverrideKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

extension EnvironmentValues {
    var reduceTransparencyOverride: Bool? {
        get { self[ReduceTransparencyOverrideKey.self] }
        set { self[ReduceTransparencyOverrideKey.self] = newValue }
    }

    var effectiveReduceTransparency: Bool {
        reduceTransparencyOverride ?? accessibilityReduceTransparency
    }
}

enum AppChromeColors {
    static let sidebarOpaque = Color(white: 0.08)
    static let contentOpaque = Color(white: 0.12)
    static let modalOpaque = Color(white: 0.15)

    private static let sidebarGlass = Color(white: 0.064)
    private static let contentGlass = Color(white: 0.096)
    static let modalGlassTint = Color(white: 0.12).opacity(0.324)
    static let menuPanelOverlay = Color(white: 0.08).opacity(0.396)
    static let windowGlassTint = Color.black.opacity(0.306)
    static let modalDimOpacity = 0.612

    static func sidebar(reduceTransparency: Bool) -> Color {
        reduceTransparency ? sidebarOpaque : sidebarGlass.opacity(0.396)
    }

    static func content(reduceTransparency: Bool) -> Color {
        reduceTransparency ? contentOpaque : contentGlass.opacity(0.252)
    }
}

/// AppKit visual effect backdrop for translucent windows and panels.
struct VisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

/// Makes the hosting window transparent when transparency is allowed, and opaque otherwise.
private struct WindowTransparencyView: NSViewRepresentable {
    let isTransparent: Bool

    func makeNSView(context: Context) -> WindowTransparencyConfigView {
        let view = WindowTransparencyConfigView()
        view.isTransparent = isTransparent
        return view
    }

    func updateNSView(_ nsView: WindowTransparencyConfigView, context: Context) {
        nsView.isTransparent = isTransparent
        nsView.updateWindow()
    }
}

@MainActor
private final class WindowTransparencyConfigView: NSView {
    var isTransparent = true

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateWindow()
    }

    func updateWindow() {
        guard let window else { return }
        window.isOpaque = !isTransparent
        window.backgroundColor = isTransparent ? .clear : .windowBackgroundColor
    }
}

private struct TranslucentWindowBackgroundModifier: ViewModifier {
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency
    let opaque: Color
    let material: NSVisualEffectView.Material
    let tint: Color

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    if reduceTransparency {
                        opaque
                    } else {
                        VisualEffectBackdrop(material: material, blendingMode: .behindWindow)
                        tint
                    }
                    WindowTransparencyView(isTransparent: !reduceTransparency)
                        .allowsHitTesting(false)
                }
                .ignoresSafeArea()
            }
    }
}

extension View {
    func translucentWindowBackground(
        opaque fallback: Color,
        material: NSVisualEffectView.Material = .underWindowBackground,
        tint: Color = AppChromeColors.windowGlassTint
    ) -> some View {
        modifier(TranslucentWindowBackgroundModifier(opaque: fallback, material: material, tint: tint))
    }
}
