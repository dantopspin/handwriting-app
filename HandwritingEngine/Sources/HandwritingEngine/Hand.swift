import Foundation

/// One pen position. The unit is the height of a small "x"; y is 0 on the writing line and
/// grows downwards. `t` is seconds since the pen first touched the paper for this letter.
public struct InkPoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var t: Double

    public init(x: Double, y: Double, t: Double) {
        self.x = x
        self.y = y
        self.t = t
    }
}

/// One written letter: every stroke of the pen, in order.
public struct Glyph: Codable, Sendable, Equatable {
    public var strokes: [[InkPoint]]

    public init(strokes: [[InkPoint]]) {
        self.strokes = strokes.filter { !$0.isEmpty }
    }

    public var isEmpty: Bool { strokes.isEmpty }

    /// The same letter, with no stroke slower than 1.2 seconds.
    var paced: Glyph {
        Glyph(strokes: strokes.map { stroke in
            let first = stroke[0].t, length = stroke[stroke.count - 1].t - first
            let pace = length > 1.2 ? 1.2 / length : 1
            return stroke.map { InkPoint(x: $0.x, y: $0.y, t: ($0.t - first) * pace) }
        })
    }

    var minX: Double { strokes.joined().map(\.x).min() ?? 0 }
    var maxX: Double { strokes.joined().map(\.x).max() ?? 0 }
}

/// Somebody's handwriting: one or more real versions of each character.
public struct Hand: Codable, Sendable, Equatable {
    public private(set) var glyphs: [String: [Glyph]]
    /// Only for hands made from a font. Recorded letters are spaced by their shapes.
    var spacing: Spacing?

    public init(glyphs: [String: [Glyph]] = [:]) {
        self.glyphs = glyphs
    }

    /// Accented letters are put together from this hand's own letters and marks.
    public func versions(of character: Character) -> [Glyph] {
        if spacing != nil, !recorded(character).isEmpty { return recorded(character) }
        let built = Accents.build(character, from: self)
        if !built.isEmpty { return built }
        // Signs the writer never wrote are put together or drawn.
        let own = recorded(character)
        return own.isEmpty ? Signs.build(character, from: self) : own
    }

    /// Only what the writer really wrote for this character.
    func recorded(_ character: Character) -> [Glyph] {
        glyphs[String(character)] ?? []
    }

    /// Replaces the version at `index`, or adds one if there are fewer.
    public mutating func set(_ glyph: Glyph, for character: Character, version index: Int) {
        var list = recorded(character)
        if list.indices.contains(index) { list[index] = glyph } else { list.append(glyph) }
        glyphs[String(character)] = list
    }

    /// Uses only these versions of a character.
    public mutating func replace(_ character: Character, with versions: [Glyph]) {
        glyphs[String(character)] = versions
    }

    /// This hand, with every character it lacks taken from another one.
    public func filled(from other: Hand) -> Hand {
        var all = Hand(glyphs: other.glyphs.merging(glyphs.filter { !$0.value.isEmpty }) { _, own in own })
        all.spacing = spacing
        return all
    }

    /// Text as a pen would write it: curly quotes and long dashes become the plain marks people draw.
    public static func penText(_ text: String) -> String {
        let plain: [Character: String] = ["’": "'", "‘": "'", "“": "\"", "”": "\"", "–": "-", "—": "-", "…": "...", "\u{A0}": " ", "\u{202F}": " ", "‚": ",", "\t": "    "]
        return text.precomposedStringWithCanonicalMapping.map { plain[$0] ?? String($0) }.joined()
    }

    /// The different characters a text needs, in the order they first appear.
    public static func characters(neededFor text: String) -> [Character] {
        var seen = Set<Character>()
        return text.filter { !$0.isWhitespace && seen.insert($0).inserted }.map { $0 }
    }
}
