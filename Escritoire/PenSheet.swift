import SwiftUI

/// Pens lying in their tray, the inks, and how neat and how large the writing is.
struct PenSheet: View {
    @Bindable var letter: Letter
    /// How many sheets the page has now, once it is written.
    let sheets: Int?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isWidePanel) private var isWide
    /// The ink to go back to after trying the pencil.
    @State private var inkBefore: InkColor?

    var body: some View {
        ScrollView {
            (isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: Brand.Space.section)) : AnyLayout(VStackLayout(spacing: Brand.Space.inset))) {
                VStack(spacing: Brand.Space.inset) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.pair, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : PenKind.allCases.count),
                              spacing: Brand.Space.inset) {
                        ForEach(PenKind.allCases) { pen in penButton(pen) }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: Brand.Space.pair) {
                        ForEach(letter.pen.inks) { ink in InkDot(ink: ink, isOn: letter.ink == ink) { letter.ink = ink } }
                        AnyInkDot(ink: letter.ink) { letter.ink = $0 }
                    }
                }
                VStack(spacing: isWide ? Brand.Space.group : Brand.Space.inset) {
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
                    VStack(spacing: Brand.Space.pair) {
                        SideBySide {
                            Text("Writing size").brandType(.name).foregroundStyle(Brand.Colors.text)
                            if let sheets { Text("^[\(sheets) sheet](inflect: true)").foregroundStyle(Brand.Colors.textQuiet) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Picker("Writing size", selection: $letter.writing) {
                            ForEach(WritingSize.allCases) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                    }
                }
            }
            .padding(.horizontal, Brand.Space.inset)
            .padding(.top, Brand.Space.pair)
            .padding(.bottom, Brand.Space.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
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

    /// A pencil starts grey, and the other pens have no grey.
    private func choose(_ pen: PenKind) {
        guard pen != letter.pen else { return }
        if pen == .pencil {
            inkBefore = letter.ink
            letter.ink = .graphite
        } else if !letter.ink.isOwn, !pen.inks.contains(letter.ink) {
            letter.ink = inkBefore ?? letter.occasion.ink
        }
        letter.pen = pen
    }

    private func penButton(_ pen: PenKind) -> some View {
        let isOn = letter.pen == pen
        return Button {
            withAnimation(.snappy) { choose(pen) }
        } label: {
            VStack(spacing: Brand.Space.pair) {
                Color.clear
                    .frame(height: 116)
                    .overlay(alignment: .top) {
                        PenDrawing(kind: pen).frame(width: 48, height: 190).offset(y: isOn ? -6 : 16)
                    }
                    // The pen goes down into the shade of its tray.
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    .well(radius: Brand.Radius.tile)
                    .overlay { if isOn { RoundedRectangle(cornerRadius: Brand.Radius.tile).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                Text(pen.name)
                    .font(.system(.footnote, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
        case .pencil: (Color(red: 0.663, green: 0.467, blue: 0.165), Color(red: 0.867, green: 0.635, blue: 0.235), Color(red: 0.965, green: 0.824, blue: 0.486))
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
            case .pencil:
                canvas.fill(shape([(12, 62), (21.5, 22), (26.5, 22), (36, 62)]), with: .color(Color(red: 0.918, green: 0.816, blue: 0.643)))
                canvas.fill(shape([(21.5, 22), (24, 11), (26.5, 22)]), with: .color(Color(red: 0.227, green: 0.231, blue: 0.251)))
                // The paint ends in waves where the wood was sharpened.
                var paint = Path()
                paint.move(to: CGPoint(x: 12, y: 200))
                paint.addLine(to: CGPoint(x: 12, y: 60))
                for left in stride(from: 12.0, to: 36, by: 6) { paint.addQuadCurve(to: CGPoint(x: left + 6, y: 60), control: CGPoint(x: left + 3, y: 54)) }
                paint.addLine(to: CGPoint(x: 36, y: 200))
                canvas.fill(paint, with: across(barrel, 12, 36))
                for x in [19.0, 29] {
                    canvas.stroke(Path { $0.move(to: CGPoint(x: x, y: 60)); $0.addLine(to: CGPoint(x: x, y: 200)) }, with: .color(colors.dark.opacity(0.5)), lineWidth: 1)
                }
                return
            }
            canvas.fill(Path(roundedRect: CGRect(x: 12, y: 58, width: 24, height: 140), cornerRadius: 3), with: across(barrel, 12, 36))
            canvas.fill(Path(CGRect(x: 12, y: 72, width: 24, height: 5)), with: across(gold, 12, 36))
        }
        .shadow(color: .black.opacity(0.32), radius: 4, y: 5)
    }
}
