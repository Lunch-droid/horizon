import Foundation

/// What happened today. Starts over at midnight and never leaves this Mac.
struct Health: Codable, Equatable {
    var day = Health.today
    var screenSeconds: TimeInterval = 0
    var eyesTaken = 0
    var eyesSkipped = 0
    var walksTaken = 0
    var walksSkipped = 0

    var eyesDue: Int { eyesTaken + eyesSkipped }
    var walksDue: Int { walksTaken + walksSkipped }

    /// Share of today's breaks that were taken, or nil before the first one.
    var score: Double? {
        let due = eyesDue + walksDue
        return due == 0 ? nil : Double(eyesTaken + walksTaken) / Double(due)
    }

    mutating func record(_ rest: Rest, taken: Bool) {
        switch (rest, taken) {
        case (.eyes, true): eyesTaken += 1
        case (.eyes, false): eyesSkipped += 1
        case (.walk, true): walksTaken += 1
        case (.walk, false): walksSkipped += 1
        }
    }

    static var today: String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    private static let key = "health"

    static func load(from defaults: UserDefaults) -> Health {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(Health.self, from: data), saved.day == today else { return Health() }
        return saved
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
