import AppKit
import CoreAudio

@MainActor
enum Sounds {
    static let names: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return files.filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()
    }()

    private static var playing: NSSound?   // NSSound stops if it is released

    static func play(_ name: String, volume: Double) {
        guard !name.isEmpty,
              let sound = NSSound(contentsOfFile: "/System/Library/Sounds/\(name).aiff", byReference: true) else { return }
        playing?.stop()
        sound.volume = Float(volume)
        sound.play()
        playing = sound
    }
}

enum Microphone {
    /// "Hey Siri" listens on and off all day, which is not a call.
    private static let ignored: Set<String> = ["corespeechd"]

    /// True when any app is recording, which in practice means a call or dictation.
    /// Only reads whether input is running; it never opens the microphone.
    static var inUse: Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return false }

        address.mSelector = kAudioProcessPropertyIsRunningInput
        return processes.contains { process in
            var running: UInt32 = 0
            var length = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(process, &address, 0, nil, &length, &running) == noErr,
                  running != 0 else { return false }
            return !ignored.contains(name(of: process))
        }
    }

    private static func name(of process: AudioObjectID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var pid: pid_t = 0
        var length = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &length, &pid) == noErr else { return "" }
        var buffer = [UInt8](repeating: 0, count: 256)
        let count = proc_name(pid, &buffer, UInt32(buffer.count))
        return String(decoding: buffer.prefix(Int(max(0, count))), as: UTF8.self)
    }
}
