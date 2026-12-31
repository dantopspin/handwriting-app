import SwiftData
import SwiftUI

@main
struct EscritoireApp: App {
    @State private var hands = HandStore()

    init() {
        // Left behind if the app was closed while sharing.
        PageExport.removeOldFiles()
        BarTitles.setUp()
    }

    var body: some Scene {
        WindowGroup {
            PagesView()
                .environment(hands)
        }
        .modelContainer(for: Letter.self)
    }
}
