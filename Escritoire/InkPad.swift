import HandwritingEngine
import SwiftUI

/// One stroke of the pen and the box it belongs to. In the units of a letter, from the left edge of its box.
nonisolated struct BoxStroke: Equatable {
    var box: Int
    var points: [InkPoint]
}

/// Where the letter boxes lie. As large as the room allows, and a word stays on one row where it can.
nonisolated struct LetterGrid: Equatable {
    let letters: [Character]
    let cells: [CGRect]
    /// The height of a small "x", in points.
    let unit: Double

    private static let gap = 12.0
    /// Room above the writing line, and below it for tails and the name of the letter.
    private static let above = 2.35, below = 1.85, widest = 2.7

    init(_ text: String, in size: CGSize) {
        let words = text.split(separator: " ").map(Array.init)
        let letters = words.flatMap(\.self)
        self.letters = letters
        let longest = words.map(\.count).max() ?? 1
        var best: (rows: [Int], unit: Double, score: Double) = ([letters.count], 1, 0)
        for columns in 1...max(1, min(letters.count, 8)) {
            func add(_ rows: [Int], bonus: Double) {
                let wide = (size.width - Self.gap * Double((rows.max() ?? 1) - 1)) / Double(rows.max() ?? 1)
                let high = (size.height - Self.gap * Double(rows.count - 1)) / Double(rows.count)
                let unit = min(wide / 2.2, high / (Self.above + Self.below), 64)
                // One letter alone on a row looks forgotten.
                let score = unit * bonus * (rows.count > 2 && rows.last == 1 ? 0.6 : 1)
                if score > best.score { best = (rows, unit, score) }
            }
            // All in one go, then with a new row where a word would be broken.
            add(stride(from: 0, to: letters.count, by: columns).map { min(columns, letters.count - $0) }, bonus: words.count == 1 ? 1.35 : 1)
            guard words.count > 1, columns >= longest else { continue }
            var rows: [Int] = []
            for word in words {
                if let last = rows.last, last + word.count <= columns { rows[rows.count - 1] += word.count } else { rows.append(word.count) }
            }
            add(rows, bonus: 1.35)
        }
        let unit = max(1, best.unit)
        self.unit = unit
        let columns = Double(best.rows.max() ?? 1)
        let width = max(1, min(unit * Self.widest, (size.width - Self.gap * (columns - 1)) / columns)), height = unit * (Self.above + Self.below)
        let left = (size.width - columns * width - (columns - 1) * Self.gap) / 2
        let top = (size.height - Double(best.rows.count) * height - Double(best.rows.count - 1) * Self.gap) / 2
        cells = best.rows.enumerated().flatMap { row, count in
            (0..<count).map { CGRect(x: left + Double($0) * (width + Self.gap), y: top + Double(row) * (height + Self.gap), width: width, height: height) }
        }
    }

    /// Where the writing line of a box is, from the top of the pad.
    func line(of box: Int) -> Double { cells[box].minY + Self.above * unit }

    /// The box under a finger, or the nearest one.
    func box(at point: CGPoint) -> Int {
        func distance(_ cell: CGRect) -> Double {
            hypot(max(cell.minX - point.x, point.x - cell.maxX, 0), max(cell.minY - point.y, point.y - cell.maxY, 0))
        }
        return cells.indices.min { distance(cells[$0]) < distance(cells[$1]) } ?? 0
    }

    func toPad(_ point: InkPoint, in box: Int) -> InkPoint {
        InkPoint(x: cells[box].minX + point.x * unit, y: line(of: box) + point.y * unit, t: point.t)
    }

    func fromPad(_ place: CGPoint, time: Double, in box: Int) -> InkPoint {
        InkPoint(x: (place.x - cells[box].minX) / unit, y: (place.y - line(of: box)) / unit, t: time)
    }
}

