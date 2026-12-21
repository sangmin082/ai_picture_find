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
        static let stageStars = "stageStars"
        static let hearts = "hearts"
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
    /// Best stars per stage; index 0 is stage 1. Stages never played are missing or 0.
    private(set) var stageStars: [Int]
    private(set) var hearts: HeartBank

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
        stageStars = (defaults.array(forKey: Key.stageStars) as? [Int]) ?? []
        hearts = defaults.data(forKey: Key.hearts)
            .flatMap { try? JSONDecoder().decode(HeartBank.self, from: $0) } ?? HeartBank()
    }

    // MARK: Stages

    func stars(for stage: Int) -> Int {
        stageStars.indices.contains(stage - 1) ? stageStars[stage - 1] : 0
    }

    /// The furthest stage that can be played: one past the last cleared stage.
    var unlockedStage: Int {
        let cleared = stageStars.lastIndex { $0 > 0 }.map { $0 + 1 } ?? 0
        return min(StageCatalog.count, cleared + 1)
    }

    var totalStars: Int { stageStars.reduce(0, +) }

    /// Keeps the best result. Returns true when the stage was cleared for the first time.
    @discardableResult
    func recordStage(_ stage: Int, stars: Int) -> Bool {
        guard stage >= 1, stage <= StageCatalog.count else { return false }
        let previous = self.stars(for: stage)
        guard stars > previous else { return false }
        if stageStars.count < stage {
            stageStars += Array(repeating: 0, count: stage - stageStars.count)
        }
        stageStars[stage - 1] = stars
        defaults.set(stageStars, forKey: Key.stageStars)
        return previous == 0
    }

    func spendHeart(at now: Date = .now) -> Bool {
        let spent = hearts.spend(at: now)
        saveHearts()
        return spent
    }

    func addHearts(_ amount: Int, at now: Date = .now) {
        hearts.add(amount, at: now)
        saveHearts()
    }

    private func saveHearts() {
        defaults.set(try? JSONEncoder().encode(hearts), forKey: Key.hearts)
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
        case .stage:
            gamesPlayed += 1
            defaults.set(gamesPlayed, forKey: Key.gamesPlayed)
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
