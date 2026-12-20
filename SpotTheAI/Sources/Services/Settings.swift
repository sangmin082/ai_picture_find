import Foundation
import Observation

/// Persistent settings and records, stored in UserDefaults.
@MainActor
@Observable
final class Settings {
    static let shared = Settings()

    private enum Key {
        static let sound = "soundEnabled"
        static let haptics = "hapticsEnabled"
        static let best = "bestScore"
        static let dailyDay = "dailyDayKey"
        static let dailyScore = "dailyScore"
        static let dailyCorrect = "dailyCorrect"
        static let gamesPlayed = "gamesPlayed"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: Key.sound) } }
    var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) } }
    private(set) var bestScore: Int
    private(set) var dailyDayKey: Int
    private(set) var dailyScore: Int
    private(set) var dailyCorrect: Int
    /// Finished classic games, used to pace interstitial ads.
    private(set) var gamesPlayed: Int

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.sound: true, Key.haptics: true])
        soundEnabled = defaults.bool(forKey: Key.sound)
        hapticsEnabled = defaults.bool(forKey: Key.haptics)
        bestScore = defaults.integer(forKey: Key.best)
        dailyDayKey = defaults.integer(forKey: Key.dailyDay)
        dailyScore = defaults.integer(forKey: Key.dailyScore)
        dailyCorrect = defaults.integer(forKey: Key.dailyCorrect)
        gamesPlayed = defaults.integer(forKey: Key.gamesPlayed)
    }

    func hasPlayedDaily(on dayKey: Int = DailyChallenge.dayKey()) -> Bool {
        dailyDayKey == dayKey
    }

    /// Marks today's challenge as used when it starts, so quitting does not allow a retry.
    func beginDaily(dayKey: Int) {
        dailyDayKey = dayKey
        dailyScore = 0
        dailyCorrect = 0
        defaults.set(dayKey, forKey: Key.dailyDay)
        defaults.set(0, forKey: Key.dailyScore)
        defaults.set(0, forKey: Key.dailyCorrect)
    }

    /// Stores a finished game. Returns true when it set a new classic best score.
    @discardableResult
    func record(_ summary: GameSummary) -> Bool {
        switch summary.mode {
        case .daily(let dayKey):
            guard dayKey == dailyDayKey else { return false }
            dailyScore = summary.score
            dailyCorrect = summary.correct
            defaults.set(dailyScore, forKey: Key.dailyScore)
            defaults.set(dailyCorrect, forKey: Key.dailyCorrect)
            return false
        case .classic:
            gamesPlayed += 1
            defaults.set(gamesPlayed, forKey: Key.gamesPlayed)
            guard summary.score > bestScore else { return false }
            bestScore = summary.score
            defaults.set(bestScore, forKey: Key.best)
            return true
        }
    }
}
