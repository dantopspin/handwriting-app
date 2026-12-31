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

    var minX: Double { strokes.joined().map(\.x).min() ?? 0 }
    var maxX: Double { strokes.joined().map(\.x).max() ?? 0 }
}

/// Somebody's handwriting: one or more real versions of each character.
public struct Hand: Codable, Sendable, Equatable {
    public private(set) var glyphs: [String: [Glyph]]

    public init(glyphs: [String: [Glyph]] = [:]) {
        self.glyphs = glyphs
    }

    public func versions(of character: Character) -> [Glyph] {
        glyphs[String(character)] ?? []
    }

    /// Replaces the version at `index`, or adds one if there are fewer.
    public mutating func set(_ glyph: Glyph, for character: Character, version index: Int) {
        var list = versions(of: character)
        if list.indices.contains(index) { list[index] = glyph } else { list.append(glyph) }
        glyphs[String(character)] = list
    }

    /// Uses only these versions of a character.
    public mutating func replace(_ character: Character, with versions: [Glyph]) {
        glyphs[String(character)] = versions
    }

    /// The different characters a text needs, in the order they first appear.
    public static func characters(neededFor text: String) -> [Character] {
        var seen = Set<Character>()
        return text.filter { !$0.isWhitespace && seen.insert($0).inserted }.map { $0 }
    }
}
