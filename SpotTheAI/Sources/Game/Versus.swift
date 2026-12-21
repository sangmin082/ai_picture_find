import Foundation
import Observation

/// What two players exchange during a 1:1 match.
enum VersusMessage: Codable, Equatable {
    /// Sent until the other side answers; the two nonces pick the shared questions.
    case hello(nonce: UInt64)
    case answer(question: Int, correct: Bool, points: Int)
}

/// The connection to the other player. Game Center in the app, in-memory in tests.
@MainActor
protocol VersusTransport: AnyObject {
    var onMessage: ((VersusMessage) -> Void)? { get set }
    var onDisconnect: (() -> Void)? { get set }
    func send(_ message: VersusMessage)
    func close()
}

enum VersusResult: Equatable {
    case won, lost, draw
    /// The other player left or stopped answering; counts as a win.
    case opponentLeft
}

/// Rules of a 1:1 match: both players get the same questions, a question ends
/// when both have answered (or run out of time), and the higher total wins.
@MainActor
@Observable
final class VersusEngine {
    static let questionCount = 7
    static let timeLimit: TimeInterval = 8
    static let revealTime: TimeInterval = 3.5
    /// How long to wait for the other player's answer before calling the match.
    static let patience: TimeInterval = 20
    static let helloInterval: TimeInterval = 1

    enum Phase: Equatable {
        case connecting
        case playing
        /// Answered; waiting for the other player.
        case waiting
        case revealed
        case finished(VersusResult)
    }

    struct Answer: Equatable {
        let correct: Bool
        let points: Int
        /// Tile the local player tapped; nil for a timeout or for the other player.
        var selected: Int?
    }

    private(set) var phase: Phase = .connecting
    private(set) var questions: [Question] = []
    private(set) var index = 0
    private(set) var myScore = 0
    private(set) var theirScore = 0
    private(set) var myCorrect = 0
    private(set) var theirCorrect = 0
    private(set) var timeRemaining = VersusEngine.timeLimit
    private(set) var myAnswer: Answer?
    private(set) var theirAnswer: Answer?

    @ObservationIgnored private let rounds: [Round]
    @ObservationIgnored private let roomCode: Int
    @ObservationIgnored private let transport: VersusTransport
    @ObservationIgnored private let nonce: UInt64
    @ObservationIgnored private var started = false
    @ObservationIgnored private var received: [Int: Answer] = [:]
    @ObservationIgnored private var sinceHello: TimeInterval = 0
    @ObservationIgnored private var helloReplies = 0
    @ObservationIgnored private var waited: TimeInterval = 0
    @ObservationIgnored private var revealLeft: TimeInterval = 0

    init(rounds: [Round], roomCode: Int, transport: VersusTransport, nonce: UInt64 = .random(in: 0 ... .max)) {
        precondition(!rounds.isEmpty, "VersusEngine needs at least one round")
        self.rounds = rounds
        self.roomCode = roomCode
        self.transport = transport
        self.nonce = nonce
        transport.onMessage = { [weak self] message in self?.handle(message) }
        transport.onDisconnect = { [weak self] in self?.opponentGone() }
    }

    var question: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var timeFraction: Double { max(0, timeRemaining / Self.timeLimit) }
    var opponentAnswered: Bool { received[index] != nil }
    var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    func start() {
        guard !started else { return }
        started = true
        transport.send(.hello(nonce: nonce))
    }

    func tick(_ dt: TimeInterval) {
        switch phase {
        case .connecting:
            // The other side may not be listening yet, so keep knocking.
            guard started else { return }
            sinceHello += dt
            if sinceHello >= Self.helloInterval {
                sinceHello = 0
                transport.send(.hello(nonce: nonce))
            }
        case .playing:
            timeRemaining = max(0, timeRemaining - dt)
            if timeRemaining == 0 { submit(Answer(correct: false, points: 0, selected: nil)) }
        case .waiting:
            waited += dt
            if waited >= Self.patience { finish(.opponentLeft) }
        case .revealed:
            revealLeft -= dt
            if revealLeft <= 0 { advance() }
        case .finished:
            break
        }
    }

