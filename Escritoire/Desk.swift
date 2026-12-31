import HandwritingEngine
import SwiftUI

/// Page and panel titles are set in the serif of the app.
enum BarTitles {
    static func setUp() {
        func font(_ style: UIFont.TextStyle) -> UIFont {
            let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).fontDescriptor
            let serif = (base.withDesign(.serif) ?? base).addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]])
            return UIFont(descriptor: serif, size: 0)
        }
        UINavigationBar.appearance().titleTextAttributes = [.font: font(.title3)]
    }
}

extension View {
    /// The wooden desk that pages lie on.
    func deskBackground() -> some View {
        background {
            Color.clear
                .overlay { Image(.desk).resizable().scaledToFill() }
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

/// Closes a panel or the keyboard. Always at the end of the top bar.
struct DoneItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) { Text("Done").barButton() }
        }
    }
}

/// Leaves without choosing anything. Always at the start of the top bar.
struct CancelItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: action) { Text("Cancel").barButton() }
        }
    }
}

private extension Text {
    func barButton() -> some View {
        font(.system(.body, design: .serif, weight: .semibold)).foregroundStyle(Brand.Colors.action)
    }
}

/// The page stays in sight above a panel, and can be touched.
enum Panel {
    static let height = 490.0

    /// Lower on a small iPhone, so that some of the page is always in sight.
    struct Long: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { min(Panel.height, context.maxDetentValue * 0.65) }
    }

    /// For a panel with little in it.
    struct Short: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { min(430, context.maxDetentValue * 0.65) }
    }
}

extension View {
    /// The same frame for every panel over a page: a title in the middle and Done.
    func panel(_ title: LocalizedStringKey, detent: PresentationDetent = .custom(Panel.Long.self), close: @escaping () -> Void) -> some View {
        NavigationStack {
            self
                .background(Brand.Colors.ground)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { DoneItem(action: close) }
        }
        .presentationDetents([detent, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: detent))
        // A drag moves the list. The bar on top makes the panel taller.
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.Colors.ground)
    }
}

/// A round button lying on the desk.
struct DeskButton: View {
    let name: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Brand.Colors.text)
                .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                .background { Circle().fill(Brand.Colors.surface).brandDepth(.control) }
                .contentShape(.circle)
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel(name)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: symbol) }
    }
}

/// A fountain pen lying on the desk, seen from above.
struct DeskPen: View {
    let width: Double

    var body: some View {
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 32, y: size.width / 32)
            canvas.translateBy(x: -8, y: -4)
            func across(_ colors: [(UInt32, Double)], _ left: Double, _ right: Double) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: colors.map { .init(color: Color(hex: $0.0), location: $0.1) }),
                                startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: right, y: 0))
            }
            let gold: [(UInt32, Double)] = [(0x8D7234, 0), (0xF2DFA6, 0.35), (0x94763A, 1)]
            var nib = Path()
            nib.move(to: CGPoint(x: 24, y: 8))
            nib.addCurve(to: CGPoint(x: 33, y: 44), control1: CGPoint(x: 32, y: 22), control2: CGPoint(x: 35, y: 34))
            nib.addLine(to: CGPoint(x: 30, y: 58))
            nib.addLine(to: CGPoint(x: 18, y: 58))
            nib.addLine(to: CGPoint(x: 15, y: 44))
            nib.addCurve(to: CGPoint(x: 24, y: 8), control1: CGPoint(x: 13, y: 34), control2: CGPoint(x: 16, y: 22))
            canvas.fill(nib, with: across(gold, 13, 35))
            canvas.stroke(Path { $0.move(to: CGPoint(x: 24, y: 9)); $0.addLine(to: CGPoint(x: 24, y: 34)) }, with: .color(Color(hex: 0x3B2F12)), lineWidth: 1.4)
            canvas.fill(Path(ellipseIn: CGRect(x: 21.6, y: 33.6, width: 4.8, height: 4.8)), with: .color(Color(hex: 0x3B2F12)))
            canvas.fill(Path(roundedRect: CGRect(x: 12, y: 58, width: 24, height: 232), cornerRadius: 6),
                        with: across([(0x0E2047, 0), (0x6F93DC, 0.32), (0x1F3F7F, 0.55), (0x0E2047, 1)], 12, 36))
            canvas.fill(Path(CGRect(x: 12, y: 72, width: 24, height: 5)), with: across(gold, 12, 36))
            canvas.fill(Path(CGRect(x: 12, y: 176, width: 24, height: 7)), with: across(gold, 12, 36))
        }
        .frame(width: width, height: width * 9.2)
        .shadow(color: Color(hex: 0x140E06).opacity(0.42), radius: 3, x: 4, y: 6)
        .accessibilityHidden(true)
    }
}

