import AppKit
import Observation

/// The two breaks that take over the screen.
enum Rest { case eyes, walk }

/// Owns the schedule: when the next breaks and posture sound are due, and what is on screen.
@MainActor @Observable
final class Engine {
    enum Pause: Equatable { case until(Date), indefinitely }

    static let snooze: TimeInterval = 5   // minutes

    // Hands off the Mac for this many seconds: first the timers pause, later they start afresh.
    // Not sped up by --fast, or every test run would pause as soon as you let go of the mouse.
    private static let idlePause: TimeInterval = 2 * 60
    private static let idleReset: TimeInterval = 5 * 60

    var settings: Settings { didSet { settingsChanged(from: oldValue) } }

    private(set) var now = Date()
    private(set) var nextEyes: Date?
    private(set) var nextWalk: Date?
    private(set) var nextPosture: Date?
    private(set) var current: Rest?       // the break on screen now
    private(set) var breakStart: Date?
    private(set) var breakEnd: Date?
    private(set) var walkDone = false     // the time is up; waiting for the user to say they are back
    private(set) var pause: Pause?
    private(set) var waitingForCall = false
    private(set) var menuTitle = ""
    private(set) var health: Health

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let minute: TimeInterval   // 1 second in --fast test runs
    @ObservationIgnored private let verbose: Bool
    @ObservationIgnored private var askedFor = false       // the user started this break by hand
    @ObservationIgnored private var leftAtPause: [Rest: TimeInterval] = [:]
    @ObservationIgnored private var asleep = false
    @ObservationIgnored private var locked = false
    @ObservationIgnored private var idle = false
    @ObservationIgnored private var lastActive = Date()
    @ObservationIgnored private var lastLook = Date.distantPast   // for a call or video
    @ObservationIgnored private var screenOffSince: Date?   // locked or asleep
    @ObservationIgnored private var awayFrom = Date()      // when the Mac was last used before that
    private var frozenAt: Date?                            // the timers stand still while you are away
    @ObservationIgnored var idleTime: () -> TimeInterval = { Presence.idleTime }   // replaced in tests
    @ObservationIgnored var isEngaged: () -> Bool = { Presence.isEngaged }
    @ObservationIgnored private var uncountedSeconds: TimeInterval = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private lazy var overlay = BreakOverlay(engine: self)
    @ObservationIgnored private lazy var hud = HUD(engine: self)

    init(fast: Bool) {
        defaults = fast ? UserDefaults(suiteName: "local.horizon.test")! : .standard
        minute = fast ? 1 : 60
        verbose = fast
        settings = Settings.load(from: defaults)
        health = Health.load(from: defaults)
    }