/// The boxes you write in with a finger or Apple Pencil.
struct InkPad: UIViewRepresentable {
    let text: String
    let strokes: [BoxStroke]
    /// Boxes with a letter from before. A tap empties one.
    var closed: Set<Int> = []
    let add: (BoxStroke) -> Void
    var open: (Int) -> Void = { _ in }

    func makeUIView(context: Context) -> PadView { PadView(text: text) }

    func updateUIView(_ view: PadView, context: Context) {
        (view.onStroke, view.onOpen, view.closed) = (add, open, closed)
        view.show(strokes, for: text)
    }
}

final class PadView: UIView {
    var onStroke: (BoxStroke) -> Void = { _ in }
    var onOpen: (Int) -> Void = { _ in }
    var closed: Set<Int> = []
    private var text: String
    private var finished: [BoxStroke] = []
    private var live: BoxStroke?
    private var pen: UITouch?
    private var startTime: TimeInterval?
    private var grid = LetterGrid("", in: .zero)
    private let finishedInk = CAShapeLayer()
    private let liveInk = CAShapeLayer()

    init(text: String) {
        self.text = text
        super.init(frame: .zero)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        for ink in [finishedInk, liveInk] {
            ink.fillColor = UIColor(InkColor.blueBlack.color).cgColor
            layer.addSublayer(ink)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ strokes: [BoxStroke], for text: String) {
        guard strokes != finished || text != self.text else { return }
        if text != self.text {
            self.text = text
            grid = LetterGrid(text, in: bounds.size)
        }
        finished = strokes
        if strokes.isEmpty { startTime = nil }
        drawFinished()
    }

    /// Strokes are kept in letter units, so they stay on their line when the pad changes size.
    override func layoutSubviews() {
        super.layoutSubviews()
        grid = LetterGrid(text, in: bounds.size)
        drawFinished()
        drawLive()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pen == nil, let touch = touches.first else { return }
        pen = touch
        startTime = startTime ?? touch.timestamp
        // A stroke belongs to the box it starts in, however far it reaches.
        live = BoxStroke(box: grid.box(at: touch.preciseLocation(in: self)), points: [])
        add([touch])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pen, touches.contains(pen) else { return }
        add(event?.coalescedTouches(for: pen) ?? [pen])
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }

    private func add(_ touches: [UITouch]) {
        guard var stroke = live else { return }
        for touch in touches {
            let place = touch.preciseLocation(in: self)
            let inside = CGPoint(x: min(max(place.x, 0), bounds.width), y: min(max(place.y, 0), bounds.height))
            let point = grid.fromPad(inside, time: touch.timestamp - (startTime ?? touch.timestamp), in: stroke.box)
            // Skip the tiny shakes of a resting finger.
            if let last = stroke.points.last, hypot(point.x - last.x, point.y - last.y) * grid.unit < 1 { continue }
            stroke.points.append(point)
        }
        live = stroke
        drawLive()
    }

    private func finish(_ touches: Set<UITouch>) {
        guard let pen, touches.contains(pen) else { return }
        self.pen = nil
        let stroke = live
        live = nil
        guard let stroke, !stroke.points.isEmpty else { return }
        if closed.contains(stroke.box) {
            onOpen(stroke.box)
            // Writing right over the old letter replaces it too.
            let first = stroke.points[0]
            guard stroke.points.contains(where: { hypot($0.x - first.x, $0.y - first.y) * grid.unit > 10 }) else { return drawLive() }
        }
        finished.append(stroke)
        drawFinished()
        drawLive()
        onStroke(stroke)
    }

    private func drawFinished() { draw(finished, in: finishedInk) }
    private func drawLive() { draw(live.map { [$0] } ?? [], in: liveInk) }

    private func draw(_ strokes: [BoxStroke], in layer: CAShapeLayer) {
        let path = CGMutablePath()
        for stroke in strokes where grid.cells.indices.contains(stroke.box) {
            path.addPath(Ink.outline(stroke.points.map { grid.toPad($0, in: stroke.box) }, width: grid.unit * 0.13))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        CATransaction.commit()
    }
}
