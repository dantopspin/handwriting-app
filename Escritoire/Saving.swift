import SwiftData
import UIKit

extension ModelContext {
    /// Saves now, and says so if that fails. SwiftData also saves by itself, but only now and then.
    func keep() {
        do {
            try save()
            SaveProblem.quietUntil = .distantPast
        } catch {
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
