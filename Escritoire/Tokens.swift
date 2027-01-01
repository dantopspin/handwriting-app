// Made from design/tokens.json. Change the tokens there, not here.
import SwiftUI

/// The design tokens. The app name and logo are not decided, so they are not here.
enum Brand {
    /// Multiples of 4, named by how two things relate.
    enum Space {
        /// Lines of one thing. A plan and its small print.
        static let bind: CGFloat = 4
        /// A thing and its name. An envelope and “Thank you”.
        static let pair: CGFloat = 8
        /// Equals in one group. One pen and the next pen.
        static let item: CGFloat = 12
        /// A container and what it holds. Screen edge, card edge.
        static let inset: CGFloat = 16
        /// One group and the next. Benefits, then plans.
        static let group: CGFloat = 24
        /// A new subject. Your letter, then “Write for”.
        static let section: CGFloat = 32
        /// A pause. The end of a list, then the mark.
        static let scene: CGFloat = 48
    }

    enum Radius {
        /// Paper, cards, stamps.
        static let paper: CGFloat = 4
        /// Small pictures.
        static let swatch: CGFloat = 12
        /// Tiles and choices.
        static let tile: CGFloat = 16
        /// Lists and cards.
        static let card: CGFloat = 24
        /// Sheets.
        static let sheet: CGFloat = 32
    }

    enum Size {
        /// Every line icon.
        static let icon: CGFloat = 24
        /// Smallest thing to tap.
        static let touch: CGFloat = 44
        /// Main button, list row.
        static let button: CGFloat = 52
        /// Plans, toolbar.
        static let choice: CGFloat = 64
        /// Separators.
        static let hairline: CGFloat = 0.5
        /// The chosen thing.
        static let ring: CGFloat = 2
    }

    enum Colors {
        /// Behind lists.
        static let ground = Color(light: 0xF2F2F6, dark: 0x141416)
        /// Cards and rows.
        static let surface = Color(light: 0xFFFFFF, dark: 0x242428)
        /// Sunken areas.
        static let well = Color(light: 0xE3E3E9, dark: 0x0C0C0E)
        /// Main text.
        static let text = Color(light: 0x1D1D1F, dark: 0xFFFFFF)
        /// Second text.
        static let textQuiet = Color(light: 0x63636A, dark: 0xA9A9B2)
        /// Lines between rows.
        static let separator = Color(light: 0xDCDCE1, dark: 0x3B3C43)
        /// What you can tap.
        static let action = Color(light: 0x1B55C4, dark: 0x8FB4FF)
        /// Text on the main button.
        static let onAction = Color(light: 0xFFFFFF, dark: 0x0B1E47)
        /// Chosen words, always on paper.
        static let selection = Color(light: 0x1B55C4, dark: 0x1B55C4)
        /// Lines of a table being typed, on paper.
        static let paperLine = Color(light: 0xC9CDD8, dark: 0xC9CDD8)
        /// Small buttons on paper.
        static let paperTint = Color(light: 0xEEF2FB, dark: 0xEEF2FB)
        /// An empty place in a formula.
        static let paperPlace = Color(light: 0xDCE5F7, dark: 0xDCE5F7)
        /// Behind the maths keys.
        static let keyboard = Color(light: 0xD6D8DE, dark: 0x2A2B30)
        /// Number keys.
        static let keyDigit = Color(light: 0xFFFFFF, dark: 0x5C5D64)
        /// Sign keys.
        static let keySign = Color(light: 0xEEF2FB, dark: 0x3A4254)
        /// The foot of a screen, under the letters.
        static let desk = Color(light: 0xECE9E3, dark: 0x1C1B1A)
        /// Text beside the letters.
        static let onDesk = Color(light: 0x1D1D1F, dark: 0xFFFFFF)
        /// Second text beside the letters.
        static let onDeskQuiet = Color(light: 0x5F5F65, dark: 0xB4B2AE)
    }

    enum Inks {
        static let blueBlack = Color(hex: 0x14213D)
        static let black = Color(hex: 0x1B1B1B)
        static let blue = Color(hex: 0x1D3FA8)
        static let claret = Color(hex: 0x6E1428)
        static let bottle = Color(hex: 0x1F3D30)
        static let sepia = Color(hex: 0x5A3A1E)
    }

