import Foundation

/// Launch arguments for App Store screenshots, e.g. `-screen reveal`.
/// Values: home, game, reveal, result, settings, credits. Ignored in release builds.
enum DebugOptions {
    static var screen: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "screen")
        #else
        return nil
        #endif
    }
}