    func select(_ tile: Int) {
        guard phase == .playing, let question, question.images.indices.contains(tile) else { return }
        let correct = tile == question.aiIndex
        let points = correct ? 100 + Int((50 * timeFraction).rounded()) : 0
        submit(Answer(correct: correct, points: points, selected: tile))
    }

    /// Leave the match.
    func quit() {
        guard !isFinished else { return }
        phase = .finished(.lost)
        transport.close()
    }

    // MARK: Internals

    private func handle(_ message: VersusMessage) {
        switch message {
        case .hello(let other):
            if phase == .connecting {
                begin(with: other)
            } else if !isFinished, helloReplies < 3 {
                // The other side may have missed our hello; answer so it can begin too.
                // Capped, because a late duplicate must not start an endless exchange.
                helloReplies += 1
                transport.send(.hello(nonce: nonce))
            }
        case .answer(let question, let correct, let points):
            guard received[question] == nil else { return }
            received[question] = Answer(correct: correct, points: points, selected: nil)
            if phase == .waiting, question == index { resolve() }
        }
    }

    private func begin(with other: UInt64) {
        if !started { start() }
        // Symmetric in the two nonces, so both sides build the same list.
        let seed = (UInt64(roomCode) &* 0x9E37_79B9_7F4A_7C15) ^ (nonce ^ other)
        var rng = SeededGenerator(seed: seed)
        let ordered = rounds.sorted { $0.id < $1.id }.shuffled(using: &rng)
        questions = ordered.prefix(Self.questionCount).map {
            Question(round: $0, images: $0.images.shuffled(using: &rng))
        }
        index = 0
        timeRemaining = Self.timeLimit
        phase = .playing
    }

    private func submit(_ answer: Answer) {
        guard phase == .playing else { return }
        myAnswer = answer
        transport.send(.answer(question: index, correct: answer.correct, points: answer.points))
        waited = 0
        phase = .waiting
        if received[index] != nil { resolve() }
    }

    private func resolve() {
        guard let mine = myAnswer, let theirs = received[index] else { return }
        theirAnswer = theirs
        myScore += mine.points
        theirScore += theirs.points
        if mine.correct { myCorrect += 1 }
        if theirs.correct { theirCorrect += 1 }
        revealLeft = Self.revealTime
        phase = .revealed
    }

    private func advance() {
        guard index + 1 < questions.count else {
            finish(myScore == theirScore ? .draw : (myScore > theirScore ? .won : .lost))
            return
        }
        index += 1
        myAnswer = nil
        theirAnswer = nil
        timeRemaining = Self.timeLimit
        phase = .playing
    }

    private func opponentGone() {
        guard !isFinished else { return }
        // The other side closes the match when its last reveal ends; if that
        // happens during ours, every answer is already in and the score decides.
        if phase == .revealed, index + 1 >= questions.count {
            advance()
        } else {
            finish(.opponentLeft)
        }
    }

    private func finish(_ result: VersusResult) {
        phase = .finished(result)
        transport.close()
    }
}

/// A stand-in opponent that answers by itself. Used for screenshots and UI checks.
@MainActor
final class BotTransport: VersusTransport {
    var onMessage: ((VersusMessage) -> Void)?
    var onDisconnect: (() -> Void)?
    private var closed = false
    private var saidHello = false

    func send(_ message: VersusMessage) {
        guard !closed else { return }
        switch message {
        case .hello:
            guard !saidHello else { return }
            saidHello = true
            reply(.hello(nonce: 7), after: 0.3)
        case .answer(let question, _, _):
            let correct = question % 3 != 1
            reply(.answer(question: question, correct: correct, points: correct ? 118 : 0), after: 0.4)
        }
    }

    func close() { closed = true }

    private func reply(_ message: VersusMessage, after delay: TimeInterval) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !self.closed else { return }
            self.onMessage?(message)
        }
    }
}
