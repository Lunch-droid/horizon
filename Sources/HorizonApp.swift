import AppKit
import SwiftUI

@main
struct HorizonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(engine: delegate.engine)
        } label: {
            Image(systemName: delegate.engine.pause == nil ? "sun.horizon.fill" : "pause.circle")
            Text(delegate.engine.menuTitle)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // --fast turns every minute into a second and uses separate settings, for testing.
    let engine = Engine(fast: CommandLine.arguments.contains("--fast"))
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        engine.start()
        if !atLogin { showWindow() }
    }

    // Opening the app again from Spotlight or Finder shows the same panel as a window,
    // so it can be reached even when the menu bar is too full to show the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { engine.saveHealth() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func showWindow() {
        if window == nil {
            let host = NSHostingController(rootView: PanelView(engine: engine, topInset: 20))
            host.safeAreaRegions = []   // draw under the title bar
            host.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: host)
            window.title = "Horizon"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