    func start() {
        // Without this macOS may put a windowless app to sleep and breaks would arrive late.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Break timer")
        restart(.eyes)
        restart(.walk)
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

    func startNow(_ rest: Rest) {
        checkIdle()
        if pause != nil { resume() }
        begin(rest, askedFor: true)
    }

    /// Ends or skips a break. A walk that is at least half done still counts.
    func skip(_ rest: Rest) {
        if current == rest, pastHalfway(rest, at: Date()) { return finish(rest) }
        log("\(rest) skipped")
        if !askedFor { record(rest, taken: false) }
        closeBreak()
        restart(rest)
        if rest == .walk { giveRoom() }
        tick()
    }

    func snooze(_ rest: Rest) {
        log("\(rest) snoozed")
        closeBreak()
        setNext(rest, Date().addingTimeInterval(Self.snooze * minute))
        if rest == .walk { giveRoom() }
        tick()
    }

    func pastHalfway(_ rest: Rest, at date: Date) -> Bool {
        guard rest == .walk, let start = breakStart, let end = breakEnd else { return false }
        return date.timeIntervalSince(start) >= end.timeIntervalSince(start) / 2
    }

    func pause(_ pause: Pause) {
        checkIdle()
        closeBreak()
        for rest in [Rest.eyes, .walk] { leftAtPause[rest] = next(rest).map { max(0, $0.timeIntervalSinceNow) } }
        self.pause = pause
        tick()
    }

    func pause(minutes: Double) { pause(.until(Date().addingTimeInterval(minutes * minute))) }

    func resume() {
        pause = nil
        for rest in [Rest.eyes, .walk] {
            if let left = leftAtPause[rest] {
                setNext(rest, Date().addingTimeInterval(max(left, lead(rest) + 5)))
            } else {
                restart(rest)
            }
        }
        leftAtPause = [:]
        restartPosture()
        tick()
    }

    func preview(_ sound: String) { Sounds.play(sound, volume: settings.volume) }

    // MARK: Derived values

    /// Whichever break comes first.
    var upNext: Rest? {
        switch (secondsLeft(.eyes), secondsLeft(.walk)) {
        case (nil, nil): nil
        case (_, nil): .eyes
        case (nil, _): .walk
        case (let eyes?, let walk?): eyes <= walk ? .eyes : .walk
        }
    }

    func secondsLeft(_ rest: Rest) -> TimeInterval? {
        if pause != nil { return leftAtPause[rest] }
        return next(rest).map { max(0, $0.timeIntervalSince(frozenAt ?? now)) }
    }

    /// 1 right after a break, 0 when the next one is due.
    var progress: Double {
        guard let rest = upNext, let left = secondsLeft(rest) else { return 1 }
        return min(1, left / interval(rest))
    }

    private func next(_ rest: Rest) -> Date? { rest == .eyes ? nextEyes : nextWalk }

    private func setNext(_ rest: Rest, _ date: Date?) {
        if rest == .eyes { nextEyes = date } else { nextWalk = date }
    }

    private func isOn(_ rest: Rest) -> Bool { rest == .eyes ? settings.eyesOn : settings.walkOn }

    private func interval(_ rest: Rest) -> TimeInterval {
        Double(rest == .eyes ? settings.eyesEvery : settings.walkEvery) * minute
    }

    private func duration(_ rest: Rest) -> TimeInterval {
        rest == .eyes ? Double(settings.eyesFor) : Double(settings.walkFor) * minute
    }

    /// How long before a break the note appears. Getting up takes a little more wrapping up.
    private func lead(_ rest: Rest) -> TimeInterval { rest == .eyes ? 10 : 30 }

    // MARK: Clock

    private func tick() {
        let last = now
        now = Date()
        defer { updateMenuTitle() }
        checkIdle()
        countScreenTime(since: last)
        guard frozenAt == nil else { return }
        if case .until(let date) = pause, now >= date { resume() }
        guard pause == nil else { return }
        tickBreaks()
        tickPosture()
    }

    private func tickBreaks() {
        if let end = breakEnd, let rest = current {
            guard now >= end else { return }
            if rest == .eyes { return finish(rest) }
            // The walk screen stays until the user is back at the desk and says so.
            if !walkDone {
                log("walk time is up")
                walkDone = true
                // No sound if it ended while the Mac was locked.
                if now.timeIntervalSince(end) < 5 { preview(settings.walkSound) }
            }
            return
        }
        // A walk rests your eyes too, so an eye break just before one gives way to it.
        if let eyes = nextEyes, let walk = nextWalk, eyes.timeIntervalSince(now) <= lead(.walk),
           walk.timeIntervalSince(eyes) < max(2 * minute, lead(.walk) + 10) {
            nextEyes = max(eyes, walk.addingTimeInterval(1))
        }
        guard let rest = upNext, let due = next(rest) else { return hud.hideHeadsUp() }
        let left = due.timeIntervalSince(now)
        if left < -60 { return restart(rest) }        // the Mac was asleep
        guard left <= lead(rest) else {
            waitingForCall = false
            return hud.hideHeadsUp()
        }
        if settings.holdDuringCalls, Microphone.inUse {
            if !waitingForCall { log("\(rest) held for call") }
            waitingForCall = true
            setNext(rest, now.addingTimeInterval(10))
            return hud.hideHeadsUp()
        }
        waitingForCall = false
        if left <= 0 { begin(rest, askedFor: false) } else { hud.showHeadsUp(rest) }
    }

    private func tickPosture() {
        guard current != .walk, let due = nextPosture, now >= due else { return }
        restartPosture()
        guard now.timeIntervalSince(due) < 60 else { return }
        let onCall = settings.holdDuringCalls && Microphone.inUse
        log("posture reminder\(onCall ? " (silent, on a call)" : "")")
        if !onCall { Sounds.play(settings.postureSound, volume: settings.volume) }
        if current == nil { hud.showPosture() }
    }

    private func begin(_ rest: Rest, askedFor: Bool) {
        guard current == nil else { return }
        log("\(rest) started")
        hud.hideAll()
        waitingForCall = false
        self.askedFor = askedFor
        let start = Date()
        current = rest
        breakStart = start
        breakEnd = start.addingTimeInterval(duration(rest))
        overlay.show()
    }

    private func finish(_ rest: Rest) {
        log("\(rest) finished")
        record(rest, taken: true)
        closeBreak()
        if rest == .eyes { preview(settings.eyesSound) }
        restart(.eyes)
        if rest == .walk {
            restart(.walk)
            restartPosture()
        }
    }

    private func closeBreak() {
        hud.hideHeadsUp()
        waitingForCall = false
        askedFor = false
        guard current != nil else { return }
        current = nil
        walkDone = false
        breakStart = nil
        breakEnd = nil
        overlay.hide()
    }

    private func restart(_ rest: Rest) {
        setNext(rest, isOn(rest) ? Date().addingTimeInterval(interval(rest)) : nil)
        waitingForCall = false
        hud.hideHeadsUp()
    }

    /// After putting off a walk, don't follow up with an eye break straight away.
    private func giveRoom() {
        nextEyes = nextEyes.map { max($0, Date().addingTimeInterval(minute)) }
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
        if settings.eyesOn != old.eyesOn || settings.eyesEvery != old.eyesEvery { reschedule(.eyes) }
        if settings.walkOn != old.walkOn || settings.walkEvery != old.walkEvery { reschedule(.walk) }
        if settings.postureOn != old.postureOn || settings.postureMode != old.postureMode
            || settings.postureEvery != old.postureEvery || settings.postureMinutes != old.postureMinutes {
            restartPosture()
        }
        tick()
    }

    private func reschedule(_ rest: Rest) {
        if !isOn(rest), current == rest { closeBreak() }
        restart(rest)
        if pause != nil { leftAtPause[rest] = next(rest)?.timeIntervalSinceNow }
    }

    private func updateMenuTitle() {
        var title = ""
        if pause == nil, !waitingForCall, current == nil, let rest = upNext, let left = secondsLeft(rest) {
            title = left > 60 ? "\(Int((left / 60).rounded(.up)))m" : "<1m"
        }
        if title != menuTitle { menuTitle = title }
    }

    // MARK: Screen health

    private func countScreenTime(since last: Date) {
        if health.day != Health.today {
            health = Health()
            uncountedSeconds = 0
        }
        guard frozenAt == nil, current != .walk else { return }
        // A longer gap means the Mac was asleep.
        uncountedSeconds += min(max(0, now.timeIntervalSince(last)), 5)
        if uncountedSeconds >= 60 { saveHealth() }
    }

    private func record(_ rest: Rest, taken: Bool) {
        health.record(rest, taken: taken)
        saveHealth()
    }

    func saveHealth() {
        health.screenSeconds += uncountedSeconds
        uncountedSeconds = 0
        health.save(to: defaults)
    }

    // MARK: Away from the Mac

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

    /// Notices when nobody has touched the Mac for a while, and when they are back.
    private func checkIdle() {
        guard !asleep, !locked else { return }
        let now = Date()
        lastActive = max(lastActive, now.addingTimeInterval(-idleTime()))
        // Looking for calls and video takes a little work, so not on every tick.
        if now.timeIntervalSince(lastActive) >= 30, now.timeIntervalSince(lastLook) >= 10 {
            lastLook = now
            if isEngaged() { lastActive = now }
        }
        // Nobody touches the Mac during a break, so that isn't a sign of anything.
        idle = current == nil && now.timeIntervalSince(lastActive) >= Self.idlePause
        updateAway()
    }

    func setAway(asleep: Bool? = nil, locked: Bool? = nil) {
        if let asleep { self.asleep = asleep }
        if let locked { self.locked = locked }
        if self.asleep || self.locked {
            if screenOffSince == nil { screenOffSince = Date() }
        } else {
            idle = false   // waking or unlocking the Mac takes someone
        }
        updateAway()
        if frozenAt == nil {
            lastActive = Date()
            tick()
        }
    }

    private func updateAway() {
        let away = asleep || locked || idle
        guard away != (frozenAt != nil) else { return }
        log(away ? "away" : "back")
        if away {
            frozenAt = Date()
            awayFrom = lastActive
            hud.hideAll()
            // A walk carries on: the screen often sleeps or gets locked while you are up.
            if current == .eyes {
                closeBreak()
                restart(.eyes)
            }
        } else {
            comeBack()
        }
    }

    /// Time away from the screen rests your eyes, and enough of it stands in for a walk.
    /// After a short absence the timers carry on where they were.
    private func comeBack() {
        let now = Date()
        let frozen = frozenAt.map { now.timeIntervalSince($0) } ?? 0
        let screenOff = screenOffSince.map { now.timeIntervalSince($0) } ?? 0
        let handsOff = now.timeIntervalSince(awayFrom)
        frozenAt = nil
        screenOffSince = nil
        guard current == nil, pause == nil else { return }

        let rested = screenOff >= minute || handsOff >= Self.idleReset
        let walked = screenOff >= max(minute, duration(.walk)) || handsOff >= max(Self.idleReset, duration(.walk))
        if rested { restart(.eyes) } else { nextEyes = nextEyes?.addingTimeInterval(frozen) }
        if walked { restart(.walk) } else { nextWalk = nextWalk?.addingTimeInterval(frozen) }
        if rested || settings.postureMode == .clock {
            restartPosture()
        } else {
            nextPosture = nextPosture?.addingTimeInterval(frozen)
        }
    }

    private func log(_ message: String) {
        if verbose { print(Date().formatted(.iso8601.time(includingFractionalSeconds: true)), message); fflush(stdout) }
    }
}
