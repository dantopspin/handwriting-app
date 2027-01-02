import HandwritingEngine
import SwiftUI
import Synchronization

/// A page's ink, prepared once. While the page is being written, only the stroke under the pen
/// is built for each frame.
nonisolated struct PageDrawing: Sendable {
    let page: Page
    let nib: Nib
    let strokes: [Path]
    /// Many finished strokes joined into one shape, which is much faster to draw.
    private let groups: [(range: Range<Int>, path: Path, ink: InkColor?)]
    /// For each stroke of a word with a color of its own.
    private let inks: [Int: InkColor]
    /// Marks that were not on the page before, so that only they are drawn in front of the reader's eyes.
    private let newLines: [Int]
    private let newHighlights: [Int]
    /// How long the new marks take to draw.
    let markTime: Double
    let boxes: [Page.WordBox]

    /// Tells drawn lines apart. A word can be underlined and crossed out.
    private struct LineEnds: Hashable {
        var from: CGPoint, to: CGPoint

        init(_ line: PlacedStroke) {
            let first = line.points[0], last = line.points[line.points.count - 1]
            (from, to) = (CGPoint(x: first.x, y: first.y), CGPoint(x: last.x, y: last.y))
        }
    }

    init(page: Page, nib: Nib, after old: Page? = nil) {
        self.page = page
        self.nib = nib
        strokes = page.strokes.map { Path(Ink.outline($0.points, width: page.penWidth * $0.weight, nib: nib)) }
        if let old {
            let oldLines = Set(old.strokes.filter { $0.word == PlacedStroke.noWord }.map { LineEnds($0) })
            newLines = page.strokes.indices.filter { index in
                let line = page.strokes[index]
                return line.word == PlacedStroke.noWord && !oldLines.contains(LineEnds(line))
            }
            newHighlights = page.highlights.indices.filter { index in
                !old.highlights.contains { $0.points == page.highlights[index].points && $0.color == page.highlights[index].color }
            }
        } else {
            (newLines, newHighlights) = ([], [])
        }
        markTime = newLines.map { page.strokes[$0].end - page.strokes[$0].start }.reduce(0, +)
            + newHighlights.map { page.highlights[$0].end - page.highlights[$0].start }.reduce(0, +)
        boxes = page.wordBoxes
        let hidden = Set(newLines)
        inks = Dictionary(uniqueKeysWithValues: page.strokes.indices.compactMap { index in page.strokes[index].ink.flatMap(InkColor.init).map { (index, $0) } })
        var groups: [(Range<Int>, Path, InkColor?)] = []
        var start = 0
        while start < strokes.count {
            let ink = inks[start]
            var end = start + 1, path = Path()
            while end < strokes.count, end - start < 40, inks[end] == ink { end += 1 }
            for index in start..<end where !hidden.contains(index) { path.addPath(strokes[index]) }
            groups.append((start..<end, path, ink))
            start = end
        }
        self.groups = groups
    }

    /// The color of its own that a stroke has.
    func ink(of stroke: Int) -> InkColor? { inks[stroke] }

    /// - Parameter old: the page that is on screen now, when only its marks change.
    @concurrent static func make(_ blocks: [Block], hand: Hand, style: PageStyle, marks: [Mark] = [], seed: Int, attempts: [Int: Int],
                                 nib: Nib, after old: Page? = nil) async -> PageDrawing {
        let page = Composer(style: style).compose(blocks, in: hand, marks: marks, seed: UInt64(bitPattern: Int64(seed)), attempts: attempts)
        return PageDrawing(page: page, nib: nib, after: old)
    }

    /// - Parameter time: seconds of writing done, or nil for the finished page.
    /// - Parameter marking: seconds of drawing the new marks done, or nil when they are finished.
    func draw(in canvas: inout GraphicsContext, with shading: GraphicsContext.Shading, time: Double?, marking: Double? = nil) {
        let page = self.page, nib = self.nib
        func own(_ ink: InkColor?) -> GraphicsContext.Shading { ink.map { nib.isGrainy ? PencilLead.shading($0) : .color($0.color) } ?? shading }
        guard let time else {
            for group in groups { canvas.fill(group.path, with: own(group.ink)) }
            var left = marking ?? .infinity
            for index in newLines where left > 0 {
                let line = page.strokes[index]
                canvas.fill(Path(Ink.outline(line.points, width: page.penWidth * line.weight, nib: nib, until: left)), with: shading)
                left -= line.end - line.start
            }
            return
        }
        for group in groups {
            if page.strokes[group.range.upperBound - 1].end <= time {
                canvas.fill(group.path, with: own(group.ink))
                continue
            }
            let shading = own(group.ink)
            for index in group.range {
                let stroke = page.strokes[index]
                if stroke.end <= time {
                    canvas.fill(strokes[index], with: shading)
                } else if stroke.start < time {
                    let part = Ink.outline(stroke.points, width: page.penWidth * stroke.weight, nib: nib, until: time - stroke.start)
                    canvas.fill(Path(part), with: shading)
                }
            }
            return
        }
    }

    /// Highlighter lies under the ink.
    func drawHighlights(in canvas: inout GraphicsContext, time: Double?, marking: Double? = nil) {
        var left = (marking ?? .infinity) - newLines.map { page.strokes[$0].end - page.strokes[$0].start }.reduce(0, +)
        for (index, highlight) in page.highlights.enumerated() {
            var done = time.map { $0 - highlight.start } ?? .infinity
            if newHighlights.contains(index) {
                done = min(done, left)
                left -= highlight.end - highlight.start
            }
            if done > 0 { canvas.fill(Path(highlight.outline(until: done)), with: .color(highlight.color.color)) }
        }
    }
}

