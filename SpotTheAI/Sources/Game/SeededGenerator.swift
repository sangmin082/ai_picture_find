import Foundation

/// SplitMix64: small deterministic generator so a daily seed gives everyone the same rounds.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum DailyChallenge {
    static let questionCount = 10

    /// yyyyMMdd in the device calendar, e.g. 20261220.
    static func dayKey(for date: Date = .now, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    static func seed(for dayKey: Int) -> UInt64 { UInt64(dayKey) &* 0x2545_F491_4F6C_DD1D }
}