    /// Top and bottom of each sheet of paper.
    enum Papers {
        static let ivory = [Color(hex: 0xFFFEFA), Color(hex: 0xFAF6EC)]
        static let white = [Color(hex: 0xFFFFFF), Color(hex: 0xFAFAF9)]
        static let cream = [Color(hex: 0xFBF3DC), Color(hex: 0xF5EACB)]
        static let blush = [Color(hex: 0xFBE9E7), Color(hex: 0xF6E0DD)]
        static let sky = [Color(hex: 0xE9F1FA), Color(hex: 0xDDE8F5)]
        static let sage = [Color(hex: 0xEAF1E6), Color(hex: 0xDEE8D9)]
        static let kraft = [Color(hex: 0xD9BE96), Color(hex: 0xCDAF83)]
        static let grey = [Color(hex: 0xF6F6F4), Color(hex: 0xEFEFEC)]
    }

    /// Drawn under the ink and multiplied with the paper.
    nonisolated enum Highlighters {
        static let sun = Color(hex: 0xFFE264)
        static let mint = Color(hex: 0xB5E8B8)
        static let rose = Color(hex: 0xFFBFCB)
        static let sky = Color(hex: 0xB4DAFA)
    }

    /// Lit and shaded cloth behind an occasion.
    enum Cloths {
        static let thankYou = [Color(hex: 0x2C4A86), Color(hex: 0x101E40)]
        static let love = [Color(hex: 0x94304A), Color(hex: 0x3B0713)]
    }

    enum Materials {
        static let nibLight = Color(hex: 0xF2DFA6)
        static let nibDark = Color(hex: 0x8D7234)
        static let wax = Color(hex: 0x841B34)
    }

    enum Motion {
        /// A press answers.
        static let tap = Animation.smooth(duration: 0.15)
        /// A choice changes.
        static let change = Animation.smooth(duration: 0.25)
        /// A page or sheet moves.
        static let travel = Animation.smooth(duration: 0.4)
        /// An envelope opens.
        static let unfold = Animation.smooth(duration: 0.6)
        /// Used instead of all of the above when Reduce Motion is on.
        static let reduced = Animation.easeOut(duration: 0.2)
    }

    enum Depth {
        /// Paper lying flat.
        case rest
        /// Buttons over the desk.
        case control
        /// The letter in your hands.
        case lifted

        /// Shadow radius is half the drawn blur.
        fileprivate var near: (y: CGFloat, radius: CGFloat, opacity: Double) {
            switch self {
            case .rest: (1, 1, 0.16)
            case .control: (1, 1, 0.1)
            case .lifted: (2, 2, 0.28)
            }
        }
        fileprivate var far: (y: CGFloat, radius: CGFloat, opacity: Double) {
            switch self {
            case .rest: (4, 4, 0.1)
            case .control: (4, 6, 0.14)
            case .lifted: (12, 12, 0.3)
            }
        }
    }

    enum Text: CaseIterable {
        /// The screen’s one big line.
        case display
        /// A screen’s title.
        case title
        /// A new subject.
        case heading
        /// Main button, bar title.
        case label
        /// The name of an object.
        case name
        /// Describing stationery.
        case voice
        /// Everything you read or tap.
        case body
        /// Help under something.
        case note
        /// Small print.
        case fine

        /// Every size grows with the reader's text size.
        var font: Font {
            switch self {
            case .title: .system(.title, design: .default, weight: .bold)
            case .heading: .system(.title2, design: .default, weight: .bold)
            case .label: .system(.headline, design: .default, weight: .semibold)
            case .name: .system(.headline, design: .default, weight: .semibold)
            case .voice: .system(.body, design: .default, weight: .regular).italic()
            case .body: .system(.body, design: .default, weight: .regular)
            case .note: .system(.subheadline, design: .default, weight: .regular)
            case .fine: .system(.footnote, design: .default, weight: .regular)
            case .display: .system(.largeTitle, weight: .bold) // BrandType draws it at 34 points
            }
        }
    }
}

private struct BrandType: ViewModifier {
    let type: Brand.Text
    @ScaledMetric(relativeTo: .largeTitle) private var display: CGFloat = 34

    func body(content: Content) -> some View {
        content.font(type == .display ? .system(size: display, weight: .bold) : type.font)
    }
}

extension View {
    func brandType(_ type: Brand.Text) -> some View { modifier(BrandType(type: type)) }

    func brandDepth(_ depth: Brand.Depth) -> some View {
        let shade = Color(hex: 0x140C04)
        return shadow(color: shade.opacity(depth.near.opacity), radius: depth.near.radius, y: depth.near.y)
            .shadow(color: shade.opacity(depth.far.opacity), radius: depth.far.radius, y: depth.far.y)
    }
}

nonisolated extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

nonisolated private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
