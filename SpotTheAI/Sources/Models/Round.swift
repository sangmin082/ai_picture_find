import Foundation

/// Text stored in both languages inside rounds.json.
struct LocalizedText: Codable, Hashable {
    let ko: String
    let en: String

    var localized: String {
        let code = Bundle.main.preferredLocalizations.first ?? "ko"
        return code.hasPrefix("ko") ? ko : en
    }
}

struct RoundImage: Codable, Hashable, Identifiable {
    let file: String
    let isAI: Bool
    var title: String?
    var artist: String?
    var date: String?
    var sourceURL: String?
    var placeholder: Bool?

    var id: String { file }
}

struct Round: Codable, Hashable, Identifiable {
    let id: String
    let category: String
    let hint: LocalizedText
    let images: [RoundImage]
}

struct RoundsFile: Codable {
    let version: Int
    let categories: [String: LocalizedText]
    let rounds: [Round]
}