/// An open envelope seen from the back, with the first words of a letter in it.
struct Envelope: View {
    let occasion: Occasion
    let width: Double

    static func height(width: Double) -> Double { width * 1.18 }

    var body: some View {
        let flap = width * 0.52, height = Self.height(width: width)
        ZStack(alignment: .top) {
            Canvas { canvas, _ in back(&canvas, flap: flap, height: height) }
            PaperSheet(paper: occasion.paper.plain, radius: 2)
                .overlay {
                    HandLine(text: occasion.sample, hand: occasion.hand, pen: occasion.pen, ink: occasion.ink)
                        .padding(.horizontal, width * 0.07)
                        .frame(height: width * 0.22)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, width * 0.1)
                }
                .frame(width: width * 0.88, height: width * 0.72)
                .padding(.top, width * 0.23)
            Canvas { canvas, _ in front(&canvas, flap: flap, height: height) }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private static let light = Color(hex: 0xFBF7EC), shade = Color(hex: 0xEFE6D2)

    private func shape(_ points: [(Double, Double)]) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
    }

    private func back(_ canvas: inout GraphicsContext, flap: Double, height: Double) {
        let body = height - flap
        var outline = Path()
        outline.move(to: CGPoint(x: 0, y: flap))
        outline.addLine(to: CGPoint(x: width * 0.46, y: flap * 0.05))
        outline.addQuadCurve(to: CGPoint(x: width * 0.54, y: flap * 0.05), control: CGPoint(x: width / 2, y: -flap * 0.03))
        outline.addLine(to: CGPoint(x: width, y: flap))
        outline.addLine(to: CGPoint(x: width, y: height))
        outline.addLine(to: CGPoint(x: 0, y: height))
        outline.closeSubpath()
        canvas.fill(outline, with: .linearGradient(Gradient(colors: [Self.shade, Self.light]), startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
        let lining = shape([(width * 0.05, flap), (width / 2, flap * 0.12), (width * 0.95, flap), (width * 0.95, flap + body * 0.6), (width * 0.05, flap + body * 0.6)])
        canvas.drawLayer { layer in
            layer.clip(to: lining)
            occasion.lining.draw(in: &layer, size: CGSize(width: width, height: height))
        }
        canvas.fill(shape([(0, flap), (width, flap), (width, flap + body * 0.5), (0, flap + body * 0.5)]), with: .color(.black.opacity(0.13)))
    }

    private func front(_ canvas: inout GraphicsContext, flap: Double, height: Double) {
        let body = height - flap, middle = (width / 2, flap + body * 0.56)
        canvas.fill(shape([(0, flap), middle, (0, height)]), with: .color(Self.shade))
        canvas.fill(shape([(width, flap), middle, (width, height)]), with: .color(Self.shade))
        canvas.stroke(Path { $0.addLines([CGPoint(x: 0, y: flap), CGPoint(x: middle.0, y: middle.1), CGPoint(x: width, y: flap)]) },
                      with: .color(.white.opacity(0.7)), lineWidth: 1)
        var bottom = Path()
        bottom.move(to: CGPoint(x: 0, y: height))
        bottom.addLine(to: CGPoint(x: width * 0.45, y: flap + body * 0.47))
        bottom.addQuadCurve(to: CGPoint(x: width * 0.55, y: flap + body * 0.47), control: CGPoint(x: width / 2, y: flap + body * 0.41))
        bottom.addLine(to: CGPoint(x: width, y: height))
        bottom.closeSubpath()
        canvas.addFilter(.shadow(color: Color(hex: 0x3C280A).opacity(0.35), radius: width * 0.012, y: -width * 0.006))
        canvas.fill(bottom, with: .linearGradient(Gradient(colors: [Self.light, Self.shade]), startPoint: CGPoint(x: 0, y: flap), endPoint: CGPoint(x: 0, y: height)))
    }
}

/// The printed paper inside an envelope.
private struct Lining {
    /// Lines a step apart, starting a little further along.
    struct Line { var color: Color, width: Double, start = 0.0, isFlat = false }
    var ground: Color
    var step: Double
    var lines: [Line] = []
    var dots: Color?
    var isSlanted = false

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))
        if isSlanted { canvas.rotate(by: .degrees(45)) }
        let reach = (size.width + size.height) * 1.2
        for line in lines {
            var path = Path()
            for place in stride(from: -reach + line.start, through: reach, by: step) {
                path.move(to: line.isFlat ? CGPoint(x: -reach, y: place) : CGPoint(x: place, y: -reach))
                path.addLine(to: line.isFlat ? CGPoint(x: reach, y: place) : CGPoint(x: place, y: reach))
            }
            canvas.stroke(path, with: .color(line.color), lineWidth: line.width)
        }
        if let dots {
            for (row, y) in stride(from: 0, through: size.height, by: step / 2).enumerated() {
                for x in stride(from: row.isMultiple(of: 2) ? 0 : step / 2, through: size.width, by: step) {
                    canvas.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(dots))
                }
            }
        }
    }
}