/// Ink, and the printed lines of the paper, scaled to the width it is given.
struct PageInk: View {
    let drawing: PageDrawing
    let ink: InkColor
    let paper: Paper
    var time: Double?
    var marking: Double?

    var body: some View {
        ZStack {
            if !drawing.page.highlights.isEmpty {
                Canvas { canvas, area in
                    let scale = area.width / drawing.page.size.width
                    canvas.scaleBy(x: scale, y: scale)
                    drawing.drawHighlights(in: &canvas, time: time, marking: marking)
                }
                // The grain and shade of the paper stay visible through the colour.
                .blendMode(.multiply)
            }
            Canvas { canvas, area in
                let scale = area.width / drawing.page.size.width
                canvas.scaleBy(x: scale, y: scale)
                drawLines(in: &canvas, height: area.height / scale)
                drawing.draw(in: &canvas, with: drawing.nib.isGrainy ? PencilLead.shading(ink) : .color(ink.color), time: time, marking: marking)
            }
        }
    }

    private func drawLines(in canvas: inout GraphicsContext, height: Double) {
        guard paper.ruling != nil else { return }
        let page = drawing.page, sheets = page.papers
        for (number, sheet) in sheets.enumerated() {
            // The last one may go on to the foot of the screen.
            let tall = number == sheets.count - 1 ? max(sheet.height, height - sheet.top) : sheet.height
            var canvas = canvas
            canvas.translateBy(x: 0, y: sheet.top)
            for line in paper.lines(first: page.printedLine(on: sheet), step: page.lineSpacing, height: tall) {
                if line.width == 0 { canvas.fill(line.path, with: .color(line.color)) } else { canvas.stroke(line.path, with: .color(line.color), lineWidth: line.width) }
            }
        }
    }
}

