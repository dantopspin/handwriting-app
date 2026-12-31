import HandwritingEngine
import SwiftUI

/// The guide lines of the pad, as parts of its height. One unit of a letter is the space
/// between them.
nonisolated enum PadGuide {
    static let xHeightLine = 0.36
    static let baseline = 0.66

    static func glyph(from strokes: [[InkPoint]], height: Double) -> Glyph {
        let unit = (baseline - xHeightLine) * height
        return Glyph(strokes: strokes.map { stroke in
            stroke.map { InkPoint(x: $0.x / unit, y: ($0.y - baseline * height) / unit, t: $0.t) }
        })
    }
}

/// Paper you write on with a finger or Apple Pencil.
struct InkPad: UIViewRepresentable {
    @Binding var strokes: [[InkPoint]]

    func makeUIView(context: Context) -> PadView {
        let view = PadView()
        view.onChange = { strokes = $0 }
        return view
    }

    func updateUIView(_ view: PadView, context: Context) {
        view.onChange = { strokes = $0 }
        if strokes.isEmpty { view.clear() }
    }
}

final class PadView: UIView {
    var onChange: ([[InkPoint]]) -> Void = { _ in }
    private var finished: [[InkPoint]] = []
    private var live: [InkPoint] = []
    private var pen: UITouch?
    private var startTime: TimeInterval?
    private var lastHeight = 0.0
    private let ink = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        ink.fillColor = UIColor(Paper.ink).cgColor
        layer.addSublayer(ink)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Keeps a half-written letter on its guide lines when the pad changes size.
    override func layoutSubviews() {
        super.layoutSubviews()
        defer { lastHeight = bounds.height }
        guard lastHeight > 0, bounds.height > 0, bounds.height != lastHeight, !(finished.isEmpty && live.isEmpty) else { return }
        let scale = bounds.height / lastHeight
        func resize(_ stroke: [InkPoint]) -> [InkPoint] {
            stroke.map { InkPoint(x: $0.x * scale, y: $0.y * scale, t: $0.t) }
        }
        finished = finished.map(resize)
        live = resize(live)
        redraw()
        let strokes = finished
        Task { onChange(strokes) }
    }

    func clear() {
        guard pen == nil, !finished.isEmpty else { return }
        finished = []
        startTime = nil
        redraw()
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
        for touch in touches {
            let place = touch.preciseLocation(in: self)
            let point = InkPoint(x: min(max(place.x, 0), bounds.width), y: min(max(place.y, 0), bounds.height),
                                 t: touch.timestamp - (startTime ?? touch.timestamp))
            // Skip the tiny shakes of a resting finger.
            if let last = live.last, hypot(point.x - last.x, point.y - last.y) < 1.5 { continue }
            live.append(point)
        }
        redraw()
    }

    private func finish(_ touches: Set<UITouch>) {
        guard let pen, touches.contains(pen) else { return }
        self.pen = nil
        if !live.isEmpty { finished.append(live) }
        live = []
        redraw()
        onChange(finished)
    }

    private func redraw() {
        let path = CGMutablePath()
        let width = bounds.height * (PadGuide.baseline - PadGuide.xHeightLine) * 0.115
        for stroke in finished + [live] where !stroke.isEmpty { path.addPath(Ink.outline(stroke, width: width)) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ink.path = path
        CATransaction.commit()
    }
}
