import HandwritingEngine
import SwiftUI

/// A postage stamp for each way to have Pro: a day in the hills, a night with its moon, an evergreen tree.
struct Stamp: View {
    let plan: ProStore.Plan
    let width: Double

    /// Drawn on a sheet 99 wide and 121 high.
    static let ratio = 121.0 / 99

    var body: some View {
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 99, y: size.width / 99)
            let sheet = CGRect(x: 0, y: 0, width: 99, height: 121), picture = sheet.insetBy(dx: 9, dy: 9)
            canvas.fill(Path(sheet), with: .color(Color(hex: 0xFFFDF6)))
            canvas.drawLayer { layer in
                layer.clip(to: Path(picture))
                switch plan {
                case .year: day(&layer)
                case .month: night(&layer)
                case .good: tree(&layer)
                }
            }
            let words = canvas.resolve(Text(plan.stamp).font(.system(size: 10.5, weight: .bold)).kerning(0.9).foregroundStyle(.white))
            // A longer word in another language gets smaller instead of being cut.
            let wide = words.measure(in: CGSize(width: 400, height: 40)).width, fit = min(1, 74 / max(wide, 1))
            canvas.drawLayer { layer in
                layer.translateBy(x: 49.5, y: 103)
                layer.scaleBy(x: fit, y: fit)
                layer.draw(words, at: .zero)
            }
            // The holes along the edges.
            canvas.blendMode = .destinationOut
            var holes = Path()
            func hole(_ x: Double, _ y: Double) { holes.addEllipse(in: CGRect(x: x - 3.4, y: y - 3.4, width: 6.8, height: 6.8)) }
            for x in stride(from: 5.5, through: 99, by: 11) { hole(x, 0); hole(x, 121) }
            for y in stride(from: 5.5, through: 121, by: 11) { hole(0, y); hole(99, y) }
            canvas.fill(holes, with: .color(.black))
        }
        .frame(width: width, height: width * Self.ratio)
        .compositingGroup()
        .shadow(color: .black.opacity(0.32), radius: 1.5, y: 1)
        .accessibilityHidden(true)
    }

    private func sky(_ canvas: inout GraphicsContext, _ top: UInt32, _ bottom: UInt32) {
        canvas.fill(Path(CGRect(x: 0, y: 0, width: 99, height: 121)),
                    with: .linearGradient(Gradient(colors: [Color(hex: top), Color(hex: bottom)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 121)))
    }

    private func ground(_ canvas: inout GraphicsContext, _ color: UInt32, from start: Double, _ bends: [(CGPoint, CGPoint)]) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: start))
        for (end, bend) in bends { path.addQuadCurve(to: end, control: bend) }
        path.addLine(to: CGPoint(x: 99, y: 130))
        path.addLine(to: CGPoint(x: 0, y: 130))
        canvas.fill(path, with: .color(Color(hex: color)))
    }

    private func day(_ canvas: inout GraphicsContext) {
        sky(&canvas, 0x8FC1EE, 0xDCEBF4)
        canvas.fill(Path(ellipseIn: CGRect(x: 49, y: 27, width: 22, height: 22)), with: .color(Color(hex: 0xF6D46B)))
        ground(&canvas, 0x5B9A6B, from: 74, [(CGPoint(x: 52, y: 66), CGPoint(x: 24, y: 50)), (CGPoint(x: 99, y: 56), CGPoint(x: 80, y: 82))])
        ground(&canvas, 0x37784F, from: 88, [(CGPoint(x: 62, y: 82), CGPoint(x: 34, y: 66)), (CGPoint(x: 99, y: 78), CGPoint(x: 90, y: 98))])
        ground(&canvas, 0x1F5A41, from: 97, [(CGPoint(x: 99, y: 94), CGPoint(x: 30, y: 84))])
    }

    private func night(_ canvas: inout GraphicsContext) {
        sky(&canvas, 0x1C2C5C, 0x4A4F8C)
        for (x, y, size) in [(27.0, 32.0, 1.6), (34, 64, 1.3), (80, 28, 1.5), (22, 50, 1), (78, 66, 1.1)] {
            canvas.fill(Path(ellipseIn: CGRect(x: x - size, y: y - size, width: 2 * size, height: 2 * size)), with: .color(.white))
        }
        let moon = Path(ellipseIn: CGRect(x: 34, y: 27, width: 36, height: 36)).subtracting(Path(ellipseIn: CGRect(x: 44, y: 20, width: 33, height: 33)))
        canvas.fill(moon, with: .color(Color(hex: 0xF7E7B4)))
        for (top, color) in [(84.0, 0x2C3B78 as UInt32), (94, 0x16234D)] {
            ground(&canvas, color, from: top, (0..<4).map { (CGPoint(x: Double($0 + 1) * 25, y: top), CGPoint(x: Double($0) * 25 + 12, y: top + ($0.isMultiple(of: 2) ? -5 : 5))) })
        }
    }

    private func tree(_ canvas: inout GraphicsContext) {
        sky(&canvas, 0xF3C9A5, 0xF7E6CF)
        ground(&canvas, 0x8A3B34, from: 92, [(CGPoint(x: 99, y: 92), CGPoint(x: 50, y: 78))])
        canvas.fill(Path(CGRect(x: 47, y: 82, width: 5, height: 10)), with: .color(Color(hex: 0x5B3A26)))
        let points: [(Double, Double)] = [(49.5, 20), (66, 45), (58.5, 45), (72, 65), (61.5, 65), (77, 85), (22, 85), (37.5, 65), (27, 65), (40.5, 45), (33, 45)]
        canvas.fill(Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }); $0.closeSubpath() }, with: .color(Color(hex: 0x1F5A41)))
    }
}

