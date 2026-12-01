import SwiftUI

struct AppleMusicMetadataFixerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 560, minHeight: 580)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 640, height: 680)
    }
}

@main
enum Main {
    static func main() {
        AppleMusicMetadataFixerApp.main()
    }
}
