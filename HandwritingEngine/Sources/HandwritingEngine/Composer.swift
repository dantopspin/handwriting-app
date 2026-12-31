import CoreGraphics
import Foundation

public struct PlacedStroke: Sendable, Equatable {
    public var points: [InkPoint]
    public var word: Int
    /// Seconds from the start of the page, at natural writing speed.
    public var start: Double
    public var end: Double
}

public struct Page: Sendable, Equatable {
    public var size: CGSize
    public var xHeight: Double
    public var strokes: [PlacedStroke]
    public var words: [String]
    /// Characters the hand has no version of. They are left out of the page.
    public var missing: [Character]
    public var duration: Double { strokes.last?.end ?? 0 }
}

public struct PageStyle: Sendable, Equatable {
    public var width: Double
    public var margin: Double
    /// The writing shrinks from the largest to the smallest size so that typed lines stay whole.
    public var largestXHeight: Double
    public var smallestXHeight: Double
    public var lineHeight: Double
    public var minimumHeight: Double
    /// 0 is loose, 1 is neat.
    public var neatness: Double

    public init(width: Double = 1000, margin: Double = 80, largestXHeight: Double = 34,
                smallestXHeight: Double = 17, lineHeight: Double = 3.7,
                minimumHeight: Double = 900, neatness: Double = 0.6) {
        self.width = width
        self.margin = margin
        self.largestXHeight = largestXHeight
        self.smallestXHeight = smallestXHeight
        self.lineHeight = lineHeight
        self.minimumHeight = minimumHeight
        self.neatness = neatness
    }
}

/// Lays real letters out as words and lines. The same text, hand, style, seed and attempts
/// always give the same page.
public struct Composer: Sendable {
    public var style: PageStyle

    public init(style: PageStyle = PageStyle()) {
        self.style = style
    }

    private struct Word {
        var index: Int
        var strokes: [[InkPoint]]
        var width: Double
        var gapAfter: Double
    }

    /// - Parameter attempts: how many times each word (by its position in the text) was rewritten.
    public func compose(_ text: String, in hand: Hand, seed: UInt64 = 0, attempts: [Int: Int] = [:]) -> Page {
        var names: [String] = []
        var missing: [Character] = []
        var uses: [Character: Int] = [:]
        var lines: [[Word]] = []

        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var words: [Word] = []
            for part in line.split(whereSeparator: \.isWhitespace) {
                let word = write(String(part), index: names.count, hand: hand, seed: seed,
                                 attempt: attempts[names.count] ?? 0, uses: &uses, missing: &missing)
                names.append(String(part))
                words.append(word)
            }
            lines.append(words)
        }

        let room = style.width - 2 * style.margin
        let widest = lines.map(width).max() ?? 0
        let fitted = widest > 0 ? 0.999 * room / widest : style.largestXHeight
        let scale = min(style.largestXHeight, max(style.smallestXHeight, fitted))
        let rows = lines.flatMap { wrap($0, to: room / scale) }

