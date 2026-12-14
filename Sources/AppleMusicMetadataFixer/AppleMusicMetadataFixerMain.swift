import SwiftUI

struct AppleMusicMetadataFixerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 620, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 680, height: 700)
    }
}

@main
enum Main {
    static func main() {
        AppleMusicMetadataFixerApp.main()
    }
}
