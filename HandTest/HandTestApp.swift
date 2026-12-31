import SwiftUI

@main
struct HandTestApp: App {
    @State private var model = HandModel()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                if model.isShowingPage { PageView(model: model) } else { CaptureView(model: model) }
            }
        }
    }
}
