import Foundation

/// Accented letters, written as people write them: the letter first, then its mark.
/// Both come from the same hand, so "È" looks right even if the writer never wrote one.
enum Accents {
    /// Accents of the letters we know, with the letters whose marks can be borrowed.
    private static let sources: [Character: [Character]] = [
        "\u{300}": ["è", "à", "ù", "ò", "ì"], "\u{301}": ["é", "á", "ó", "ú", "í"],
        "\u{302}": ["ê", "ô", "â", "û", "î"], "\u{308}": ["ö", "ü", "ä", "ë", "ï"],
        "\u{303}": ["~", "ñ", "ã", "õ"], "\u{327}": [","],
    ]

    static func isPlain(_ character: Character) -> Bool {
        parts(character) == nil && !"œŒæÆ«»„¡¿".contains(character)
    }

    static func build(_ character: Character, from hand: Hand) -> [Glyph] {
        switch character {
        case "œ": return pair("o", "e", hand)
        case "Œ": return pair("O", "E", hand)
        case "æ": return pair("a", "e", hand)
        case "Æ": return pair("A", "E", hand)
        case "«": return guillemet("<", hand)
        case "»": return guillemet(">", hand)
        case "„": return hand.recorded("\"").map { moved(hand.sized($0, for: "\""), bottom: 0.22) }
        case "¡": return hand.recorded("!").map(turned)
        case "¿": return hand.recorded("?").map(turned)
        default: break
        }
        guard let (base, accent) = parts(character) else { return [] }
        let marks = marks(accent, hand)
        let letters = hand.recorded(base)
        guard !marks.isEmpty else { return [] }
        return letters.enumerated().map { index, letter in
            place(marks[index % marks.count], accent: accent, on: hand.sized(letter, for: base), base: base)
        }
    }

    /// "é" is "e" and an acute accent.
    private static func parts(_ character: Character) -> (base: Character, accent: Character)? {
        let scalars = Array(String(character).decomposedStringWithCanonicalMapping.unicodeScalars)
        guard scalars.count == 2, sources[Character(scalars[1])] != nil else { return nil }
        return (Character(scalars[0]), Character(scalars[1]))
    }

    private static func marks(_ accent: Character, _ hand: Hand) -> [Glyph] {
        let all = sources[accent]!.flatMap { source -> [Glyph] in
            if source == "~" || source == "," { return hand.recorded(source).map { $0.sized(for: source) } }
            return hand.recorded(source).compactMap { glyph in
                // Some fonts set their marks low, just over the letter itself.
                let low = hand.spacing == nil ? nil : parts(source).flatMap { hand.recorded($0.base).first?.top }
                let mark = glyph.strokes.filter { stroke in isAbove(stroke) || low.map { low in stroke.allSatisfy { $0.y < low + 0.06 } } ?? false }
                return mark.isEmpty || mark.count == glyph.strokes.count ? nil : Glyph(strokes: mark)
            }
        }
        switch accent {
        // A hooked "´" looks like "^", and a flat "~" looks like a bar: use the writer's clearest ones.
        case "\u{300}", "\u{301}": return Array(all.sorted { bend($0) < bend($1) }.prefix(2))
        case "\u{303}": return Array(all.sorted { wave($0) > wave($1) }.prefix(2))
        default: return all
        }
    }

