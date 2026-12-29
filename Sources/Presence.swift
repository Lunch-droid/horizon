import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// Works out whether someone is at the Mac, without needing any permission.
@MainActor
enum Presence {
    /// Seconds since the keyboard, mouse or trackpad was last used. Says nothing about which key.
    static var idleTime: TimeInterval {
        let anyInput = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyInput)
    }

    /// Hands off, but still here: on a call, dictating, or watching something.
    static var isEngaged: Bool { Microphone.inUse || displayKeptOn }

    /// Video players keep the display on while they play.
    private static var displayKeptOn: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let levels = status?.takeRetainedValue() as? [String: Int] else { return false }
        return levels[kIOPMAssertPreventUserIdleDisplaySleep as String, default: 0] > 0
    }
}
