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
        guard windows.isEmpty, let rest = engine.current else { return }
        let start = Date()
        for screen in NSScreen.screens {
            let window = Window(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.animationBehavior = .none
            switch rest {
            case .eyes:
                window.backgroundColor = .black
                window.contentView = NSHostingView(rootView: LookAwayView(engine: engine).ignoresSafeArea())
            case .walk:
                window.isOpaque = false
                window.backgroundColor = .clear
                window.appearance = NSAppearance(named: .darkAqua)
                window.contentView = NSHostingView(rootView: WalkView(engine: engine).ignoresSafeArea())
            }
            window.setFrame(screen.frame, display: true)
            window.onEscape = { [weak self] in
                // An Esc in the first second was probably meant for the app underneath.
                if Date().timeIntervalSince(start) > 1 { self?.engine.skip(rest) }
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

struct LookAwayView: View {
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
                    Text(advice)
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
                    Button("Snooze 5 min") { engine.snooze(.eyes) }
                    Button("Skip  (esc)") { engine.skip(.eyes) }
                }
                .buttonStyle(GlassPill())
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 56)
            }
        }
        .foregroundStyle(.white)
        .onAppear { if let s = engine.breakStart, let e = engine.breakEnd { span = (s, e) } }
    }

    private var advice: String {
        let look = "Rest your eyes on something at least 6 metres (20 feet) away."
        return engine.settings.eyesSound.isEmpty ? look : look + "\nA sound will tell you when to come back."
    }
}

/// Frosted glass over the desktop, so it can't be mistaken for the sunset of an eye break.
/// It stays up until the user answers it.
struct WalkView: View {
    let engine: Engine
    // Kept so the last frame doesn't jump while the window fades out.
    @State private var span: (start: Date, end: Date)?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 4)) { timeline in
            let total = span.map { $0.end.timeIntervalSince($0.start) } ?? 1
            let left = span.map { max(0, $0.end.timeIntervalSince(timeline.date)) } ?? total
            let back = left <= total / 2
            VStack(spacing: 0) {
                ZStack {
                    Circle().stroke(.white.opacity(0.15), lineWidth: 6)
                    Circle().trim(from: 0, to: left > 0 ? left / total : 1)
                        .stroke(Color.sun, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: left > 0 ? "figure.walk" : "checkmark")
                        .font(.system(size: 52, weight: .medium))
                }
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)

                Text(left > 0 ? "Go for a walk" : "Welcome back")
                    .font(.system(size: 36, weight: .semibold))
                    .padding(.top, 26)
                Text(left > 0 ? "Get up and move around. An easy pace is enough." : "Your walk is done. Continue when you're ready.")
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 8)
                Text(clock(left))
                    .font(.system(size: 26, weight: .medium).monospacedDigit())
                    .opacity(left > 0 ? 1 : 0)
                    .padding(.top, 18)

                HStack(spacing: 12) {
                    if left > 0 { Button("Snooze 5 min") { engine.snooze(.walk) } }
                    Button(back ? "I'm back  (esc)" : "Skip  (esc)") { engine.skip(.walk) }
                }
                .buttonStyle(GlassPill())
                .padding(.top, 26)
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 44)
            .frame(width: 480)
            .modifier(GlassPane())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { ZStack { DesktopBlur(); Color.black.opacity(0.22) } }
        .foregroundStyle(.white)
        .onAppear { if let s = engine.breakStart, let e = engine.breakEnd { span = (s, e) } }
    }

    private func clock(_ left: TimeInterval) -> String {
        let s = Int(left.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Blurs whatever is on the screen behind the window.
private struct DesktopBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Liquid Glass where macOS has it, a frosted material before that.
private struct GlassPane: ViewModifier {
    private let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.2)))
        }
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
