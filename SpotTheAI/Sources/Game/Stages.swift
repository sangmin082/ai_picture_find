import Foundation

/// One stage of the stage mode: a short fixed set of questions with a pass mark.
struct StageDefinition {
    let number: Int
    /// Category the stage is themed on, or nil for a mixed stage.
    let category: String?
    let required: Int
    let timeLimit: TimeInterval
    let rounds: [Round]

    var questionCount: Int { rounds.count }
}

enum StageCatalog {
    static let count = 50
    /// Stages up to this number are themed on one category each; later ones mix everything.
    static let themedCount = 30
    static let questionCount = 5

    /// Correct answers needed to pass.
    static func required(for stage: Int) -> Int {
        if stage <= 10 { return 3 }
        if stage <= 30 { return 4 }
        return 5
    }

    /// Seconds per question; the same for every question of a stage.
    static func timeLimit(for stage: Int) -> TimeInterval {
        max(GameEngine.minTime, GameEngine.maxTime - 0.12 * Double(stage - 1))
    }

    /// 0 = failed, 3 = every answer right.
    static func stars(stage: Int, correct: Int, total: Int = questionCount) -> Int {
        guard correct >= min(required(for: stage), total) else { return 0 }
        if correct >= total { return 3 }
        if correct == total - 1 { return 2 }
        return 1
    }

    static func seed(for stage: Int) -> UInt64 { UInt64(stage) &* 0x9E6C_63D0_676A_9A99 &+ 0x51ED }

    /// The same stage number always gives the same rounds.
    static func definition(_ stage: Int, rounds: [Round]) -> StageDefinition {
        let ordered = rounds.sorted { $0.id < $1.id }
        let categories = Array(Set(ordered.map(\.category))).sorted()
        var rng = SeededGenerator(seed: seed(for: stage))
        var category: String?
        var picked: [Round]
        if stage <= themedCount, !categories.isEmpty {
            let name = categories[(stage - 1) % categories.count]
            category = name
            picked = ordered.filter { $0.category == name }.shuffled(using: &rng)
            if picked.count < questionCount {
                // Small categories are topped up from the rest of the collection.
                picked += ordered.filter { $0.category != name }.shuffled(using: &rng)
            }
        } else {
            picked = ordered.shuffled(using: &rng)
        }
        if categories.count < 2 { category = nil }
        return StageDefinition(number: stage, category: category,
                               required: required(for: stage),
                               timeLimit: timeLimit(for: stage),
                               rounds: Array(picked.prefix(questionCount)))
    }
}

/// Hearts for the stage mode: one per attempt, refilled over time.
struct HeartBank: Codable, Equatable {
    static let capacity = 5
    static let interval: TimeInterval = 20 * 60

    private(set) var stored = HeartBank.capacity
    /// When the heart currently refilling started to refill.
    private(set) var anchor = Date(timeIntervalSince1970: 0)

    func count(at now: Date) -> Int {
        guard stored < Self.capacity else { return stored }
        let refilled = Int(max(0, now.timeIntervalSince(anchor)) / Self.interval)
        return min(Self.capacity, stored + refilled)
    }

    /// Seconds until the next heart, or nil when full.
    func nextHeart(at now: Date) -> TimeInterval? {
        guard count(at: now) < Self.capacity else { return nil }
        let elapsed = max(0, now.timeIntervalSince(anchor))
        return Self.interval - elapsed.truncatingRemainder(dividingBy: Self.interval)
    }

    private mutating func settle(at now: Date) {
        let current = count(at: now)
        if current < Self.capacity {
            anchor = anchor.addingTimeInterval(Double(current - stored) * Self.interval)
            // A clock set back must not freeze the refill.
            if anchor > now { anchor = now }
        }
        stored = current
    }

    mutating func spend(at now: Date) -> Bool {
        settle(at: now)
        guard stored > 0 else { return false }
        let wasFull = stored >= Self.capacity
        stored -= 1
        if wasFull, stored < Self.capacity { anchor = now }
        return true
    }

    /// Bonus hearts (refund, rewarded ad) may go above the capacity.
    mutating func add(_ amount: Int, at now: Date) {
        settle(at: now)
        stored += amount
    }
}
