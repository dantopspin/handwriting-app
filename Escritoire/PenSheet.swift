import SwiftUI

/// Pens lying in their tray, the inks, and how neat the writing is.
struct PenSheet: View {
    @Bindable var letter: Letter
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: Brand.Space.group) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.item, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : 4),
                          spacing: Brand.Space.inset) {
                    ForEach(PenKind.allCases) { pen in penButton(pen) }
                }
                HStack {
                    ForEach(InkColor.allCases) { ink in
                        inkButton(ink)
                        if ink != InkColor.allCases.last { Spacer(minLength: 0) }
                    }
                }
                VStack(spacing: Brand.Space.bind) {
                    SideBySide {
                        Text("Neatness").brandType(.name).foregroundStyle(Brand.Colors.text)
                        Text(neatnessName).foregroundStyle(Brand.Colors.textQuiet)
                    }
                    Slider(value: $letter.neatness, in: 0...1, step: 0.1)
                }
                // The slider itself would read out a long number.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Neatness")
                .accessibilityValue(neatnessName)
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 0.2 : -0.2
                    letter.neatness = min(1, max(0, ((letter.neatness + step) * 10).rounded() / 10))
                }
            }
            .padding(.horizontal, Brand.Space.inset)
            .padding(.top, Brand.Space.pair)
            .padding(.bottom, Brand.Space.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .panel("Pen", detent: .custom(Panel.Short.self)) { dismiss() }
        .sensoryFeedback(.selection, trigger: letter.pen)
        .sensoryFeedback(.selection, trigger: letter.ink)
    }

    private var neatnessName: String {
        switch letter.neatness {
        case ..<0.35: "Loose"
        case ..<0.75: "Natural"
        default: "Neat"
        }
    }

    private func penButton(_ pen: PenKind) -> some View {
        let isOn = letter.pen == pen
        return Button {
            withAnimation(.snappy) { letter.pen = pen }
        } label: {
            VStack(spacing: 9) {
                Color.clear
                    .frame(height: 160)
                    .overlay(alignment: .top) {
                        PenDrawing(kind: pen).frame(width: 48, height: 190).offset(y: isOn ? 14 : 48)
                    }
                    .clipShape(.rect(cornerRadius: 20))
                    .well(radius: 20)
                Text(pen.name)
                    .font(.system(.callout, design: .serif, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func inkButton(_ ink: InkColor) -> some View {
        Button { letter.ink = ink } label: {
            // On paper, where every ink can be told from the others.
            Circle()
                .fill(Material3D.gradient(Color(hex: 0xFFFDF6), Color(hex: 0xF4ECDA)))
                .brandDepth(.rest)
                .overlay { HandLine(text: "a", hand: .easy, ink: ink).frame(width: 20, height: 20) }
                .padding(5)
                .overlay { if letter.ink == ink { Circle().strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ink.name)
        .accessibilityAddTraits(letter.ink == ink ? .isSelected : [])
    }
}

/// A pen seen from above, drawn in a 48 by 190 space.
private struct PenDrawing: View {
    let kind: PenKind
    @Environment(\.colorScheme) private var scheme

    private var colors: (dark: Color, middle: Color, light: Color) {
        let lift = scheme == .dark ? 0.12 : 0
        func tone(_ color: Color) -> Color { color.mix(with: .white, by: lift) }
        return switch kind {
        case .ballpoint: (tone(Color(red: 0.063, green: 0.067, blue: 0.086)), tone(Color(red: 0.176, green: 0.184, blue: 0.212)), Color(red: 0.482, green: 0.498, blue: 0.545))
        case .fountain: (tone(Color(red: 0.055, green: 0.125, blue: 0.278)), tone(Color(red: 0.122, green: 0.247, blue: 0.498)), Color(red: 0.435, green: 0.576, blue: 0.863))
        case .gel: (tone(Color(red: 0.231, green: 0.027, blue: 0.075)), tone(Color(red: 0.431, green: 0.078, blue: 0.157)), Color(red: 0.753, green: 0.376, blue: 0.478))
        case .feltTip: (tone(Color(red: 0.043, green: 0.114, blue: 0.082)), tone(Color(red: 0.122, green: 0.239, blue: 0.188)), Color(red: 0.42, green: 0.612, blue: 0.518))
        }
    }

    var body: some View {
        Canvas { canvas, _ in
            let colors = colors
            func across(_ stops: [Gradient.Stop], _ left: Double, _ right: Double) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: right, y: 0))
            }
            let barrel: [Gradient.Stop] = [.init(color: colors.dark, location: 0), .init(color: colors.light, location: 0.32),
                                           .init(color: colors.middle, location: 0.55), .init(color: colors.dark, location: 1)]
            let gold: [Gradient.Stop] = [.init(color: Color(red: 0.553, green: 0.447, blue: 0.204), location: 0),
                                         .init(color: Color(red: 0.949, green: 0.875, blue: 0.651), location: 0.35),
                                         .init(color: Color(red: 0.58, green: 0.463, blue: 0.227), location: 1)]
            let steel = Color(red: 0.49, green: 0.506, blue: 0.545)
            func shape(_ points: [(Double, Double)]) -> Path {
                Path { path in
                    path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                    path.closeSubpath()
                }
            }
            switch kind {
            case .ballpoint:
                canvas.fill(shape([(14, 58), (22, 26), (26, 26), (34, 58)]), with: across([.init(color: Color(white: 0.68), location: 0), .init(color: Color(white: 0.92), location: 0.35), .init(color: Color(white: 0.62), location: 1)], 14, 34))
                canvas.fill(shape([(22, 26), (23, 18), (25, 18), (26, 26)]), with: .color(steel))
            case .fountain:
                var nib = Path()
                nib.move(to: CGPoint(x: 24, y: 8))
                nib.addCurve(to: CGPoint(x: 33, y: 44), control1: CGPoint(x: 32, y: 22), control2: CGPoint(x: 35, y: 34))
                nib.addLine(to: CGPoint(x: 30, y: 58))
                nib.addLine(to: CGPoint(x: 18, y: 58))
                nib.addLine(to: CGPoint(x: 15, y: 44))
                nib.addCurve(to: CGPoint(x: 24, y: 8), control1: CGPoint(x: 13, y: 34), control2: CGPoint(x: 16, y: 22))
                canvas.fill(nib, with: across(gold, 13, 35))
                let slit = Color(red: 0.23, green: 0.18, blue: 0.07)
                canvas.stroke(Path { $0.move(to: CGPoint(x: 24, y: 9)); $0.addLine(to: CGPoint(x: 24, y: 34)) }, with: .color(slit), lineWidth: 1.4)
                canvas.fill(Path(ellipseIn: CGRect(x: 21.6, y: 33.6, width: 4.8, height: 4.8)), with: .color(slit))
            case .gel:
                canvas.fill(shape([(14, 58), (20, 30), (28, 30), (34, 58)]), with: .color(colors.light))
                canvas.fill(shape([(22, 30), (23, 20), (25, 20), (26, 30)]), with: .color(steel))
            case .feltTip:
                var tip = Path()
                tip.move(to: CGPoint(x: 19, y: 36))
                tip.addLine(to: CGPoint(x: 19, y: 26))
                tip.addCurve(to: CGPoint(x: 29, y: 22), control1: CGPoint(x: 19, y: 20), control2: CGPoint(x: 29, y: 16))
                tip.addLine(to: CGPoint(x: 29, y: 36))
                canvas.fill(tip, with: .color(colors.middle))
                canvas.fill(shape([(14, 58), (17, 36), (31, 36), (34, 58)]), with: .color(colors.dark))
            }
            canvas.fill(Path(roundedRect: CGRect(x: 12, y: 58, width: 24, height: 140), cornerRadius: 3), with: across(barrel, 12, 36))
            canvas.fill(Path(CGRect(x: 12, y: 72, width: 24, height: 5)), with: across(gold, 12, 36))
        }
        .shadow(color: .black.opacity(0.32), radius: 4, y: 5)
    }
}
