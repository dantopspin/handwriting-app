import CoreGraphics
import Foundation

/// A part of a page, from top to bottom.
public enum Block: Codable, Sendable, Equatable {
    /// The styles are for its lines from the top. Lines without one are plain.
    case text(String, styles: [LineStyle] = [])
    case formula(Formula)
    case table(Table)
}

public struct Table: Codable, Sendable, Equatable {
    /// Rows of cells. Short rows are filled with empty cells.
    public var rows: [[String]]
    /// The first row is written heavier.
    public var hasHeader: Bool

    public init(rows: [[String]], hasHeader: Bool = true) {
        self.rows = rows
        self.hasHeader = hasHeader
    }
}

/// Something added to words that are already on the page.
public struct Mark: Codable, Sendable, Equatable {
    public enum Kind: Codable, Sendable, Hashable {
        case highlight(Highlighter)
        case underline
        case bold
        case crossOut
        /// Words in a color of their own. The page's owner knows what the name stands for.
        case ink(String)
    }

    public var kind: Kind
    /// Positions in `Page.words`.
    public var words: ClosedRange<Int>

    public init(_ kind: Kind, words: ClosedRange<Int>) {
        self.kind = kind
        self.words = words
    }
}

public enum Highlighter: String, Codable, CaseIterable, Sendable { case sun, mint, rose, sky }

/// One pull of a highlighter, drawn beneath the ink.
public struct Highlight: Sendable, Equatable {
    public var points: [InkPoint]
    public var width: Double
    public var color: Highlighter
    public var row: Int
    /// Seconds from the start of the page. Highlighting comes after all writing.
    public var start: Double
    public var end: Double

    /// The coloured shape. The tip is a slanted edge, so both ends lean a little.
    public func outline(until time: Double = .infinity) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        let shown = points.filter { $0.t - first.t <= time }, lean = width * 0.09
        path.addLines(between: shown.map { CGPoint(x: $0.x + lean, y: $0.y - width / 2) } + shown.reversed().map { CGPoint(x: $0.x - lean, y: $0.y + width / 2) })
        path.closeSubpath()
        return path
    }
}

/// Where a word stands, for marks that run through several words.
struct PlacedWord {
    var index: Int
    var row: Int
    /// Words in different cells of a table never share a line.
    var cell: Int
    var left: Double
    var right: Double
    var baseline: Double
}

/// Neighbouring marked words on one line, as one piece.
struct MarkedRun {
    var row: Int
    var left: Double
    var right: Double
    var from: Double
    var to: Double

    static func runs(of range: ClosedRange<Int>, in words: [PlacedWord]) -> [MarkedRun] {
        var runs: [(run: MarkedRun, last: PlacedWord)] = []
        for word in words where range.contains(word.index) {
            if let last = runs.last?.last, last.row == word.row, last.cell == word.cell {
                runs[runs.count - 1].run.right = word.right
                runs[runs.count - 1].run.to = word.baseline
                runs[runs.count - 1].last = word
            } else {
                runs.append((MarkedRun(row: word.row, left: word.left, right: word.right, from: word.baseline, to: word.baseline), word))
            }
        }
        return runs.map(\.run)
    }
}
