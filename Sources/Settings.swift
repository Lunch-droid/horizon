import Foundation

enum PostureMode: String, Codable { case interval, clock }

/// Everything the user can change. Saved as one JSON blob in UserDefaults.
struct Settings: Codable, Equatable {
    var eyesOn = true
    var eyesEvery = 20          // minutes between breaks
    var eyesFor = 20            // seconds each break lasts
    var eyesSound = "Glass"     // played when the break ends; "" = silent

    var walkOn = true
    var walkEvery = 30          // minutes between walks
    var walkFor = 5             // minutes each walk lasts
    var walkSound = "Glass"

    var postureOn = true
    var postureMode = PostureMode.interval
    var postureEvery = 20       // minutes, interval mode
    var postureMinutes: Set<Int> = [0, 30]  // minutes past the hour, clock mode
    var postureSound = "Submarine"
    var volume = 0.7

    var holdDuringCalls = true

    static let eyesEveryRange = 1...180
    static let eyesForRange = 5...300
    static let walkEveryRange = 5...240
    static let walkForRange = 1...30
    static let postureEveryRange = 1...180

    private static let key = "settings"

    static func load(from defaults: UserDefaults) -> Settings {
        // Lay what was saved over the defaults, so settings from an older version still load.
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try? JSONEncoder().encode(Settings()),
              var merged = try? JSONSerialization.jsonObject(with: base) as? [String: Any] else { return Settings() }
        merged.merge(saved) { $1 }
        guard let full = try? JSONSerialization.data(withJSONObject: merged),
              let settings = try? JSONDecoder().decode(Settings.self, from: full) else { return Settings() }
        return settings
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
