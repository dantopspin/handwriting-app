import HandwritingEngine
import SwiftUI

/// A page's ink, prepared once. While the page is being written, only the stroke under the pen
/// is built for each frame.
nonisolated struct PageDrawing: Sendable {
    let page: Page
    let nib: Nib
    let strokes: [Path]
    /// Many finished strokes joined into one shape, which is much faster to draw.
    private let groups: [(range: Range<Int>, path: Path)]
    /// Marks that were not on the page before, so that only they are drawn in front of the reader's eyes.
    private let newLines: [Int]
    private let newHighlights: [Int]
    /// How long the new marks take to draw.
    let markTime: Double
    let boxes: [Page.WordBox]

    init(page: Page, nib: Nib, after old: Page? = nil) {
        self.page = page
        self.nib = nib
        strokes = page.strokes.map { Path(Ink.outline($0.points, width: page.penWidth * $0.weight, nib: nib)) }
        if let old {
            let oldLines = Set(old.strokes.filter { $0.word == PlacedStroke.noWord }.map { $0.points[0].x + 10_000 * Double($0.row) + $0.points.last!.x / 10_000 })
            newLines = page.strokes.indices.filter { index in
                let line = page.strokes[index]
                return line.word == PlacedStroke.noWord && !oldLines.contains(line.points[0].x + 10_000 * Double(line.row) + line.points.last!.x / 10_000)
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
        var groups: [(Range<Int>, Path)] = []
        for start in stride(from: 0, to: strokes.count, by: 40) {
            let range = start..<min(start + 40, strokes.count)
            var path = Path()
            for index in range where !hidden.contains(index) { path.addPath(strokes[index]) }
            groups.append((range, path))
        }
        self.groups = groups
    }

    /// - Parameter old: the page that is on screen now, when only its marks change.
    @concurrent static func make(_ blocks: [Block], hand: Hand, style: PageStyle, marks: [Mark] = [], seed: Int, attempts: [Int: Int],
                                 nib: Nib, after old: Page? = nil) async -> PageDrawing {
        let page = Composer(style: style).compose(blocks, in: hand, marks: marks, seed: UInt64(bitPattern: Int64(seed)), attempts: attempts)
        return PageDrawing(page: page, nib: nib, after: old)
    }

    /// - Parameter time: seconds of writing done, or nil for the finished page.
    /// - Parameter marking: seconds of drawing the new marks done, or nil when they are finished.
    func draw(in canvas: inout GraphicsContext, color: Color, time: Double?, marking: Double? = nil) {
        guard let time else {
            for group in groups { canvas.fill(group.path, with: .color(color)) }
            var left = marking ?? .infinity
            for index in newLines where left > 0 {
                let line = page.strokes[index]
                canvas.fill(Path(Ink.outline(line.points, width: page.penWidth * line.weight, nib: nib, until: left)), with: .color(color))
                left -= line.end - line.start
            }
            return
        }
        for group in groups {
            if page.strokes[group.range.upperBound - 1].end <= time {
                canvas.fill(group.path, with: .color(color))
                continue
            }
            for index in group.range {
                let stroke = page.strokes[index]
                if stroke.end <= time {
                    canvas.fill(strokes[index], with: .color(color))
                } else if stroke.start < time {
                    let part = Ink.outline(stroke.points, width: page.penWidth * stroke.weight, nib: nib, until: time - stroke.start)
                    canvas.fill(Path(part), with: .color(color))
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
                drawing.draw(in: &canvas, color: ink.color, time: time, marking: marking)
            }
        }
    }

    private func drawLines(in canvas: inout GraphicsContext, height: Double) {
        guard let first = drawing.page.firstPrintedLine else { return }
        for line in paper.lines(first: first, step: drawing.page.lineSpacing, height: height) {
            if line.width == 0 { canvas.fill(line.path, with: .color(line.color)) } else { canvas.stroke(line.path, with: .color(line.color), lineWidth: line.width) }
        }
    }
}

nonisolated extension Page {
    /// Printed lines sit just under the writing, and start with the first line of text.
    var firstPrintedLine: Double? { baselines.first.map { $0 + xHeight * 0.16 } }
}

/// A saved page, drawn from its text whenever something about it changes.
struct LetterPreview: View {
    let letter: Letter
    @Environment(HandStore.self) private var hands
    @State private var drawing: PageDrawing?

    private struct Key: Hashable {
        var text: String, parts: Data, hand: HandChoice, pen: PenKind, paper: String
        var neatness: Double, seed: Int, attempts: [Int: Int], marks: Data, revision: Int
    }

    var body: some View {
        GeometryReader { area in
            if let drawing {
                PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper)
                    .frame(width: area.size.width,
                           height: max(area.size.height, area.size.width * drawing.page.size.height / drawing.page.size.width))
            }
        }
        .clipped()
        .task(id: Key(text: letter.text, parts: letter.partData, hand: letter.hand, pen: letter.pen, paper: letter.paper.id, neatness: letter.neatness,
                      seed: letter.seed, attempts: letter.attempts, marks: letter.markData, revision: letter.hand == .mine ? hands.revision : 0)) {
            let hand = await hands.hand(letter.hand)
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
    var pen = PenKind.fountain
    let ink: InkColor
    /// Instead of the ink's own colour, where there is no paper under it.
    var color: Color?
    var alignment = HorizontalAlignment.center
    @Environment(HandStore.self) private var hands
    @State private var drawing: PageDrawing?

    var body: some View {
        Canvas { canvas, area in
            guard let drawing, let bounds else { return }
            let scale = min(area.width / bounds.width, area.height / bounds.height)
            canvas.translateBy(x: alignment == .leading ? bounds.width * scale / 2 : area.width / 2, y: area.height / 2)
            canvas.scaleBy(x: scale, y: scale)
            canvas.translateBy(x: -bounds.midX, y: -bounds.midY)
            drawing.draw(in: &canvas, color: color ?? ink.color, time: nil)
        }
        .accessibilityHidden(true)
        .task(id: "\(text) \(hand.rawValue) \(hand == .mine ? hands.revision : 0)") {
            let style = PageStyle(width: 4000, margin: 20, largestXHeight: 30, minimumHeight: 10, neatness: 0.8)
            drawing = await PageDrawing.make([.text(text)], hand: await hands.hand(hand), style: style, seed: 1, attempts: [:], nib: pen.nib)
        }
    }

    private var bounds: CGRect? {
        guard let points = drawing?.page.strokes.flatMap(\.points), let first = points.first else { return nil }
        let start = CGRect(x: first.x, y: first.y, width: 0, height: 0)
        return points.reduce(start) { $0.union(CGRect(x: $1.x, y: $1.y, width: 0, height: 0)) }.insetBy(dx: -4, dy: -4)
    }
}
