import Foundation

/// How a letter can be tied to its neighbours when a word is written without lifting the pen.
struct Joinable {
    /// The strokes that make the letter, in order. Joins go into the first and out of the last.
    var body: [[InkPoint]]
    /// Dots, accents and bars. A joined-up writer adds them when the word is finished.
    var marks: [[InkPoint]]
    var entry: Entry?
    var canLeave: Bool

    enum Entry {
        /// The letter starts on its left side: go straight there.
        case start
        /// The letter starts on the right of a round top: go to the top, then back along it.
        case roundTop(Int)
    }

    init(_ glyph: Glyph, character: Character) {
        (body, marks) = Self.split(glyph, character: character)
        let xs = body.joined().map(\.x)
        guard character.isLowercase, !Signs.isSign(character), let left = xs.min(), let right = xs.max(),
              let first = body.first, let last = body.last, first.count > 3, last.count > 3 else {
            (entry, canLeave) = (nil, false)
            return
        }
        let width = max(right - left, 0.2)
        let end = last[last.count - 1]
        canLeave = end.x > left + 0.5 * width && (-1.35...0.35).contains(end.y)
            || end.x > left + 0.35 * width && (-1.35 ... -0.6).contains(end.y)
        entry = Self.entry(first, left: left, width: width)
    }

    private static func entry(_ stroke: [InkPoint], left: Double, width: Double) -> Entry? {
        let start = stroke[0]
        // A stem that starts at its top ("k", "h") is written after a pen lift. A join climbing up
        // beside it would crowd it.
        guard (-1.25...0.3).contains(start.y) else { return nil }
        // The way round to the left side of the letter: does it pass over a round top first?
        let leftmost = stroke.indices.prefix(max(4, stroke.count * 2 / 3)).min { stroke[$0].x < stroke[$1].x } ?? 0
        if start.x > left + 0.3 * width, leftmost > 0, start.y < -0.5 {
            let top = stroke.indices.prefix(leftmost + 1).min { stroke[$0].y < stroke[$1].y } ?? 0
            return .roundTop(top)
        }
        return start.x < left + 0.5 * width ? .start : nil
    }

    private static func split(_ glyph: Glyph, character: Character) -> (body: [[InkPoint]], marks: [[InkPoint]]) {
        guard glyph.strokes.count > 1, character.isLowercase, !Signs.isSign(character) else { return (glyph.strokes, []) }
        var body: [[InkPoint]] = [], marks: [[InkPoint]] = []
        for stroke in glyph.strokes {
            let ys = stroke.map(\.y), xs = stroke.map(\.x)
            let height = ys.max()! - ys.min()!, width = xs.max()! - xs.min()!
            let isAbove = ys.max()! < -1.1 && !"kfltdbh".contains(character)
            let isBar = "tfzq".contains(character) && width > 1.6 * height
            let isCedilla = character == "ç" && ys.min()! > -0.2
            if isAbove || isBar || isCedilla { marks.append(stroke) } else { body.append(stroke) }
        }
        return body.isEmpty ? (glyph.strokes, []) : (body, marks)
    }

    /// Where the join meets this letter.
    var target: InkPoint? {
        guard let entry, let stroke = body.first else { return nil }
        if case .roundTop(let index) = entry { return stroke[index] }
        return stroke[0]
    }

    /// Leaves out the part of the upstroke below the end of the last letter. The tail of one letter
    /// is the upstroke of the next: drawing both would turn "mi" into "mu" and "vi" into "ui".
    func continuing(from end: InkPoint) -> Joinable {
        guard case .start = entry, let stroke = body.first, stroke[0].y > -0.5 else { return self }
        // The first peak of the pen. A letter that goes down first has no lead-in to leave out.
        var peak = stroke[0].y
        for point in stroke {
            if point.y > peak + 0.12 { break }
            peak = min(peak, point.y)
        }
        let height = max(end.y < -0.55 ? -0.62 : min(-0.25, end.y - 0.08), peak + 0.12)
        if peak < -0.4, let index = stroke.firstIndex(where: { $0.y <= height }), stroke.count - index > 3 {
            var copy = self
            copy.body[0] = Array(stroke[index...])
            return copy
        }
        return self
    }

    var minX: Double { body.joined().map(\.x).min() ?? 0 }

    /// How far right of the last letter's end this letter's reference point sits.
    func advance(from end: InkPoint, gap: Double) -> Double {
        guard let entry, let target else { return 0 }
        switch entry {
        // A long lead-in brings its own space with it.
        case .start:
            let isLeadIn = target.y > -0.5
            return end.x + (isLeadIn && end.y > -0.55 ? 0.12 : isLeadIn ? gap * 1.15 : gap) - target.x
        case .roundTop: return end.x + gap * (end.y < -0.55 ? 0.8 : 0.55) - minX
        }
    }

    /// The pen's way from the end of one letter into this one, and back along a round top if needed.
    /// `self` must already be in its place on the line.
    func join(from stroke: [InkPoint]) -> [InkPoint] {
        guard let entry, let target, let end = stroke.last, let first = body.first else { return [] }
        let distance = hypot(target.x - end.x, target.y - end.y)
        var out = Self.direction(stroke.reversed().map { $0 }, reach: 0.18, reversed: true)
        // From a high letter ("o", "v", "w", "r") the join dips a little. From a low one it swings up.
        if end.y < -0.55 { out = (0.92, 0.38) } else if out.x < 0.35 { out = (0.8, out.y > 0 ? 0.6 : -0.6) }
        let arrive: (x: Double, y: Double), pull = 0.4 * distance
        switch entry {
        case .start:
            let start = Self.direction(first, reach: 0.18, reversed: false)
            // A letter that begins by going down is met from below, and the pen turns on the spot.
            arrive = start.y > 0.2 || start.x < 0 ? (0.55, -0.83) : start
        case .roundTop:
            arrive = (0.96, -0.28)
        }
        let a = (x: end.x + out.x * 0.36 * distance, y: end.y + out.y * 0.36 * distance)
        let b = (x: target.x - arrive.x * pull, y: target.y - arrive.y * pull)
        let steps = max(3, Int(distance / 0.07))
        let pace = 0.13 // seconds for the height of a small letter
        var points: [InkPoint] = []
        for step in 1..<steps {
            let u = Double(step) / Double(steps), v = 1 - u
            func mix(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double) -> Double {
                v * v * v * p0 + 3 * v * v * u * p1 + 3 * v * u * u * p2 + u * u * u * p3
            }
            points.append(InkPoint(x: mix(end.x, a.x, b.x, target.x), y: mix(end.y, a.y, b.y, target.y),
                                   t: end.t + u * distance * pace))
        }
        if case .roundTop(let top) = entry, top > 0 {
            var last = points.last ?? end
            for point in first[1...top].reversed() {
                let t = last.t + hypot(point.x - last.x, point.y - last.y) * pace
                last = InkPoint(x: point.x, y: point.y, t: t)
                points.append(last)
            }
        }
        return points
    }

    /// The pen's direction over the first part of a stroke, as a unit vector.
    private static func direction(_ points: [InkPoint], reach: Double, reversed: Bool) -> (x: Double, y: Double) {
        guard let first = points.first else { return (1, 0) }
        let far = points.first { hypot($0.x - first.x, $0.y - first.y) >= reach } ?? points[points.count - 1]
        let length = max(hypot(far.x - first.x, far.y - first.y), 0.0001), sign = reversed ? -1.0 : 1.0
        return (sign * (far.x - first.x) / length, sign * (far.y - first.y) / length)
    }
}
