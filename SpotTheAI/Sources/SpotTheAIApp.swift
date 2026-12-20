import SwiftUI

@main
struct SpotTheAIApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.light)
                .tint(Theme.vermilion)
        }
    }
}