/// Graphite catches only on the high parts of the paper. One small tile for each colour, made once and always the same.
nonisolated enum PencilLead {
    private static let side = 160
    /// How large a grain is, in the units of a page.
    static let grain = 1.5
    static let size = Double(side) * grain

    static func shading(_ ink: InkColor) -> GraphicsContext.Shading {
        guard let tile = tile(for: ink) else { return .color(ink.color) }
        return .tiledImage(Image(decorative: tile, scale: 1), scale: grain)
    }

    /// Any color can be asked for, so they are made when they are needed.
    private static let made = Mutex<[InkColor: CGImage]>([:])

    static func tile(for ink: InkColor) -> CGImage? {
        if let known = made.withLock({ $0[ink] }) { return known }
        guard let new = tile(ink.color, alphas) else { return nil }
        // Somebody moving through the color picker asks for very many.
        made.withLock { if $0.count > 40 { $0 = [:] }; $0[ink] = new }
        return new
    }

    private static let alphas: [Double] = {
        var state: UInt64 = 11
        let noise = (0..<side * side).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 40) / Double(1 << 24)
        }
        return (0..<side * side).map { index in
            let x = index % side, y = index / side
            let near = noise[index] + noise[y * side + (x + 1) % side] + noise[((y + 1) % side) * side + x]
            return min(0.95, max(0.3, 0.3 + near / 3 * 1.0))
        }
    }()

    private static func tile(_ color: Color, _ alphas: [Double]) -> CGImage? {
        let color = color.resolve(in: EnvironmentValues())
        var pixels: [UInt8] = []
        pixels.reserveCapacity(alphas.count * 4)
        for alpha in alphas {
            for part in [Double(color.red), Double(color.green), Double(color.blue), 1] { pixels.append(UInt8(min(1, max(0, part)) * alpha * 255)) }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

nonisolated extension Page {
    /// Printed lines sit just under the writing, and start with the first line of text.
    func printedLine(on sheet: Sheet) -> Double { sheet.first + xHeight * 0.16 }
}

extension PageDrawing {
    /// How many sheets this would fill.
    @concurrent nonisolated static func sheets(for blocks: [Block], hand: Hand, style: PageStyle) async -> Int {
        Composer(style: style).compose(blocks, in: hand).written.count
    }
}

/// A saved page, drawn from its text whenever something about it changes.
struct LetterPreview: View {
    let letter: Letter
    @Environment(HandStore.self) private var hands
    @State private var drawing: PageDrawing?

    private struct Key: Hashable {
        var text: String, parts: Data, hand: HandChoice, handVersion: String, pen: PenKind, paper: String, size: PageSize, writing: WritingSize
        var neatness: Double, seed: Int, attempts: [Int: Int], marks: Data
    }

    var body: some View {
        GeometryReader { area in
            if let drawing {
                PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper)
                    .frame(width: area.size.width,
                           height: max(area.size.height, area.size.width * drawing.page.size.height / drawing.page.size.width))
                    // Only its first sheet.
                    .frame(height: drawing.page.sheets.count > 1 ? min(area.size.height, area.size.width * drawing.page.sheets[0].height / 1000) : area.size.height, alignment: .top)
                    .clipped()
            }
        }
        .clipped()
        .task(id: Key(text: letter.text, parts: letter.partData, hand: letter.hand, handVersion: letter.handVersion, pen: letter.pen, paper: letter.paper.id, size: letter.size, writing: letter.writing, neatness: letter.neatness,
                      seed: letter.seed, attempts: letter.attempts, marks: letter.markData)) {
            let hand = await hands.hand(of: letter)
            let new = await PageDrawing.make(letter.blocks, hand: hand, style: letter.style, marks: letter.marks, seed: letter.seed,
                                             attempts: letter.attempts, nib: letter.pen.nib)
            if !Task.isCancelled { drawing = new }
        }
    }
}

/// A few handwritten words, centred and as large as fits.
struct HandLine: View {
    let text: String
    let hand: HandChoice
    /// The handwriting of a letter. Without it, the newest one.
    var version: String?
    var pen = PenKind.fountain
    let ink: InkColor
    /// Instead of the ink's own colour, where there is no paper under it.
    var color: Color?
    var alignment = HorizontalAlignment.center
    /// A name must never lose a letter. Where this handwriting lacks one, the words are printed.
    var neverSkips = false
    @Environment(HandStore.self) private var hands
    @State private var drawing: PageDrawing?

    var body: some View {
        Canvas { canvas, area in
            guard let drawing, let bounds else { return }
            let scale = min(area.width / bounds.width, area.height / bounds.height)
            canvas.translateBy(x: alignment == .leading ? bounds.width * scale / 2 : area.width / 2, y: area.height / 2)
            canvas.scaleBy(x: scale, y: scale)
            canvas.translateBy(x: -bounds.midX, y: -bounds.midY)
            drawing.draw(in: &canvas, with: .color(color ?? ink.color), time: nil)
        }
        .opacity(isPlain ? 0 : 1)
        .overlay { if isPlain { Text(text).font(.title.weight(.semibold)).foregroundStyle(color ?? ink.color).lineLimit(2).minimumScaleFactor(0.5) } }
        .accessibilityHidden(true)
        .task(id: "\(text) \(hand.rawValue) \(version ?? hands.version(for: hand))") {
            let style = PageStyle(width: 4000, margin: 20, largestXHeight: 30, minimumHeight: 10, neatness: 0.8)
            drawing = await PageDrawing.make([.text(text)], hand: await hands.hand(hand, version: version), style: style, seed: 1, attempts: [:], nib: pen.nib)
        }
    }

    private var isPlain: Bool { neverSkips && drawing?.page.missing.isEmpty == false }

    private var bounds: CGRect? {
        guard let points = drawing?.page.strokes.flatMap(\.points), let first = points.first else { return nil }
        let start = CGRect(x: first.x, y: first.y, width: 0, height: 0)
        return points.reduce(start) { $0.union(CGRect(x: $1.x, y: $1.y, width: 0, height: 0)) }.insetBy(dx: -4, dy: -4)
    }
}
