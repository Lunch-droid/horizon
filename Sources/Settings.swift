import Foundation

enum PostureMode: String, Codable { case interval, clock }

/// Everything the user can change. Saved as one JSON blob in UserDefaults.
struct Settings: Codable, Equatable {
    var eyesOn = true
    var eyesEvery = 20          // minutes between breaks
    var eyesFor = 20            // seconds each break lasts
    var eyesSound = "Glass"     // played when the break ends; "" = silent

    var postureOn = true
    var postureMode = PostureMode.interval
    var postureEvery = 20       // minutes, interval mode
    var postureMinutes: Set<Int> = [0, 30]  // minutes past the hour, clock mode
    var postureSound = "Submarine"
    var volume = 0.7

    var holdDuringCalls = true

    static let eyesEveryRange = 1...180
    static let eyesForRange = 5...300
    static let postureEveryRange = 1...180

    private static let key = "settings"

    static func load(from defaults: UserDefaults) -> Settings {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return saved
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
