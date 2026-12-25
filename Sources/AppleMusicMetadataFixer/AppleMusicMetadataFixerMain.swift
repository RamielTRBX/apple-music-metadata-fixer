import SwiftUI

struct AppleMusicMetadataFixerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 880, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 730)
    }
}

@main
enum Main {
    static func main() {
        AppleMusicMetadataFixerApp.main()
    }
}
