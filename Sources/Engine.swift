import AppKit
import Observation

/// Owns the schedule: when the next break and posture sound are due, and what is on screen.
@MainActor @Observable
final class Engine {
    enum Pause: Equatable { case until(Date), indefinitely }

    static let headsUp: TimeInterval = 10
    static let snooze: TimeInterval = 5

    var settings: Settings { didSet { settingsChanged(from: oldValue) } }

    private(set) var now = Date()
    private(set) var nextBreak: Date?
    private(set) var breakStart: Date?
    private(set) var breakEnd: Date?
    private(set) var nextPosture: Date?
    private(set) var pause: Pause?
    private(set) var waitingForCall = false
    private(set) var menuTitle = ""

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let minute: TimeInterval   // 1 second in --fast test runs
    @ObservationIgnored private let verbose: Bool
    @ObservationIgnored private var remainingAtPause: TimeInterval?
    @ObservationIgnored private var asleep = false
    @ObservationIgnored private var locked = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private lazy var overlay = BreakOverlay(engine: self)
    @ObservationIgnored private lazy var hud = HUD(engine: self)

    init(fast: Bool) {
        defaults = fast ? UserDefaults(suiteName: "local.horizon.test")! : .standard
        minute = fast ? 1 : 60
        verbose = fast
        settings = Settings.load(from: defaults)
    }

    func start() {
        // Without this macOS may put a windowless app to sleep and breaks would arrive late.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Break timer")
        restartEyes()
        restartPosture()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        watchForAbsence()
        tick()
    }

    // MARK: Actions

    func lookAwayNow() {
        if pause != nil { resume() }
        startBreak()
    }

    func skipBreak() {
        log("break skipped")
        closeBreak()
        restartEyes()
    }

    func snoozeBreak() {
        log("break snoozed")
        closeBreak()
        nextBreak = Date().addingTimeInterval(Self.snooze * minute)
        tick()
    }

    func pause(_ pause: Pause) {
        closeBreak()
        remainingAtPause = nextBreak.map { max(0, $0.timeIntervalSinceNow) }
        self.pause = pause
        tick()
    }

    func pause(minutes: Double) { pause(.until(Date().addingTimeInterval(minutes * minute))) }

    func resume() {
        pause = nil
        if settings.eyesOn, let left = remainingAtPause {
            nextBreak = Date().addingTimeInterval(max(left, Self.headsUp + 5))
        } else {
            restartEyes()
        }
        remainingAtPause = nil
        restartPosture()
        tick()
    }

    func previewPosture() { Sounds.play(settings.postureSound, volume: settings.volume) }
    func previewEyes() { Sounds.play(settings.eyesSound, volume: settings.volume) }

    // MARK: Derived values

    var secondsLeft: TimeInterval? {
        if pause != nil { return remainingAtPause }
        return nextBreak.map { max(0, $0.timeIntervalSince(now)) }
    }

    /// 1 right after a break, 0 when the next one is due.
    var progress: Double {
        guard let left = secondsLeft else { return 1 }
        return min(1, left / (Double(settings.eyesEvery) * minute))
    }

    // MARK: Clock

    private func tick() {
        now = Date()
        defer { updateMenuTitle() }
        guard !asleep, !locked else { return }
        if case .until(let date) = pause, now >= date { resume() }
        guard pause == nil else { return }
        tickEyes()
        tickPosture()
    }

    private func tickEyes() {
        if let end = breakEnd {
            if now >= end {
                log("break finished")
                closeBreak()
                Sounds.play(settings.eyesSound, volume: settings.volume)
                restartEyes()
            }
            return
        }
        guard let due = nextBreak else { return }
        let left = due.timeIntervalSince(now)
        if left < -60 { return restartEyes() }        // the Mac was asleep
        guard left <= Self.headsUp else { return hud.hideHeadsUp() }

        if settings.holdDuringCalls, Microphone.inUse {
            if !waitingForCall { log("break held for call") }
            waitingForCall = true
            nextBreak = now.addingTimeInterval(Self.headsUp)
            hud.hideHeadsUp()
            return
        }
        waitingForCall = false
        if left <= 0 { startBreak() } else { hud.showHeadsUp() }
    }

