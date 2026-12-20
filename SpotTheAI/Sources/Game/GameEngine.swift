import Foundation
import Observation

enum GameMode: Hashable {
    case classic
    case daily(dayKey: Int)

    var isDaily: Bool {
        if case .daily = self { return true }
        return false
    }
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

    /// - Parameter rounds: must not be empty.
    init(rounds: [Round], mode: GameMode, seed: UInt64 = .random(in: 0 ... .max)) {
        precondition(!rounds.isEmpty, "GameEngine needs at least one round")
        self.mode = mode
        var rng = SeededGenerator(seed: seed)
        // Sort first so the same seed gives the same order regardless of file order.
        var ordered = rounds.sorted { $0.id < $1.id }.shuffled(using: &rng)
        if mode.isDaily { ordered = Array(ordered.prefix(DailyChallenge.questionCount)) }
        pool = ordered
        queue = ordered
        let first = queue.removeFirst()
        question = Question(round: first, images: first.images.shuffled(using: &rng))
        self.rng = rng
    }

    static func timeLimit(forQuestion index: Int) -> TimeInterval {
        max(minTime, maxTime - timeStep * Double(index))
    }

    var totalQuestions: Int? { mode.isDaily ? pool.count : nil }
    var questionNumber: Int { answeredCount + (phase == .playing ? 1 : 0) }
    var timeFraction: Double { timeLimit == 0 ? 0 : max(0, timeRemaining / timeLimit) }
    var canRevive: Bool { phase == .gameOver && !mode.isDaily && !reviveUsed && lives == 0 }

    /// True when the reveal on screen is the last one before the game ends.
    var isLastReveal: Bool {
        guard case .revealed = phase else { return false }
        return lives == 0 || (mode.isDaily && queue.isEmpty)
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
            // The daily challenge always plays all its questions.
            if !mode.isDaily { lives -= 1 }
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
        timeLimit = Self.timeLimit(forQuestion: answeredCount)
        timeRemaining = timeLimit
        questionsStarted += 1
        phase = .playing
    }
}
