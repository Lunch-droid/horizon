import AppKit
import SwiftUI

/// Covers every screen during a break, without taking focus from the app underneath.
@MainActor
final class BreakOverlay {
    private final class Window: NSPanel {
        var onEscape: (() -> Void)?
        override var canBecomeKey: Bool { true }
        // Swallow typing that was already under way; only Esc does something.
        override func keyDown(with event: NSEvent) { if event.keyCode == 53 { onEscape?() } }
        override func cancelOperation(_ sender: Any?) { onEscape?() }
    }

    private unowned let engine: Engine
    private var windows: [Window] = []

    init(engine: Engine) { self.engine = engine }

    func show() {
        guard windows.isEmpty else { return }
        let start = Date()
        for screen in NSScreen.screens {
            let window = Window(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.animationBehavior = .none
            window.backgroundColor = .black
            window.contentView = NSHostingView(rootView: BreakView(engine: engine).ignoresSafeArea())
            window.setFrame(screen.frame, display: true)
            window.onEscape = { [weak self] in
                // An Esc in the first second was probably meant for the app underneath.
                if Date().timeIntervalSince(start) > 1 { self?.engine.skipBreak() }
            }
            window.alphaValue = 0
            window.orderFrontRegardless()
            windows.append(window)
        }
        (windows.first { $0.screen == NSScreen.main } ?? windows.first)?.makeKey()
        fade(windows, to: 1, over: 0.6)
    }

    func hide() {
        let closing = windows
        windows = []
        closing.forEach { $0.ignoresMouseEvents = true }
        fade(closing, to: 0, over: 0.4) { closing.forEach { $0.close() } }
    }

    private func fade(_ windows: [Window], to alpha: CGFloat, over duration: TimeInterval,
                      then done: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            windows.forEach { $0.animator().alphaValue = alpha }
        } completionHandler: { MainActor.assumeIsolated { done?() } }
    }
}

struct BreakView: View {
    let engine: Engine
    // Kept so the last frame doesn't jump while the window fades out.
    @State private var span: (start: Date, end: Date)?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            let total = span.map { $0.end.timeIntervalSince($0.start) } ?? 1
            let left = span.map { max(0, $0.end.timeIntervalSince(timeline.date)) } ?? total
            ZStack {
                HorizonScene(progress: left / total, horizon: 0.72)
                VStack(spacing: 14) {
                    Text("Look into the distance")
                        .font(.system(size: 46, weight: .semibold))
                    Text(engine.settings.eyesSound.isEmpty
                         ? "Rest your eyes on something at least 6 metres (20 feet) away."
                         : "Rest your eyes on something at least 6 metres (20 feet) away.\nA sound will tell you when to come back.")
                        .font(.system(size: 18))
                        .lineSpacing(5)
                        .foregroundStyle(.white.opacity(0.8))
                    Text("\(Int(left.rounded(.up)))")
                        .font(.system(size: 28, weight: .medium).monospacedDigit())
                        .padding(.top, 10)
                        .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
                }
                .multilineTextAlignment(.center)
                .frame(maxHeight: .infinity, alignment: .top)
                .containerRelativeFrame(.vertical) { height, _ in height * 0.72 }
                .frame(maxHeight: .infinity, alignment: .bottom)

                HStack(spacing: 12) {
                    Button("Snooze 5 min") { engine.snoozeBreak() }
                    Button("Skip  (esc)") { engine.skipBreak() }
                }
                .buttonStyle(GlassPill())
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 56)
            }
        }
        .foregroundStyle(.white)
        .onAppear { if let s = engine.breakStart, let e = engine.breakEnd { span = (s, e) } }
    }
}

struct GlassPill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(.white.opacity(configuration.isPressed ? 0.28 : 0.15), in: Capsule())
            .contentShape(Capsule())
    }
}
