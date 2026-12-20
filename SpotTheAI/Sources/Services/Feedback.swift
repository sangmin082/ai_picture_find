import AVFoundation
import UIKit

/// Haptics and short synthesized tones (no audio files needed).
@MainActor
final class Feedback {
    static let shared = Feedback()

    enum Effect: CaseIterable {
        case tap, correct, wrong, timeout, gameOver

        /// (frequency Hz, duration s) segments played back to back.
        var notes: [(Double, Double)] {
            switch self {
            case .tap: return [(880, 0.04)]
            case .correct: return [(660, 0.08), (990, 0.14)]
            case .wrong: return [(220, 0.10), (165, 0.20)]
            case .timeout: return [(330, 0.12), (220, 0.22)]
            case .gameOver: return [(392, 0.14), (330, 0.14), (262, 0.30)]
            }
        }
    }

    private var players: [Effect: AVAudioPlayer] = [:]
    private let notification = UINotificationFeedbackGenerator()
    private let impact = UIImpactFeedbackGenerator(style: .light)

    private init() {
        // .ambient respects the silent switch and mixes with the user's music.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for effect in Effect.allCases {
            if let player = try? AVAudioPlayer(data: Self.wav(effect.notes)) {
                player.volume = 0.5
                player.prepareToPlay()
                players[effect] = player
            }
        }
    }

    func play(_ effect: Effect) {
        let settings = Settings.shared
        if settings.soundEnabled, let player = players[effect] {
            player.currentTime = 0
            player.play()
        }
        guard settings.hapticsEnabled else { return }
        switch effect {
        case .tap: impact.impactOccurred()
        case .correct: notification.notificationOccurred(.success)
        case .wrong, .timeout: notification.notificationOccurred(.error)
        case .gameOver: notification.notificationOccurred(.warning)
        }
    }

    /// 16-bit mono PCM WAV of sine segments with a short fade to avoid clicks.
    private static func wav(_ notes: [(Double, Double)]) -> Data {
        let sampleRate = 44_100.0
        var samples: [Int16] = []
        for (frequency, duration) in notes {
            let count = Int(sampleRate * duration)
            let fade = max(1, Int(sampleRate * 0.008))
            for i in 0..<count {
                let envelope = min(1, Double(min(i, count - 1 - i)) / Double(fade))
                let value = sin(2 * .pi * frequency * Double(i) / sampleRate) * envelope * 0.6
                samples.append(Int16(value * Double(Int16.max)))
            }
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(36 + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate) * 2)
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        for sample in samples { append(sample) }
        return data
    }
}
