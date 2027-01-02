import CoreGraphics
import Foundation

extension Array where Element == Mark {
    /// Whether every one of these words has the mark.
    public func cover(_ words: ClosedRange<Int>, with kind: Mark.Kind) -> Bool {
        let marked = wordsByKind[kind, default: []]
        return words.allSatisfy(marked.contains)
    }

    /// The highlighter all these words share.
    public func highlighter(on words: ClosedRange<Int>) -> Highlighter? {
        Highlighter.allCases.first { cover(words, with: .highlight($0)) }
    }

    /// The color of their own that all these words share.
    public func ink(on words: ClosedRange<Int>) -> String? {
        lazy.compactMap { if case .ink(let name) = $0.kind { name } else { nil } }.first { cover(words, with: .ink($0)) }
    }

    /// Adds a mark to the words, or takes it away when all of them have it. A word has one highlighter colour, and one ink.
    public mutating func toggle(_ kind: Mark.Kind, on words: ClosedRange<Int>) {
        var marked = wordsByKind
        let isRemoving = cover(words, with: kind)
        if case .highlight = kind {
            for color in Highlighter.allCases { marked[.highlight(color)]?.subtract(words) }
        }
        if case .ink = kind {
            for other in marked.keys { if case .ink = other { marked[other]?.subtract(words) } }
        }
        if isRemoving { marked[kind]?.subtract(words) } else { marked[kind, default: []].formUnion(words) }
        self = Self.ranges(marked)
    }

    /// The same marks after the text was changed. A mark stays with its words, also when a word was corrected.
    public func moved(from old: [String], to new: [String]) -> [Mark] {
        guard old != new, !isEmpty else { return self }
        let places = Self.places(of: old, in: new)
        var marked: [Mark.Kind: Set<Int>] = [:]
        for mark in self {
            let kept = mark.words.compactMap { $0 < places.count ? places[$0] : nil }
            if let first = kept.first, let last = kept.last { marked[mark.kind, default: []].formUnion(first...last) }
        }
        return Self.ranges(marked)
    }

    private var wordsByKind: [Mark.Kind: Set<Int>] {
        reduce(into: [:]) { $0[$1.kind, default: []].formUnion($1.words) }
    }

    private static func ranges(_ marked: [Mark.Kind: Set<Int>]) -> [Mark] {
        let kinds: [Mark.Kind] = [.bold, .underline, .crossOut] + Highlighter.allCases.map { .highlight($0) }
            + marked.keys.compactMap { if case .ink(let name) = $0 { name } else { nil } }.sorted().map { .ink($0) }
        return kinds.flatMap { kind in
            marked[kind, default: []].sorted().reduce(into: [Mark]()) { marks, word in
                if let last = marks.last, last.words.upperBound + 1 == word {
                    marks[marks.count - 1].words = last.words.lowerBound...word
                } else {
                    marks.append(Mark(kind, words: word...word))
                }
            }
        }
    }

    /// Where each old word is now. Between unchanged words, the same number of words means they were corrected.
    private static func places(of old: [String], in new: [String]) -> [Int?] {
        var removed: Set<Int> = [], inserted: Set<Int> = []
        for change in new.difference(from: old) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var places = [Int?](repeating: nil, count: old.count)
        for (from, to) in zip(old.indices.filter { !removed.contains($0) }, new.indices.filter { !inserted.contains($0) }) { places[from] = to }
        var before = -1, beforeNew = -1
        for index in 0...old.count {
            guard index == old.count || places[index] != nil else { continue }
            let now = index == old.count ? new.count : places[index]!
            if index - before == now - beforeNew {
                for step in stride(from: 1, to: index - before, by: 1) { places[before + step] = beforeNew + step }
            }
            (before, beforeNew) = (index, now)
        }
        return places
    }
}

extension Page {
    /// Where a word stands: as wide as its ink, and as high as a line of writing.
    public struct WordBox: Sendable, Equatable {
        public var word: Int
        public var row: Int
        public var frame: CGRect
    }

    /// Every written word, in the order of the text. A word that goes on in the next line has a box on each.
    public var wordBoxes: [WordBox] {
        struct Place: Hashable { var word: Int, row: Int }
        var edges: [Place: (left: Double, right: Double)] = [:]
        for stroke in strokes where stroke.word != PlacedStroke.noWord {
            let place = Place(word: stroke.word, row: stroke.row)
            for point in stroke.points {
                let known = edges[place] ?? (point.x, point.x)
                edges[place] = (min(known.left, point.x), max(known.right, point.x))
            }
        }
        return edges.sorted { ($0.key.word, $0.key.row) < ($1.key.word, $1.key.row) }.map { place, edge in
            WordBox(word: place.word, row: place.row, frame: CGRect(x: edge.left, y: baselines[place.row] - 2.1 * xHeight * size(of: place.row),
                                                                   width: edge.right - edge.left, height: 3 * xHeight * size(of: place.row)))
        }
    }
}
