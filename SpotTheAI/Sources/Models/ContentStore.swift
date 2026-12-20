import UIKit

/// Loads rounds.json and the bundled images (Resources/Content).
final class ContentStore {
    static let shared = ContentStore()

    let rounds: [Round]
    let categories: [String: LocalizedText]
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        if let url = Bundle.main.url(forResource: "rounds", withExtension: "json", subdirectory: "Content"),
           let data = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(RoundsFile.self, from: data) {
            rounds = file.rounds
            categories = file.categories
        } else {
            assertionFailure("rounds.json missing or invalid; run scripts/build_rounds.py")
            rounds = []
            categories = [:]
        }
    }

    func image(named file: String) -> UIImage? {
        if let hit = cache.object(forKey: file as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Content/images"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: file as NSString)
        return image
    }

    func categoryName(_ key: String) -> String {
        categories[key]?.localized ?? key
    }

    /// Every human painting used in the game, for the credits screen.
    var credits: [RoundImage] {
        rounds.flatMap(\.images)
            .filter { !$0.isAI }
            .sorted { ($0.artist ?? "", $0.title ?? "") < ($1.artist ?? "", $1.title ?? "") }
    }

    var usesPlaceholders: Bool {
        rounds.contains { $0.images.contains { $0.placeholder == true } }
    }
}
