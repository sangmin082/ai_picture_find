import Foundation
import Observation

enum GameMode: Hashable {
    case classic
    case daily(dayKey: Int)
    case stage(Int)

    var isDaily: Bool {
        if case .daily = self { return true }
        return false
    }

    var stageNumber: Int? {
        if case .stage(let number) = self { return number }
        return nil
    }

    /// Daily challenges and stages play a fixed set of questions and have no lives.
    var isFixedLength: Bool { isDaily || stageNumber != nil }
}

enum Outcome: Equatable {
    case correct(points: Int)
    case wrong(selected: Int)
    case timeout
}

enum GamePhase: Equatable {
    case playing
    case revealed(Outcome)
    case gameOver
}

struct Question: Equatable {
    let round: Round
    /// The four images in display order.
    let images: [RoundImage]

    var aiIndex: Int { images.firstIndex { $0.isAI } ?? 0 }
}

struct GameSummary: Hashable {
    let mode: GameMode
    let score: Int
    let correct: Int
    let answered: Int
    let bestCombo: Int

    var accuracy: Double { answered == 0 ? 0 : Double(correct) / Double(answered) }
}

/// Game rules, independent of UI. The view drives time with `tick`.
@Observable
final class GameEngine {
    static let startingLives = 3
    static let maxTime: TimeInterval = 10
    static let minTime: TimeInterval = 4
    static let timeStep: TimeInterval = 0.4

    let mode: GameMode
    private(set) var phase: GamePhase = .playing
    private(set) var lives = GameEngine.startingLives
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var bestCombo = 0
    private(set) var correctCount = 0
    private(set) var answeredCount = 0
    private(set) var question: Question
    private(set) var timeLimit: TimeInterval = GameEngine.maxTime
    private(set) var timeRemaining: TimeInterval = GameEngine.maxTime
    private(set) var reviveUsed = false
    /// Increases once per question shown; identifies the current question in the UI.
    private(set) var questionsStarted = 1

    @ObservationIgnored private let pool: [Round]
    @ObservationIgnored private var queue: [Round]
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private let timeRule: (Int) -> TimeInterval

    /// - Parameters:
    ///   - rounds: must not be empty.
    ///   - timeLimits: seconds for the question at an index; defaults to the shrinking classic rule.
    init(rounds: [Round], mode: GameMode, seed: UInt64 = .random(in: 0 ... .max),
         timeLimits: ((Int) -> TimeInterval)? = nil) {
        precondition(!rounds.isEmpty, "GameEngine needs at least one round")
        self.mode = mode
        timeRule = timeLimits ?? GameEngine.timeLimit(forQuestion:)
        var rng = SeededGenerator(seed: seed)
        // Sort first so the same seed gives the same order regardless of file order.
        var ordered = rounds.sorted { $0.id < $1.id }.shuffled(using: &rng)
        if mode.isDaily { ordered = Array(ordered.prefix(DailyChallenge.questionCount)) }
        pool = ordered
        queue = ordered
        let first = queue.removeFirst()
        question = Question(round: first, images: first.images.shuffled(using: &rng))
        self.rng = rng
        timeLimit = timeRule(0)
        timeRemaining = timeLimit
    }

    static func timeLimit(forQuestion index: Int) -> TimeInterval {
        max(minTime, maxTime - timeStep * Double(index))
    }

    var totalQuestions: Int? { mode.isFixedLength ? pool.count : nil }
    var questionNumber: Int { answeredCount + (phase == .playing ? 1 : 0) }
    var timeFraction: Double { timeLimit == 0 ? 0 : max(0, timeRemaining / timeLimit) }
    var canRevive: Bool { phase == .gameOver && !mode.isFixedLength && !reviveUsed && lives == 0 }

    /// True when the reveal on screen is the last one before the game ends.
    var isLastReveal: Bool {
        guard case .revealed = phase else { return false }
        return lives == 0 || (mode.isFixedLength && queue.isEmpty)
    }

    var summary: GameSummary {
        GameSummary(mode: mode, score: score, correct: correctCount, answered: answeredCount, bestCombo: bestCombo)
    }

    func tick(_ dt: TimeInterval) {
        guard phase == .playing else { return }
        timeRemaining = max(0, timeRemaining - dt)
        if timeRemaining == 0 { resolve(.timeout) }
    }

    func select(_ index: Int) {
        guard phase == .playing, question.images.indices.contains(index) else { return }
        if index == question.aiIndex {
            let timeBonus = Int((50 * timeFraction).rounded())
            let comboBonus = min(combo, 10) * 20
            resolve(.correct(points: 100 + timeBonus + comboBonus))
        } else {
            resolve(.wrong(selected: index))
        }
    }

    private func resolve(_ outcome: Outcome) {
        answeredCount += 1
        if case .correct(let points) = outcome {
            score += points
            correctCount += 1
            combo += 1
            bestCombo = max(bestCombo, combo)
        } else {
            combo = 0
            // Daily challenges and stages always play all their questions.
            if !mode.isFixedLength { lives -= 1 }
        }
        phase = .revealed(outcome)
    }

    /// Leave the reveal screen: next question, or game over.
    func next() {
        guard case .revealed = phase else { return }
        if isLastReveal {
            phase = .gameOver
            return
        }
        startNextQuestion()
    }

    /// One extra life after a rewarded ad. Only once per game.
    func revive() {
        guard canRevive else { return }
        reviveUsed = true
        lives = 1
        startNextQuestion()
    }

    private func startNextQuestion() {
        if queue.isEmpty { queue = pool.shuffled(using: &rng) }
        let round = queue.removeFirst()
        question = Question(round: round, images: round.images.shuffled(using: &rng))
        timeLimit = timeRule(answeredCount)
        timeRemaining = timeLimit
        questionsStarted += 1
        phase = .playing
    }
}