        var strokes: [PlacedStroke] = []
        var clock = 0.0
        var baseline = style.margin + 2.4 * scale
        var random = SeededRandom(seed: seed &+ 0x51ED)
        let looseness = 1.2 - style.neatness
        for row in rows {
            var x = style.margin + random.next(in: -0.25...0.25) * scale * looseness
            let slope = random.next(in: -0.008...0.008) * looseness
            for word in row {
                for stroke in word.strokes {
                    let first = stroke[0].t
                    let placed = stroke.map { point in
                        let px = x + point.x * scale
                        return InkPoint(x: px, y: baseline + point.y * scale + (px - style.margin) * slope,
                                        t: point.t - first)
                    }
                    let length = min(1.2, max(0.05, placed.last!.t))
                    strokes.append(PlacedStroke(points: placed, word: word.index, start: clock, end: clock + length))
                    clock += length + 0.09
                }
                clock += 0.12
                x += (word.width + word.gapAfter) * scale
            }
            baseline += (row.isEmpty ? 0.75 : 1) * style.lineHeight * scale
        }
        let height = max(style.minimumHeight, baseline + style.margin - 1.5 * scale)
        return Page(size: CGSize(width: style.width, height: height), xHeight: scale,
                    strokes: strokes, words: names, missing: missing)
    }

    private func width(_ line: [Word]) -> Double {
        line.reduce(0) { $0 + $1.width } + line.dropLast().reduce(0) { $0 + $1.gapAfter }
    }

    private func wrap(_ line: [Word], to room: Double) -> [[Word]] {
        var rows: [[Word]] = [[]]
        for word in line {
            if let last = rows.last, !last.isEmpty, width(last + [word]) > room { rows.append([]) }
            rows[rows.count - 1].append(word)
        }
        return rows
    }

    private func write(_ text: String, index: Int, hand: Hand, seed: UInt64, attempt: Int,
                       uses: inout [Character: Int], missing: inout [Character]) -> Word {
        var random = SeededRandom(seed: seed &* 1_000_003 &+ UInt64(index) &* 7919 &+ UInt64(attempt) &* 104_729)
        let looseness = 1.2 - style.neatness
        // A rewritten word gets a little more air between letters, which helps most misreadings.
        let gap = 0.3 + 0.05 * Double(min(attempt, 3))
        var strokes: [[InkPoint]] = []
        var before: Edges?
        var pen = 0.0

        for character in text {
            let versions = hand.versions(of: character)
            guard !versions.isEmpty else {
                if !missing.contains(character) { missing.append(character) }
                continue
            }
            let turn = uses[character, default: Int(seed % 97)]
            uses[character] = turn + 1
            var glyph = versions[(turn + attempt) % versions.count].sized(for: character)

            let size = 1 + random.next(in: -0.05...0.05) * looseness
            let angle = random.next(in: -0.04...0.04) * looseness
            let lift = random.next(in: -0.05...0.05) * looseness
            let left = glyph.minX
            let middle = (glyph.maxX - left) / 2
            glyph.strokes = glyph.strokes.map { stroke in
                stroke.map { point in
                    let x = (point.x - left - middle) * size, y = point.y * size
                    return InkPoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle) + lift,
                                    t: point.t)
                }
            }

            let edges = Edges(glyph)
            if let before { pen += before.distance(to: edges, gap: gap + ("!?".contains(character) ? 0.15 : 0) + random.next(in: -0.03...0.03) * looseness) }
            else { pen = -edges.minX }
            strokes += glyph.strokes.map { $0.map { InkPoint(x: $0.x + pen, y: $0.y, t: $0.t) } }
            before = edges
        }
        let width = strokes.joined().map(\.x).max() ?? 0
        return Word(index: index, strokes: strokes, width: width, gapAfter: 0.95 + random.next(in: -0.12...0.12) * looseness)
    }
}

/// The left and right outline of a letter in thin horizontal bands, so letters are spaced by
/// their shapes and not by the boxes around them.
private struct Edges {
    static let bands = -12...8
    static let bandHeight = 0.25
    var left: [Int: Double] = [:]
    var right: [Int: Double] = [:]
    var minX: Double
    var maxX: Double

    init(_ glyph: Glyph) {
        minX = glyph.minX
        maxX = glyph.maxX
        for stroke in glyph.strokes {
            for (a, b) in zip(stroke, stroke.dropFirst() + stroke.suffix(1)) {
                let steps = max(1, Int(abs(b.y - a.y) / (Self.bandHeight / 2)))
                for step in 0...steps {
                    let part = Double(step) / Double(steps)
                    let x = a.x + (b.x - a.x) * part
                    let raw = Int(((a.y + (b.y - a.y) * part) / Self.bandHeight).rounded(.down))
                    let band = min(Self.bands.upperBound, max(Self.bands.lowerBound, raw))
                    left[band] = min(left[band] ?? x, x)
                    right[band] = max(right[band] ?? x, x)
                }
            }
        }
    }

    /// How far the pen moves on so that the white space between both letters looks like `gap`.
    /// The eye judges the average space between the small-letter lines, not the closest point.
    func distance(to next: Edges, gap: Double) -> Double {
        let core = -4 ... -1
        let depth = 0.3
        let rightMost = core.compactMap { right[$0] }.max() ?? maxX
        let leftMost = core.compactMap { next.left[$0] }.min() ?? next.minX
        let average = core.map { band in
            max(right[band] ?? -.infinity, rightMost - depth) - min(next.left[band] ?? .infinity, leftMost + depth)
        }.reduce(0, +) / Double(core.count)

        // No two parts may come closer than this, at any height.
        var closest = -Double.infinity
        for (band, edge) in right {
            for near in (band - 1)...(band + 1) {
                if let other = next.left[near] { closest = max(closest, edge - other) }
            }
        }
        // Letters may tuck under each other a little ("To"), but never far.
        return max(average + gap, closest + gap * 0.85, maxX - next.minX - 0.4 + gap)
    }
}

/// Small repeatable random numbers (SplitMix64).
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return range.lowerBound + (range.upperBound - range.lowerBound) * Double(z >> 11) / Double(1 << 53)
    }
}