private extension Occasion {
    var lining: Lining {
        switch self {
        case .thankYou: Lining(ground: Color(hex: 0x1B2F5C), step: 14, lines: [.init(color: Color(hex: 0xC6A862), width: 2.4), .init(color: Color(hex: 0xF4EEDD), width: 1, start: 7)], isSlanted: true)
        case .birthday: Lining(ground: Color(hex: 0xF0C75E), step: 10, dots: Color(hex: 0xFFFDF4))
        case .holidays: Lining(ground: Color(hex: 0x1F3D30), step: 14, lines: [.init(color: Color(hex: 0x8E2A35), width: 4), .init(color: Color(hex: 0xE7D9B4), width: 1, start: 7)], isSlanted: true)
        case .love: Lining(ground: Brand.Inks.claret, step: 9, lines: [.init(color: Color(hex: 0xE9B9BE), width: 3)], isSlanted: true)
        case .everyday: Lining(ground: Color(hex: 0xEAF0FB), step: 10, lines: [.init(color: Color(hex: 0x3D62D0).opacity(0.75), width: 4), .init(color: Color(hex: 0x3D62D0).opacity(0.45), width: 4, isFlat: true)])
        case .wedding: Lining(ground: Color(hex: 0xF3E7C6), step: 10, dots: Color(hex: 0xA8853C))
        case .condolence: Lining(ground: Color(hex: 0x5F646D), step: 6, lines: [.init(color: Color(hex: 0x7E848E), width: 1)])
        case .study: Lining(ground: Color(hex: 0x1F3D30), step: 9, lines: [.init(color: Color(hex: 0x7FA58F), width: 1), .init(color: Color(hex: 0x7FA58F), width: 1, isFlat: true)])
        }
    }
}

/// The ruled lines that a page title stands on, as on writing paper.
struct TitleRules: View {
    /// From the line the letters stand on up to the top of a small letter.
    @ScaledMetric(relativeTo: .largeTitle) private var small = 19.0

    var body: some View {
        Canvas { canvas, size in
            func line(_ y: Double) -> Path { Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) } }
            canvas.stroke(line(size.height - 0.5), with: .color(Brand.Colors.onDesk.opacity(0.34)), lineWidth: 1)
            canvas.stroke(line(size.height - small), with: .color(Brand.Colors.onDesk.opacity(0.3)), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        }
        .frame(height: small + 2)
        .accessibilityHidden(true)
    }
}