    private func tickPosture() {
        guard let due = nextPosture, now >= due else { return }
        restartPosture()
        guard now.timeIntervalSince(due) < 60 else { return }
        let onCall = settings.holdDuringCalls && Microphone.inUse
        log("posture reminder\(onCall ? " (silent, on a call)" : "")")
        if !onCall { Sounds.play(settings.postureSound, volume: settings.volume) }
        if breakEnd == nil { hud.showPosture() }
    }

    private func startBreak() {
        guard breakEnd == nil else { return }
        log("break started")
        hud.hideAll()
        waitingForCall = false
        let start = Date()
        breakStart = start
        breakEnd = start.addingTimeInterval(Double(settings.eyesFor))
        overlay.show()
    }

    private func closeBreak() {
        hud.hideHeadsUp()
        waitingForCall = false
        guard breakEnd != nil else { return }
        breakStart = nil
        breakEnd = nil
        overlay.hide()
    }

    private func restartEyes() {
        nextBreak = settings.eyesOn ? Date().addingTimeInterval(Double(settings.eyesEvery) * minute) : nil
        waitingForCall = false
        hud.hideHeadsUp()
    }

    private func restartPosture() {
        guard settings.postureOn else { return nextPosture = nil }
        switch settings.postureMode {
        case .interval:
            nextPosture = Date().addingTimeInterval(Double(settings.postureEvery) * minute)
        case .clock:
            nextPosture = Self.nextClockTime(minutes: settings.postureMinutes, after: Date())
        }
    }

    static func nextClockTime(minutes: Set<Int>, after date: Date) -> Date? {
        minutes.compactMap {
            Calendar.current.nextDate(after: date, matching: DateComponents(minute: $0, second: 0),
                                      matchingPolicy: .nextTime)
        }.min()
    }

    private func settingsChanged(from old: Settings) {
        guard settings != old else { return }
        settings.save(to: defaults)
        if settings.eyesOn != old.eyesOn || settings.eyesEvery != old.eyesEvery {
            if !settings.eyesOn { closeBreak() }
            restartEyes()
            if pause != nil { remainingAtPause = nextBreak.map { $0.timeIntervalSinceNow } }
        }
        if settings.postureOn != old.postureOn || settings.postureMode != old.postureMode
            || settings.postureEvery != old.postureEvery || settings.postureMinutes != old.postureMinutes {
            restartPosture()
        }
        tick()
    }

    private func updateMenuTitle() {
        let title: String
        if pause != nil || waitingForCall { title = "" }
        else if breakEnd != nil { title = "" }
        else if let left = secondsLeft { title = left > 60 ? "\(Int((left / 60).rounded(.up)))m" : "<1m" }
        else { title = "" }
        if title != menuTitle { menuTitle = title }
    }

    // MARK: Lock and sleep. Time away from the screen is a break, so the cycle starts over.

    private func watchForAbsence() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.setAway(asleep: true) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.setAway(asleep: false) }
        observe(distributed, .init("com.apple.screenIsLocked")) { $0.setAway(locked: true) }
        observe(distributed, .init("com.apple.screenIsUnlocked")) { $0.setAway(locked: false) }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ action: @escaping @MainActor (Engine) -> Void) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
    }

    private func setAway(asleep: Bool? = nil, locked: Bool? = nil) {
        let wasAway = self.asleep || self.locked
        if let asleep { self.asleep = asleep }
        if let locked { self.locked = locked }
        let away = self.asleep || self.locked
        guard away != wasAway else { return }
        log(away ? "away" : "back")
        if away {
            closeBreak()
            hud.hideAll()
        } else if pause == nil {
            restartEyes()
            restartPosture()
        }
    }

    private func log(_ message: String) {
        if verbose { print(Date().formatted(.iso8601.time(includingFractionalSeconds: true)), message); fflush(stdout) }
    }
}