    /// 0 for a straight line; more for a line that turns.
    private static func bend(_ mark: Glyph) -> Double {
        guard let line = mark.strokes.first, let a = line.first, let b = line.last else { return 1 }
        let length = zip(line, line.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        return 1 - hypot(b.x - a.x, b.y - a.y) / max(length, 0.001) + Double(mark.strokes.count - 1)
    }

    /// How far a line swings to both sides of the straight way between its ends, compared with its length.
    private static func wave(_ mark: Glyph) -> Double {
        guard mark.strokes.count == 1, let line = mark.strokes.first, let a = line.first, let b = line.last else { return 0 }
        let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
        let sides = line.map { (($0.x - a.x) * (b.y - a.y) - ($0.y - a.y) * (b.x - a.x)) / (length * length) }
        return min(sides.max() ?? 0, -(sides.min() ?? 0))
    }

    /// Small letters end below this height, so anything wholly above it is a dot or an accent.
    private static func isAbove(_ stroke: [InkPoint]) -> Bool {
        stroke.allSatisfy { $0.y < -1.02 }
    }

    private static func place(_ mark: Glyph, accent: Character, on letter: Glyph, base: Character) -> Glyph {
        // An accent takes the place of the dot of an "i".
        let body = "ij".contains(base) ? letter.strokes.filter { !isAbove($0) } : letter.strokes
        let ys = body.joined().map(\.y), xs = body.joined().map(\.x)
        guard let top = ys.min(), let bottom = ys.max(), let left = xs.min(), let right = xs.max(),
              let box = Box(mark) else { return letter }
        // Marks keep the writer's shape, inside believable sizes.
        let limits: (width: Double, height: Double)
        switch accent {
        case "\u{303}": limits = (0.75, 0.3)
        case "\u{308}": limits = (0.6, 0.25)
        case "\u{327}": limits = (0.3, 0.42)
        default: limits = (0.6, 0.45)
        }
        let scale = min(1, limits.width / max(box.width, 0.01), limits.height / max(box.height, 0.01))
        let x: Double, y: Double
        if accent == "\u{327}" {
            x = (left + right) / 2 - box.midX * scale
            y = bottom + 0.04 - box.top * scale
        } else {
            // Over the middle of the letter's top half: slanted letters lean to the right.
            let upper = body.joined().filter { $0.y < top + 0.5 * (bottom - top) }.map(\.x)
            x = ((upper.min() ?? left) + (upper.max() ?? right)) / 2 - box.midX * scale
            y = top - (base.isUppercase ? 0.3 : 0.24) - box.bottom * scale
        }
        let end = body.last?.last?.t ?? 0
        let placed = mark.strokes.map { stroke in
            stroke.map { InkPoint(x: $0.x * scale + x, y: $0.y * scale + y, t: end + 0.1 + $0.t) }
        }
        return Glyph(strokes: body + placed)
    }

    /// Two letters written as one: the second starts where the first ends.
    private static func pair(_ first: Character, _ second: Character, _ hand: Hand) -> [Glyph] {
        zip(hand.recorded(first), hand.recorded(second)).map { a, b in
            let a = hand.sized(a, for: first), b = hand.sized(b, for: second)
            let move = a.maxX - b.minX - 0.08
            return Glyph(strokes: a.strokes + b.strokes.map { $0.map { InkPoint(x: $0.x + move, y: $0.y, t: $0.t) } })
        }
    }

    private static func guillemet(_ sign: Character, _ hand: Hand) -> [Glyph] {
        hand.recorded(sign).compactMap { glyph in
            guard let box = Box(glyph) else { return nil }
            let scale = 0.55 / max(box.height, 0.1)
            return Glyph(strokes: [0, 0.32].flatMap { shift in
                glyph.strokes.map { $0.map {
                    InkPoint(x: ($0.x - box.left) * scale + shift, y: ($0.y - box.bottom) * scale - 0.22, t: $0.t)
                } }
            })
        }
    }

    private static func moved(_ glyph: Glyph, bottom: Double) -> Glyph {
        guard let box = Box(glyph) else { return glyph }
        return Glyph(strokes: glyph.strokes.map { $0.map { InkPoint(x: $0.x, y: $0.y + bottom - box.bottom, t: $0.t) } })
    }

    /// Upside down, hanging a little below the writing line.
    private static func turned(_ glyph: Glyph) -> Glyph {
        guard let box = Box(glyph) else { return glyph }
        let scale = 1.55 / max(box.height, 0.1)
        return Glyph(strokes: glyph.strokes.map { $0.map {
            InkPoint(x: (box.left + box.width - $0.x) * scale, y: (box.top - $0.y) * scale + 0.5, t: $0.t)
        } })
    }

    private struct Box {
        var left, top, width, height: Double
        var bottom: Double { top + height }
        var midX: Double { left + width / 2 }

        init?(_ glyph: Glyph) {
            let xs = glyph.strokes.joined().map(\.x), ys = glyph.strokes.joined().map(\.y)
            guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return nil }
            (self.left, self.top, width, height) = (left, top, right - left, bottom - top)
        }
    }
}
