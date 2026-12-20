import Foundation

/// Launch arguments for App Store screenshots, e.g. `-screen reveal`.
/// Values: home, game, reveal, result, settings, credits. Ignored in release builds.
enum DebugOptions {
    /// `-uitest 1`: UI tests are driving the app. Skips Game Center and ads, and
    /// tags the tiles so the test can tell which one is the AI image.
    static var uiTest: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "uitest")
        #else
        return false
        #endif
    }

    static var screen: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "screen")
        #else
        return nil
        #endif
    }
}
