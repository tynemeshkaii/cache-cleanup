import SwiftUI

/// Single source of truth for the marketing version shown in the UI.
/// Sync this with build_dmg.sh version argument before each release.
let appVersion = "2.1.0"

@main
struct MacCacheCleanerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 960, minHeight: 720)
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
    }
}
