import AppKit
import Observation
import SwiftUI
import TouchDeckCore

@MainActor @Observable final class HUDState {
    var feedback: Feedback?
}

/// Shows what a gesture did in a small panel, then takes the panel away again. The
/// panel ignores the pointer and never becomes key, so it cannot interrupt anything.
@MainActor final class HUDController {
    private let preferences: Preferences
    private let state = HUDState()
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var isShowing = false
    /// Bumped on every show, so a fade-out that finishes late cannot hide a newer message.
    private var generation = 0

    init(preferences: Preferences) { self.preferences = preferences }

    func show(_ feedback: Feedback) {
        // A problem is always shown: silence would look like a broken gesture.
        if case .problem = feedback {} else if !preferences.showsHUD { return }
        state.feedback = feedback
        let panel = panel ?? makePanel()
        self.panel = panel
        let size = HUDView.size(for: feedback)
        if !isShowing || panel.frame.size != size {
            panel.setFrame(NSRect(origin: origin(for: size), size: size), display: true)
            panel.invalidateShadow()
        }
        generation += 1
        if !isShowing {
            isShowing = true
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        if panel.alphaValue < 1 { fade(panel, to: 1, over: 0.12) }
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.hide() } }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + HUDView.duration(for: feedback), execute: work)
    }

    private func hide() {
        guard let panel, isShowing else { return }
        let ending = generation
        fade(panel, to: 0, over: 0.22) { [weak self] in
            guard let self, ending == self.generation else { return }
            self.isShowing = false
            panel.orderOut(nil)
            self.state.feedback = nil
        }
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, over duration: Double, then finish: (@MainActor @Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : duration
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { finish?() }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        // TouchDeck hides itself when its last window closes; the HUD must still appear.
        panel.canHide = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        let host = NSHostingView(rootView: HUDView(state: state))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    private func origin(for size: NSSize) -> NSPoint {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return .zero }
        switch preferences.hudPosition {
        case .bottom: return NSPoint(x: area.midX - size.width / 2, y: area.minY + 36)
        case .top: return NSPoint(x: area.midX - size.width / 2, y: area.maxY - size.height - 10)
        case .pointer:
            return NSPoint(x: min(area.maxX - size.width - 8, max(area.minX + 8, pointer.x + 18)),
                           y: min(area.maxY - size.height - 8, max(area.minY + 8, pointer.y - size.height - 18)))
        }
    }
}
