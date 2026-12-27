import AppKit
import SwiftUI

/// The small notes at the top of the screen: "break in 10 s" and "sit up straight".
@MainActor
final class HUD {
    private unowned let engine: Engine
    private var headsUp: NSPanel?
    private var posture: NSPanel?
    private var postureTimer: Timer?

    init(engine: Engine) { self.engine = engine }

    func showHeadsUp() {
        guard headsUp == nil else { return }
        hidePosture()
        headsUp = present(HeadsUpView(engine: engine), clickable: true)
    }

    func showPosture() {
        guard headsUp == nil else { return }   // the break note is already up; the sound is enough
        hidePosture()
        posture = present(PostureView(), clickable: false)
        postureTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hidePosture() }
        }
    }

    func hideHeadsUp() { dismiss(headsUp); headsUp = nil }
    func hidePosture() { postureTimer?.invalidate(); dismiss(posture); posture = nil }
    func hideAll() { hideHeadsUp(); hidePosture() }

    private func present(_ view: some View, clickable: Bool) -> NSPanel? {
        guard let screen = NSScreen.main else { return nil }
        let content = NSHostingView(rootView: view.padding(24))   // room for the shadow
        let size = content.fittingSize
        let area = screen.visibleFrame
        let frame = NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height + 12,
                           width: size.width, height: size.height)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = !clickable
        panel.contentView = content
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; panel.animator().alphaValue = 1 }
        return panel
    }

    private func dismiss(_ panel: NSPanel?) {
        guard let panel else { return }
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
        } completionHandler: { MainActor.assumeIsolated { panel.close() } }
    }
}

private struct HeadsUpView: View {
    let engine: Engine
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.horizon.fill").foregroundStyle(Color.sun)
            Text("Look away in \(Int((engine.secondsLeft ?? 0).rounded(.up))) s")
                .monospacedDigit()
                .frame(minWidth: 116, alignment: .leading)
            Button("Snooze 5 min") { engine.snoozeBreak() }
            Button("Skip") { engine.skipBreak() }
        }
        .controlSize(.small)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .modifier(Pill())
    }
}

private struct PostureView: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "figure.stand").foregroundStyle(Color.sun)
            Text("Sit up straight")
        }
        .modifier(Pill())
    }
}

private struct Pill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background {
                Capsule().fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            }
            .fixedSize()
    }
}
