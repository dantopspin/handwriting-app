import SwiftUI
import Testing
@testable import Escritoire

@MainActor struct LaunchTests {
    /// The launch screen can't read `Brand`, so its colour stands in the assets a second time.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func theAppOpensOnTheSameColor(style: UIUserInterfaceStyle) throws {
        let look = UITraitCollection(userInterfaceStyle: style)
        let launch = try #require(UIColor(named: "LaunchGround")).resolvedColor(with: look)
        let ground = UIColor(Brand.Colors.ground).resolvedColor(with: look)
        func parts(_ color: UIColor) -> [Int] {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: nil)
            return [r, g, b].map { Int(($0 * 255).rounded()) }
        }
        #expect(parts(launch) == parts(ground))
        #expect(UIImage(named: "LaunchEnvelope") != nil)
    }
}
