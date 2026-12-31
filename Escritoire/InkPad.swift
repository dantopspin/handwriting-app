import HandwritingEngine
import SwiftUI

/// Where a row of boxes sits on the pad. One unit is the height of a small "x".
nonisolated struct RowPlacement {
    let row: WritingRow
    let unit: Double
    let origin: CGPoint

    /// Room above and below the writing line, in units.
    static let above = 2.2
    static let below = 1.1

    init(_ row: WritingRow, in size: CGSize) {
        self.row = row
        unit = max(1, min(58, (size.width - 20) / max(row.width, 1), size.height / (Self.above + Self.below + 0.6)))
        let height = (Self.above + Self.below) * unit
        origin = CGPoint(x: (size.width - row.width * unit) / 2, y: (size.height - height) / 2 + Self.above * unit)
    }

    func rect(of box: WritingRow.Box) -> CGRect {
        CGRect(x: origin.x + box.x * unit + 1.5, y: origin.y - Self.above * unit,
               width: box.width * unit - 3, height: (Self.above + Self.below) * unit)
    }

    func toPad(_ point: InkPoint) -> InkPoint {
        InkPoint(x: origin.x + point.x * unit, y: origin.y + point.y * unit, t: point.t)
    }

    func fromPad(_ place: CGPoint, time: Double) -> InkPoint {
        InkPoint(x: (place.x - origin.x) / unit, y: (place.y - origin.y) / unit, t: time)
    }
}

/// Paper you write on with a finger or Apple Pencil.
struct InkPad: UIViewRepresentable {
    let row: WritingRow
    @Binding var strokes: [[InkPoint]]

    func makeUIView(context: Context) -> PadView { PadView(row: row) }

    func updateUIView(_ view: PadView, context: Context) {
        view.onStroke = { strokes.append($0) }
        view.show(strokes, on: row)
    }
}

final class PadView: UIView {
    var onStroke: ([InkPoint]) -> Void = { _ in }
    private var row: WritingRow
    private var finished: [[InkPoint]] = []
    private var live: [InkPoint] = []
    private var pen: UITouch?
    private var startTime: TimeInterval?
    private let finishedInk = CAShapeLayer()
    private let liveInk = CAShapeLayer()

    init(row: WritingRow) {
        self.row = row
        super.init(frame: .zero)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        for ink in [finishedInk, liveInk] {
            ink.fillColor = UIColor(InkColor.blueBlack.color).cgColor
            layer.addSublayer(ink)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private var placement: RowPlacement { RowPlacement(row, in: bounds.size) }

    func show(_ strokes: [[InkPoint]], on row: WritingRow) {
        guard strokes != finished || row != self.row else { return }
        self.row = row
        finished = strokes
        if strokes.isEmpty { startTime = nil }
        drawFinished()
    }

    /// Strokes are kept in letter units, so they stay on their line when the pad changes size.
    override func layoutSubviews() {
        super.layoutSubviews()
        drawFinished()
        drawLive()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pen == nil, let touch = touches.first else { return }
        pen = touch
        startTime = startTime ?? touch.timestamp
        add([touch])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pen, touches.contains(pen) else { return }
        add(event?.coalescedTouches(for: pen) ?? [pen])
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }

    private func add(_ touches: [UITouch]) {
        let placement = placement
        for touch in touches {
            let place = touch.preciseLocation(in: self)
            let inside = CGPoint(x: min(max(place.x, 0), bounds.width), y: min(max(place.y, 0), bounds.height))
            let point = placement.fromPad(inside, time: touch.timestamp - (startTime ?? touch.timestamp))
            // Skip the tiny shakes of a resting finger.
            if let last = live.last, hypot(point.x - last.x, point.y - last.y) * placement.unit < 1 { continue }
            live.append(point)
        }
        drawLive()
    }

    private func finish(_ touches: Set<UITouch>) {
        guard let pen, touches.contains(pen) else { return }
        self.pen = nil
        let stroke = live
        live = []
        guard !stroke.isEmpty else { return }
        finished.append(stroke)
        drawFinished()
        drawLive()
        onStroke(stroke)
    }

    private func drawFinished() { draw(finished, in: finishedInk) }
    private func drawLive() { draw(live.isEmpty ? [] : [live], in: liveInk) }

    private func draw(_ strokes: [[InkPoint]], in layer: CAShapeLayer) {
        let placement = placement
        let path = CGMutablePath()
        for stroke in strokes {
            path.addPath(Ink.outline(stroke.map(placement.toPad), width: placement.unit * 0.12))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        CATransaction.commit()
    }
}
