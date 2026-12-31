import Foundation

/// A few words to write by hand on one line, with one box for each letter. All measures are in
/// x-heights: x from the left end of the row, y from the writing line.
public struct WritingRow: Sendable, Equatable {
    public struct Box: Sendable, Equatable {
        public var character: Character
        public var x: Double
        public var width: Double
    }

    public let boxes: [Box]
    public let width: Double

    public init(_ text: String) {
        var x = 0.0
        var boxes: [Box] = []
        for character in text {
            if character.isWhitespace { x += 0.5; continue }
            let width = switch character {
            case "m", "w", "W", "M": 1.6
            case "i", "l", "I", "!", "j": 0.8
            case ",", ".", "'", "’": 0.75
            case "t", "f", "r": 1.0
            default: character.isUppercase ? 1.4 : 1.15
            }
            boxes.append(Box(character: character, x: x, width: width))
            x += width
        }
        self.boxes = boxes
        width = x
    }

    /// The box each stroke belongs to: the one holding most of its ink.
    func box(of stroke: [InkPoint]) -> Int? {
        guard !stroke.isEmpty else { return nil }
        var votes = Array(repeating: 0.0, count: boxes.count)
        for (a, b) in zip(stroke, stroke.dropFirst() + stroke.suffix(1)) {
            let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            votes[nearest(to: (a.x + b.x) / 2)] += length
        }
        return votes.indices.max { votes[$0] < votes[$1] }
    }

    private func nearest(to x: Double) -> Int {
        func distance(_ box: Box) -> Double { max(box.x - x, x - box.x - box.width, 0) }
        return boxes.indices.min { distance(boxes[$0]) < distance(boxes[$1]) } ?? 0
    }

    /// One glyph for each box, empty where nothing was written.
    public func glyphs(from strokes: [[InkPoint]]) -> [Glyph] {
        guard !boxes.isEmpty else { return [] }
        var parts = Array(repeating: [[InkPoint]](), count: boxes.count)
        for stroke in strokes { if let box = box(of: stroke) { parts[box].append(stroke) } }
        return zip(parts, boxes).map { strokes, box in
            Glyph(strokes: strokes.map { $0.map { InkPoint(x: $0.x - box.x, y: $0.y, t: $0.t) } })
        }
    }

    /// Whether every box has ink in it.
    public func isComplete(_ strokes: [[InkPoint]]) -> Bool {
        glyphs(from: strokes).allSatisfy { !$0.isEmpty }
    }
}
