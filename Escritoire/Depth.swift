import SwiftUI

/// The materials of the app. Light always falls from above; only real objects have depth.
enum Material3D {
    static func screen(_ scheme: ColorScheme) -> LinearGradient {
        scheme == .dark ? gradient(Color(white: 0.118), Color(red: 0.075, green: 0.078, blue: 0.09))
            : gradient(Color(white: 0.984), Color(red: 0.945, green: 0.945, blue: 0.957))
    }

    static func gradient(_ top: Color, _ bottom: Color) -> LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    /// Fine paper fibres: one small tile, made once and always the same.
    static let grain = grainTile.map { Image(decorative: $0, scale: 2) } ?? Image(uiImage: UIImage())

    nonisolated static let grainTile: CGImage? = {
        let side = 128
        var state: UInt64 = 7
        func random() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 40) / Double(1 << 24)
        }
        let noise = (0..<side * side).map { _ in random() }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let near = noise[y * side + x] + noise[y * side + (x + 1) % side] + noise[((y + 1) % side) * side + x]
                let alpha = max(0, near / 3 - 0.42) * 0.2
                let index = (y * side + x) * 4
                pixels[index] = UInt8(90 * alpha)
                pixels[index + 1] = UInt8(70 * alpha)
                pixels[index + 2] = UInt8(36 * alpha)
                pixels[index + 3] = UInt8(255 * alpha)
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let tile = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return tile
    }()
}

/// A sheet of paper. In Dark Mode it is dimmed, but it stays paper.
struct PaperSheet: View {
    var paper = Paper.named("ivory") ?? .blank
    var isSample = false
    var radius = 3.0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        PaperFace(paper: paper, isSample: isSample)
            .clipShape(shape)
            .overlay { Material3D.grain.resizable(resizingMode: .tile).clipShape(shape) }
            .overlay { if scheme == .dark { shape.fill(Color(red: 0.42, green: 0.3, blue: 0.08).opacity(0.1)) } }
            .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.14), radius: 1, y: 1)
            .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.1), radius: 11, y: 9)
    }
}

/// Two more sheets lying under the top one.
struct PaperStack: View {
    var paper = Occasion.thankYou.paper

    var body: some View {
        ZStack {
            PaperSheet(paper: paper.plain).padding(8).rotationEffect(.degrees(1.9)).offset(y: 5)
            PaperSheet(paper: paper.plain).padding(5).rotationEffect(.degrees(-1.1)).offset(y: 4)
            PaperSheet(paper: paper)
        }
    }
}

extension View {
    /// Writing too long for a small sheet fades out before it reaches what is printed along the bottom.
    func fadesOut(above paper: Paper) -> some View {
        mask {
            GeometryReader { area in
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: min(Brand.Space.group, area.size.height * 0.25))
                    Color.clear.frame(height: area.size.width * paper.edge / 1000 + min(Brand.Space.pair, area.size.height * 0.06))
                }
            }
        }
    }

    /// A place pressed into the surface, for things that lie in it.
    func well(radius: Double) -> some View { modifier(Well(radius: radius)) }
    func screenBackground() -> some View { modifier(ScreenBackground()) }
}

private struct Well: ViewModifier {
    let radius: Double
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content.background {
            RoundedRectangle(cornerRadius: radius)
                .fill(Material3D.gradient(dark ? Color(white: 0.05) : Color(red: 0.89, green: 0.89, blue: 0.91),
                                          dark ? Color(white: 0.1) : Color(red: 0.925, green: 0.925, blue: 0.94))
                    .shadow(.inner(color: .black.opacity(dark ? 0.6 : 0.16), radius: 3, y: 2)))
        }
    }
}

private struct ScreenBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background { Material3D.screen(scheme).ignoresSafeArea() }
    }
}

/// Two texts at the ends of a line, or one above the other when the text is very large.
struct SideBySide<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) { content }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Group(subviews: content) { parts in
                    ForEach(parts) { part in
                        if part.id != parts.first?.id { Spacer(minLength: 0) }
                        part
                    }
                }
            }
        }
    }
}

/// The one main button of a screen.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        let top = dark ? Color(red: 0.702, green: 0.788, blue: 0.973) : Color(red: 0.161, green: 0.294, blue: 0.565)
        configuration.label
            .font(Brand.Text.label.font)
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .foregroundStyle(!isEnabled ? AnyShapeStyle(Brand.Colors.textQuiet) : AnyShapeStyle(dark ? InkColor.blueBlack.color : .white))
            .padding(.vertical, Brand.Space.item)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if isEnabled {
                    Capsule().fill(Material3D.gradient(top, .accentColor).shadow(.inner(color: .white.opacity(0.3), radius: 0.5, y: 0.5)))
                        .shadow(color: .black.opacity(dark ? 0.35 : 0.18), radius: 5, y: 4)
                } else {
                    Capsule().fill(Brand.Colors.surface.opacity(0.6))
                }
            }
            .brightness(configuration.isPressed ? -0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(.capsule)
    }
}
