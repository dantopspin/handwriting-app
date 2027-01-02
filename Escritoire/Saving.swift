import SwiftData
import UIKit

extension ModelContext {
    /// Saves now, and says so if that fails. SwiftData also saves by itself, but only now and then.
    func keep() {
        do {
            try save()
            autosaveEnabled = true
            SaveProblem.quietUntil = .distantPast
        } catch {
            // A failed save leaves a half-written letter open in the database, and the next good one would keep that too:
            // the same letter twice. Reading throws it away. SwiftData must not save by itself until this works again.
            autosaveEnabled = false
            _ = try? fetchCount(FetchDescriptor<Letter>())
            SaveProblem.show { self.keep() }
        }
    }
}

/// Words can be lost on any screen, also under a sheet, so this is shown over whatever is there.
enum SaveProblem {
    /// The page is saved after every pause in typing. Nobody wants to be told each time.
    static var quietUntil = Date.distantPast

    static func show(retry: @escaping () -> Void) {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard .now > quietUntil, var top = window?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        guard !(top is UIAlertController) else { return }
        let alert = UIAlertController(title: String(localized: "Your letter couldn’t be saved"),
                                      message: String(localized: "Check that there is free storage, then try again."), preferredStyle: .alert)
        let again = UIAlertAction(title: String(localized: "Try again"), style: .default) { _ in retry() }
        alert.addAction(UIAlertAction(title: String(localized: "Not now"), style: .cancel) { _ in quietUntil = .now + 60 })
        alert.addAction(again)
        alert.preferredAction = again
        top.present(alert, animated: true)
    }
}
