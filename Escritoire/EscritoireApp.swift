import SwiftData
import SwiftUI

@main
struct EscritoireApp: App {
    @State private var hands = HandStore()
    @State private var pro = ProStore()
    @Environment(\.scenePhase) private var phase

    init() {
        // Left behind if the app was closed while sharing.
        PageExport.removeOldFiles()
        HandCopy.removeOldFiles()
    }

    var body: some Scene {
        WindowGroup {
            PagesView()
                .environment(hands)
                .environment(pro)
                // Pro may have run out while the app was away. The App Store doesn't tell.
                .onChange(of: phase) { if phase == .active { Task { await pro.check() } } }
        }
        .modelContainer(for: Letter.self)
    }
}
