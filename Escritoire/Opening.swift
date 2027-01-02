import SwiftUI

/// Goes on from the launch screen. iOS takes that away as soon as the app is ready, often while the icon is still growing,
/// and the envelope would be seen through the letters. Here it waits for the icon, leaves, and only then the letters come.
struct Opening: View {
    enum Stage {
        /// The icon is still growing. Nothing else is built yet, or the movement would stutter.
        case growing
        /// The icon stands still, and the first screen is built behind it.
        case building
        case done
    }

    /// Only once, not again for a second window.
    private(set) static var isDone = false

    @Binding var stage: Stage
    @State private var hasEnvelope = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Brand.Colors.ground
            Image("LaunchEnvelope")
                .opacity(hasEnvelope ? 1 : 0)
                .scaleEffect(hasEnvelope || reduceMotion ? 1 : 1.08)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // As long as iOS takes to open an app.
            try? await Task.sleep(for: .seconds(0.35))
            stage = .building
            try? await Task.sleep(for: .seconds(0.2))
            withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { hasEnvelope = false }
            try? await Task.sleep(for: .seconds(0.2))
            Self.isDone = true
            withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { stage = .done }
        }
    }
}
