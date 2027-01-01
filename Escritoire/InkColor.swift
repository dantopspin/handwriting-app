import SwiftUI

/// A color of ink: one from the bottles, or any other.
nonisolated enum InkColor: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    case blueBlack, black, blue, claret, bottle, sepia
    case sky, teal, violet, rose, red
    /// Only a pencil has this one.
    case graphite
    /// Somebody's own color, as 0xRRGGBB.
    case own(UInt32)

    private static let bottles: [InkColor] = [.blueBlack, .black, .blue, .claret, .bottle, .sepia, .sky, .teal, .violet, .rose, .red, .graphite]
    private static let byName = Dictionary(uniqueKeysWithValues: bottles.map { ($0.rawValue, $0) })

    init?(rawValue: String) {
        if let known = Self.byName[rawValue] {
            self = known
        } else if rawValue.count == 7, rawValue.first == "#", let hex = UInt32(rawValue.dropFirst(), radix: 16) {
            self = .own(hex)
        } else { return nil }
    }

    /// Two inks are the same when their names are, so this must not look anything up.
    var rawValue: String {
        switch self {
        case .blueBlack: "blueBlack"
        case .black: "black"
        case .blue: "blue"
        case .claret: "claret"
        case .bottle: "bottle"
        case .sepia: "sepia"
        case .sky: "sky"
        case .teal: "teal"
        case .violet: "violet"
        case .rose: "rose"
        case .red: "red"
        case .graphite: "graphite"
        case .own(let hex): String(format: "#%06X", hex)
        }
    }

    /// Written down as one word, as it always was.
    init(from decoder: Decoder) throws { self = InkColor(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .blueBlack }
    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(rawValue)
    }

    init(_ color: Color) {
        let color = color.resolve(in: EnvironmentValues())
        func part(_ value: Float) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
        self = .own(part(color.red) << 16 | part(color.green) << 8 | part(color.blue))
    }

    var id: Self { self }
    var isOwn: Bool { if case .own = self { true } else { false } }

    var name: String {
        switch self {
        case .blueBlack: "Blue-black"
        case .black: "Black"
        case .blue: "Blue"
        case .claret: "Claret"
        case .bottle: "Bottle green"
        case .sepia: "Sepia"
        case .sky: "Sky blue"
        case .teal: "Teal"
        case .violet: "Violet"
        case .rose: "Rose"
        case .red: "Red"
        case .graphite: "Graphite"
        case .own: "Your color"
        }
    }

    var color: Color {
        switch self {
        case .blueBlack: Color(red: 0.078, green: 0.129, blue: 0.239)
        case .black: Color(red: 0.078, green: 0.078, blue: 0.078)
        case .blue: Color(red: 0.114, green: 0.247, blue: 0.659)
        case .claret: Color(red: 0.431, green: 0.078, blue: 0.157)
        case .bottle: Color(red: 0.122, green: 0.239, blue: 0.188)
        case .sepia: Color(red: 0.353, green: 0.227, blue: 0.118)
        case .sky: Color(red: 0.137, green: 0.463, blue: 0.722)
        case .teal: Color(red: 0.055, green: 0.416, blue: 0.439)
        case .violet: Color(red: 0.341, green: 0.216, blue: 0.604)
        case .rose: Color(red: 0.722, green: 0.2, blue: 0.435)
        case .red: Color(red: 0.725, green: 0.149, blue: 0.118)
        case .graphite: Color(red: 0.271, green: 0.275, blue: 0.298)
        case .own(let hex): Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
    }
}

/// An ink to choose: a letter written with it, on paper, where every ink can be told from the others.
struct InkDot: View {
    let ink: InkColor
    let isOn: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Circle()
                .fill(Material3D.gradient(Color(hex: 0xFFFDF6), Color(hex: 0xF4ECDA)))
                .brandDepth(.rest)
                .overlay { HandLine(text: "a", hand: .easy, ink: ink).frame(width: 20, height: 20) }
                .padding(5)
                .overlay { if isOn { Circle().strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ink.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Opens Apple's color picker, for any other ink.
struct AnyInkDot: View {
    let ink: InkColor
    let choose: (InkColor) -> Void

    var body: some View {
        ColorPicker("Any color", selection: Binding { ink.color } set: { choose(InkColor($0)) }, supportsOpacity: false)
            .labelsHidden()
            // Apple's button is smaller than a finger. A large one that can't be seen takes the taps, and a small ring is seen.
            .scaleEffect(Brand.Size.touch / 28)
            .opacity(0.02)
            .frame(width: Brand.Size.touch, height: Brand.Size.touch)
            .background {
                Circle().strokeBorder(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), lineWidth: 3)
                    .overlay { Circle().fill(ink.color).padding(5) }
                    .frame(width: 28, height: 28)
            }
            .overlay { if ink.isOwn { Circle().strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring).allowsHitTesting(false) } }
            .accessibilityAddTraits(ink.isOwn ? .isSelected : [])
    }
}
