import Foundation

/// The size and place a character normally has. A letter inside these limits is left exactly as
/// it was written; one outside them is moved to the nearest limit, keeping its shape.
struct LetterSize {
    /// Height in x-heights.
    var height: ClosedRange<Double>
    /// Where the lowest ink may sit (0 is the writing line, positive is below it).
    var bottom: ClosedRange<Double>

    init?(_ character: Character) {
        // Accented letters are sized without their marks, when they are built.
        guard Accents.isPlain(character), !Signs.isSign(character) else { return nil }
        switch character {
        case "t": (height, bottom) = (1.3...1.8, -0.06...0.1)
        case "i": (height, bottom) = (1.3...1.75, -0.06...0.1)
        case "f": (height, bottom) = (1.65...2.6, -0.06...0.7)
        case "b", "d", "h", "k", "l", "ß": (height, bottom) = (1.65...2.2, -0.06...0.1)
        case "g", "p", "q", "y": (height, bottom) = (1.5...2.1, 0.5...1.05)
        case "j": (height, bottom) = (2...2.6, 0.5...1.05)
        case ",", ";": (height, bottom) = (0.25...0.5, 0.2...0.45)
        case ".": (height, bottom) = (0...0.15, -0.06...0.06)
        case "!", "?": (height, bottom) = (1.5...2, -0.06...0.1)
        case "'", "’", "\"": (height, bottom) = (0.2...0.5, -1.5 ... -1.1)
        case _ where character.isNumber || character.isUppercase: (height, bottom) = (1.6...2.05, -0.06...0.1)
        case "a"..."z": (height, bottom) = (0.85...1.12, -0.06...0.1)
        default: return nil
        }
    }
}

extension Glyph {
    /// The same letter at a believable size, standing on the writing line.
    func sized(for character: Character) -> Glyph {
        guard let size = LetterSize(character), let top = strokes.joined().map(\.y).min(),
              let bottom = strokes.joined().map(\.y).max() else { return self }
        let height = bottom - top
        let target = min(size.height.upperBound, max(size.height.lowerBound, height))
        // A dot has no height to scale up from.
        let scale = height > 0.02 ? min(2.5, target / height) : 1
        let newBottom = min(size.bottom.upperBound, max(size.bottom.lowerBound, bottom))
        guard scale != 1 || newBottom != bottom else { return self }
        let left = minX
        return Glyph(strokes: strokes.map { stroke in
            stroke.map { InkPoint(x: left + ($0.x - left) * scale, y: newBottom + ($0.y - bottom) * scale, t: $0.t) }
        })
    }
}