/// The front of an envelope: a name, a stamp, and a postmark that arrives after it.
struct EnvelopeFront: View {
    let name: String
    let letter: Letter
    let plan: ProStore.Plan
    let width: Double
    @State private var hasStamp = false
    @State private var hasMark = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stamp = width * 0.25
        RoundedRectangle(cornerRadius: 6)
            .fill(Material3D.gradient(Color(hex: 0xFBF7EC), Color(hex: 0xEFE6D2)))
            .overlay { Material3D.grain.resizable(resizingMode: .tile).clipShape(.rect(cornerRadius: 6)) }
            .overlay(alignment: .bottomLeading) {
                HandLine(text: Hand.penText(name), hand: letter.hand, version: letter.handVersion, pen: letter.pen, slant: letter.fit.slant, ink: letter.ink, neverSkips: true)
                    .frame(width: width * 0.62, height: width * 0.16)
                    .padding(.leading, width * 0.13)
                    .padding(.bottom, width * 0.14)
            }
            .overlay(alignment: .topTrailing) {
                Stamp(plan: plan, width: stamp)
                    .rotationEffect(.degrees(3))
                    .scaleEffect(hasStamp ? 1 : 1.7)
                    .opacity(hasStamp ? 1 : 0)
                    .padding(width * 0.045)
            }
            .overlay(alignment: .topTrailing) {
                Postmark()
                    .frame(width: width * 0.5, height: width * 0.27)
                    .blendMode(.multiply)
                    .opacity(hasMark ? 1 : 0)
                    .scaleEffect(hasMark ? 1 : 1.15)
                    .padding(.top, width * 0.03)
                    .padding(.trailing, width * 0.03)
            }
            .frame(width: width, height: width * 0.667)
            .compositingGroup()
            .shadow(color: .black.opacity(0.3), radius: 16, y: 12)
            .environment(\.colorScheme, .light)
            .sensoryFeedback(.impact(weight: .medium), trigger: hasStamp)
            .sensoryFeedback(.impact(weight: .heavy), trigger: hasMark)
            .task {
                guard !reduceMotion else { hasStamp = true; hasMark = true; return }
                // First the envelope has to finish turning over.
                try? await Task.sleep(for: .seconds(0.75))
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { hasStamp = true }
                try? await Task.sleep(for: .seconds(0.5))
                withAnimation(.easeOut(duration: 0.12)) { hasMark = true }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("An envelope for \(name), with your stamp on it")
    }
}

/// Today's date in a ring, with waves that run over the stamp.
private struct Postmark: View {
    var body: some View {
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 190, y: size.width / 190)
            canvas.translateBy(x: 0, y: 8)
            canvas.rotate(by: .degrees(-5))
            let ink = Color(hex: 0x1B2A52).opacity(0.72)
            for radius in [34.0, 24] { canvas.stroke(Path(ellipseIn: CGRect(x: 40 - radius, y: 46 - radius, width: 2 * radius, height: 2 * radius)), with: .color(ink), lineWidth: 2) }
            for row in 0..<4 {
                let y = 28 + Double(row) * 13
                // The waves begin where the ring ends.
                let start = 40 + (34 * 34 - (y - 46) * (y - 46)).squareRoot() + 5
                let wave = Path { path in
                    path.move(to: CGPoint(x: start, y: y + 4 * sin(start / 8)))
                    for x in stride(from: start, through: 184, by: 2) { path.addLine(to: CGPoint(x: x, y: y + 4 * sin(x / 8))) }
                }
                canvas.stroke(wave, with: .color(ink), lineWidth: 2)
            }
            let day = Date.now.formatted(.dateTime.day().month(.abbreviated)).uppercased(), year = Date.now.formatted(.dateTime.year())
            for (text, y) in [(day, 40.5), (year, 52.5)] {
                let words = canvas.resolve(Text(verbatim: text).font(.system(size: 11, weight: .bold)).foregroundStyle(ink))
                let fit = min(1, 40 / max(words.measure(in: CGSize(width: 200, height: 40)).width, 1))
                canvas.drawLayer { layer in
                    layer.translateBy(x: 40, y: y)
                    layer.scaleBy(x: fit, y: fit)
                    layer.draw(words, at: .zero)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Turns something over, like an envelope in the hand.
struct TurnOver: ViewModifier {
    let angle: Double

    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.4).opacity(abs(angle) > 89 ? 0 : 1)
    }

    /// One side goes before the other one comes.
    static let transition = AnyTransition.asymmetric(
        insertion: .modifier(active: TurnOver(angle: -90), identity: TurnOver(angle: 0)).animation(.easeOut(duration: 0.3).delay(0.3)),
        removal: .modifier(active: TurnOver(angle: 90), identity: TurnOver(angle: 0)).animation(.easeIn(duration: 0.3))
    )
}
