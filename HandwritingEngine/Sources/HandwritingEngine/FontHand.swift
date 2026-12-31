import Foundation

/// A hand made from an open font: one clean version of each character, with the font's own spacing.
/// The file is small; the slightly different versions and the pen's timing are worked out here.
struct FontHand: Decodable {
    /// How far the pen moves on after each character, in thousandths of an x-height.
    var advances: [String: Int]
    /// Every stroke as x, y, x, y… in thousandths of an x-height.
    var strokes: [String: [[Int]]]
    /// The letters of a word touch.
    var joined: Bool

    var hand: Hand {
        var glyphs: [String: [Glyph]] = [:]
        for (character, lines) in strokes {
            let clean = lines.map { line in
                stride(from: 0, to: line.count - 1, by: 2).map { (x: Double(line[$0]) / 1000, y: Double(line[$0 + 1]) / 1000) }
            }
            let seed = character.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
            var random = SeededRandom(seed: seed)
            glyphs[character] = (0..<3).map { Self.version($0, of: clean, random: &random) }
        }
        var hand = Hand(glyphs: glyphs)
        hand.spacing = Hand.Spacing(advances: advances.mapValues { Double($0) / 1000 }, isJoined: joined)
        return hand
    }

    /// Nobody writes a letter twice the same way: a little wider, a little more slanted, a softer curve.
    private static func version(_ number: Int, of lines: [[(x: Double, y: Double)]], random: inout SeededRandom) -> Glyph {
        let amount = number == 0 ? 0.0 : 1.0
        let slant = random.next(in: -0.035...0.035) * amount
        let width = 1 + random.next(in: -0.04...0.04) * amount, height = 1 + random.next(in: -0.03...0.03) * amount
        let phase = (random.next(in: -3...3), random.next(in: -3...3)), swing = 0.022 * amount
        var time = 0.0
        return Glyph(strokes: lines.map { line in
            var points: [InkPoint] = []
            for (x, y) in line {
                let newX = x * width - y * slant + swing * sin(2.1 * y + phase.0), newY = y * height + swing * sin(2.4 * x + phase.1)
                if let last = points.last { time += 0.012 + 0.05 * hypot(newX - last.x, newY - last.y) }
                points.append(InkPoint(x: newX, y: newY, t: time))
            }
            time += 0.12
            return points
        })
    }
}

extension Hand {
    /// Reads a hand from a file: recorded letters, or letters made from a font.
    public init(file data: Data) throws {
        let decoder = JSONDecoder()
        if let font = try? decoder.decode(FontHand.self, from: data) { self = font.hand } else { self = try decoder.decode(Hand.self, from: data) }
    }

    /// The spacing of a hand made from a font.
    struct Spacing: Codable, Sendable, Equatable {
        var advances: [String: Double]
        var isJoined: Bool

        /// Characters that are put together from others take the room of their main letter.
        func advance(of character: Character, glyph: Glyph) -> Double {
            if let own = advances[String(character)] { return own }
            let base = String(character).decomposedStringWithCanonicalMapping.unicodeScalars.first.map { String(Character($0)) }
            if let base, base != String(character), let own = advances[base] { return own }
            return glyph.maxX + 0.15
        }
    }

    /// Recorded letters are brought to a believable size. A font's letters already fit each other.
    func sized(_ glyph: Glyph, for character: Character) -> Glyph {
        spacing == nil ? glyph.sized(for: character) : glyph
    }
}
