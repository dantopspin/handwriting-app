import CoreGraphics
import Foundation

public struct PlacedStroke: Sendable, Equatable {
    public var points: [InkPoint]
    /// Its word's position in the text, or `PlacedStroke.noWord` for formulas, drawn lines and tables' lines.
    public var word: Int
    /// The writing line it is on, counted from the top of the page.
    public var row: Int
    /// Seconds from the start of the page, at natural writing speed.
    public var start: Double
    public var end: Double
    /// Line width, compared with the page's pen. More for bold words.
    public var weight = 1.0
    /// The color of a word that has its own, or nil for the page's ink.
    public var ink: String?

    public static let noWord = -1
}

public struct Page: Sendable, Equatable {
    public var size: CGSize
    public var xHeight: Double
    public var strokes: [PlacedStroke]
    public var words: [String]
    /// The height of each writing line, from the top of the page.
    public var baselines: [Double]
    public var lineSpacing: Double
    /// Characters the hand has no version of. They are left out of the page.
    public var missing: [Character]
    /// Drawn beneath the ink.
    public var highlights: [Highlight] = []
    /// Writing lines that stay on one sheet: those of a formula, or of a table.
    public var blocks: [Range<Int>] = []
    /// Every typed line of text, also the empty ones.
    public var lines: [Line] = []
    /// For each word, where it begins and where each of its characters ends, from the left edge of the page.
    public var stops: [Int: [Double]] = [:]
    /// Words too long for one writing line, and where they go on.
    public var turns: [Int: [Turn]] = [:]

    /// How large each writing line is, beside the letters of the page. Lines after the last one have the normal size.
    public var sizes: [Double] = []
    /// The sheets of paper, from the top. Empty for a page that grows with its text.
    public var sheets: [Sheet] = []

    func size(of row: Int) -> Double { sizes.indices.contains(row) ? sizes[row] : 1 }

    public struct Sheet: Sendable, Equatable {
        /// Its writing lines.
        public var rows: Range<Int>
        /// Where it begins on the page.
        public var top: Double
        public var height: Double
        /// The height of its first writing line, from its own top.
        public var first: Double

        public init(rows: Range<Int>, top: Double, height: Double, first: Double) {
            (self.rows, self.top, self.height, self.first) = (rows, top, height, first)
        }
    }

    /// From this character on, a long word stands on another writing line.
    public struct Turn: Sendable, Equatable {
        public var character: Int
        public var row: Int
        public var left: Double
    }

    public struct Line: Sendable, Equatable {
        /// Its writing lines. There is always one.
        public var rows: Range<Int>
        /// Its words, by their position in the text.
        public var words: Range<Int>
        /// Where the pen starts on it.
        public var left: Double
    }

    public var duration: Double { highlights.last?.end ?? strokes.last?.end ?? 0 }
}

public struct PageStyle: Sendable, Equatable {
    public var width: Double
    public var margin: Double
    /// Extra room on the left, for paper with a printed margin.
    public var indent: Double
    /// Room above and below the writing where it is not the same as the margin, for paper with a printed edge.
    public var headroom: Double
    public var left: Double { margin + indent }
    /// The writing shrinks from the largest to the smallest size so that typed lines stay whole.
    public var largestXHeight: Double
    public var smallestXHeight: Double
    public var lineHeight: Double
    public var minimumHeight: Double
    /// An empty line's height, as a part of a full line. Ruled paper needs 1.
    public var emptyLine: Double
    /// 0 is loose, 1 is neat.
    public var neatness: Double
    /// How far the letters lean, for each unit of height: more than 0 to the right. It never moves a word to another place.
    public var slant = 0.0
    /// Letters of a word are tied together where the hand allows it.
    public var isJoined: Bool
    /// How tall a sheet is. Without one, the page grows with its text.
    public var sheetHeight: Double?
    /// Room kept free below the last writing line of a sheet.
    public var footroom = 0.0
    /// The least room below the last line. With it, a page that runs over by a few lines moves a little closer together,
    /// so that nobody gets a second sheet with only a name on it.
    public var tightFootroom: Double?
    /// Between two sheets.
    public var sheetGap = 28.0

    public init(width: Double = 1000, margin: Double = 80, largestXHeight: Double = 34,
                smallestXHeight: Double = 17, lineHeight: Double = 3.7,
                minimumHeight: Double = 900, emptyLine: Double = 0.75, neatness: Double = 0.6, isJoined: Bool = false,
                indent: Double = 0, headroom: Double? = nil) {
        self.width = width
        self.margin = margin
        self.indent = indent
        self.headroom = headroom ?? margin
        self.largestXHeight = largestXHeight
        self.smallestXHeight = smallestXHeight
        self.lineHeight = lineHeight
        self.minimumHeight = minimumHeight
        self.emptyLine = emptyLine
        self.neatness = neatness
        self.isJoined = isJoined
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
        /// Seconds. One letter never takes longer than 1.2, however slowly it was written.
        var longestStroke = 1.2
        /// Where each character ends.
        var stops: [Double] = []
        /// The character that each stroke belongs to.
        var owners: [Int] = []
        /// Characters that hang on the one before them by the same stroke.
        var tied: Set<Int> = []
        /// The first character, when this is the rest of a word that was cut.
        var start = 0

        /// As many characters as there is room for, and what is left. Nil when nothing can be cut off.
        func cut(to room: Double) -> (Word, Word)? {
            let lefts = Dictionary(zip(owners, strokes.map { $0.map(\.x).min() ?? 0 }), uniquingKeysWith: min)
            guard let place = stops.indices.dropFirst().last(where: { stops[$0 - 1] <= room && !tied.contains($0) && lefts[$0] != nil }), let left = lefts[place] else { return nil }
            var head = self, rest = self
            let isHead = owners.map { $0 < place }
            head.strokes = zip(strokes, isHead).filter(\.1).map(\.0)
            head.owners = owners.filter { $0 < place }
            head.stops = Array(stops[..<place])
            head.width = head.strokes.joined().map(\.x).max() ?? 0
            rest.strokes = zip(strokes, isHead).filter { !$0.1 }.map { $0.0.map { InkPoint(x: $0.x - left, y: $0.y, t: $0.t) } }
            rest.owners = owners.filter { $0 >= place }.map { $0 - place }
            rest.stops = stops[place...].map { $0 - left }
            rest.tied = Set(tied.filter { $0 > place }.map { $0 - place })
            rest.width = width - left
            rest.start = start + place
            return (head, rest)
        }
    }

    /// - Parameter attempts: how many times each word (by its position in the text) was rewritten.
    public func compose(_ text: String, in hand: Hand, marks: [Mark] = [], seed: UInt64 = 0, attempts: [Int: Int] = [:]) -> Page {
        compose([.text(text)], in: hand, marks: marks, seed: seed, attempts: attempts)
    }

    /// A typed line before it is cut into rows.
    private struct Line {
        var words: [Word]
        var style = LineStyle.plain
        /// The letters of a title are larger.
        var size = 1.0
        /// The first word is the dot or number of a list, and the rows below it start after it.
        var isItem = false
        /// The size somebody chose, without that of a title.
        var factor = 1.0
    }

    /// Words beside each other, and how far from the left edge they start.
    private struct Row {
        var words: [Word]
        var x = 0.0
        var size = 1.0
        var isTitle = false
        var factor = 1.0
    }

    private enum Written {
        case text([Line])
        case formula(Formula)
        case table([[[Word]]], hasHeader: Bool)
    }

    /// Words are counted through the whole page: text and table cells, not formulas.
    public func compose(_ blocks: [Block], in hand: Hand, marks: [Mark] = [], seed: UInt64 = 0, attempts: [Int: Int] = [:]) -> Page {
        var names: [String] = []
        var missing: [Character] = []
        var uses: [Character: Int] = [:]

        func words(_ line: Substring) -> [Word] {
            line.split(whereSeparator: \.isWhitespace).map { part in
                let word = write(String(part), index: names.count, hand: hand, seed: seed,
                                 attempt: attempts[names.count] ?? 0, uses: &uses, missing: &missing)
                names.append(String(part))
                return word
            }
        }
        let parts: [Written] = blocks.map { block in
            switch block {
            case .text(let text, let styles):
                return .text(text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { index, line in
                    let style = styles.indices.contains(index) ? styles[index] : .plain
                    // Printed lines leave less room for large letters.
                    return Line(words: words(line), style: style, size: (style.isTitle ? (self.style.emptyLine == 1 ? 1.12 : 1.25) : 1) * style.size.factor,
                                isItem: !style.isTitle && StyledText.prefix(of: String(line)) != nil, factor: style.size.factor)
                })
            case .formula(let formula): return .formula(formula)
            case .table(let table):
                let columns = table.rows.map(\.count).max() ?? 0
                return .table(table.rows.map { row in (0..<columns).map { $0 < row.count ? words(row[$0][...]) : [] } }, hasHeader: table.hasHeader)
            }
        }

        let room = style.width - style.left - style.margin
        let widest = parts.flatMap { part -> [Double] in
            guard case .text(let lines) = part else { return [] }
            return lines.map { width($0.words) * $0.size }
        }.max() ?? 0
        let fitted = widest > 0 ? 0.999 * room / widest : style.largestXHeight
        let scale = min(style.largestXHeight, max(style.smallestXHeight, fitted))

        var sheet = lay(parts, style: style, scale: scale, room: room, marks: marks, seed: seed, hand: hand, missing: &missing)
        if let foot = style.tightFootroom, sheet.sheets.count > 1, sheet.lastRows <= 3 {
            // Printed lines stay where they are. Only the foot can be used there.
            for closer in style.emptyLine == 1 ? [1] : [1, 0.96, 0.92, 0.88] {
                // Closer than this, the letters of two lines touch.
                guard closer == 1 || style.lineHeight * closer > 3 else { break }
                var style = style
                style.footroom = min(foot, style.footroom)
                style.lineHeight *= closer
                var again = missing
                let tight = lay(parts, style: style, scale: scale, room: room, marks: marks, seed: seed, hand: hand, missing: &again)
                if tight.sheets.count < sheet.sheets.count { sheet = tight; break }
            }
        }
        let height = sheet.sheets.last.map { $0.top + $0.height } ?? max(style.minimumHeight, sheet.baseline + style.headroom - 1.5 * scale)
        return Page(size: CGSize(width: style.width, height: height), xHeight: scale,
                    strokes: sheet.strokes, words: names, baselines: sheet.baselines,
                    lineSpacing: sheet.style.lineHeight * scale, missing: missing, highlights: sheet.highlights, blocks: sheet.blocks, lines: sheet.lines, stops: sheet.stops, turns: sheet.turns,
                    sizes: sheet.sizes, sheets: sheet.sheets)
    }

    private func lay(_ parts: [Written], style: PageStyle, scale: Double, room: Double, marks: [Mark], seed: UInt64, hand: Hand, missing: inout [Character]) -> Sheet {
        var sheet = Sheet(style: style, scale: scale, room: room, marks: marks, seed: seed)
        for (number, part) in parts.enumerated() {
            switch part {
            case .text(let lines):
                for (index, line) in lines.enumerated() {
                    // An empty line that only begins a sheet gives its place to the table or formula after it.
                    let isOnlyBreak = line.style.startsPage && line.words.isEmpty && index == lines.count - 1 && number < parts.count - 1
                    sheet.add(line: rows(of: line, room: room / scale), startsPage: line.style.startsPage, takesRoom: !isOnlyBreak)
                }
            case .formula(let formula):
                sheet.add(formula, hand: hand, missing: &missing)
            case .table(let cells, let hasHeader):
                sheet.add(cells, hasHeader: hasHeader, isLast: number == parts.count - 1, wrap: wrap, width: width)
            }
        }
        sheet.highlight()
        sheet.close()
        return sheet
    }

    /// The page while it is being filled from the top.
    private struct Sheet {
        let style: PageStyle
        let scale: Double
        let room: Double
        let marks: [Mark]
        let seed: UInt64
        let looseness: Double
        var random: SeededRandom
        var strokes: [PlacedStroke] = []
        var highlights: [Highlight] = []
        var baselines: [Double] = []
        var blocks: [Range<Int>] = []
        var placed: [PlacedWord] = []
        var lines: [Page.Line] = []
        var stops: [Int: [Double]] = [:]
        var turns: [Int: [Page.Turn]] = [:]
        var clock = 0.0
        /// Where the next line will be written.
        var baseline: Double
        private var cells = 0
        private(set) var sizes: [Double] = []
        private(set) var sheets: [Page.Sheet] = []
        private var top = 0.0
        /// The first writing line of this sheet.
        private var firstRow = 0
        /// Empty lines at the top of a sheet that began by itself would only look like a mistake.
        private var skipsEmpty = false

        init(style: PageStyle, scale: Double, room: Double, marks: [Mark], seed: UInt64) {
            (self.style, self.scale, self.room, self.marks, self.seed) = (style, scale, room, marks, seed)
            looseness = 1.2 - style.neatness
            random = SeededRandom(seed: seed &+ 0x51ED)
            baseline = style.headroom + 2.4 * scale
        }

        /// How many lines the last sheet has.
        var lastRows: Int { sheets.last?.rows.count ?? 0 }

        /// Nothing is written on this sheet yet.
        private var isFresh: Bool { abs(baseline - top - style.headroom - 2.4 * scale) < 0.001 }
        /// The lowest place for a writing line on this sheet.
        private var lowest: Double { style.sheetHeight.map { top + $0 - style.footroom } ?? .infinity }
        /// How many lines fit on an empty sheet.
        private var capacity: Int {
            guard let height = style.sheetHeight else { return .max }
            return max(1, Int((height - style.footroom - style.headroom - 2.4 * scale) / line) + 1)
        }

        mutating func close() {
            guard let height = style.sheetHeight else { return }
            sheets.append(Page.Sheet(rows: firstRow..<baselines.count, top: top, height: height,
                                     first: baselines.count == firstRow ? style.headroom + 2.4 * scale : baselines[firstRow] - top))
        }

        private mutating func startSheet() {
            guard let height = style.sheetHeight else { return }
            close()
            top += height + style.sheetGap
            firstRow = baselines.count
            baseline = top + style.headroom + 2.4 * scale
        }

        private var line: Double { style.lineHeight * scale }
        /// Ruled and squared paper: everything keeps to the printed lines.
        private var isRuled: Bool { style.emptyLine == 1 }

        /// Lines of the page's own unevenness, so they never change where the letters go.
        private func drawing(_ number: Int) -> FormulaPen {
            FormulaPen(hand: Hand(), neatness: style.neatness, seed: seed &* 613 &+ UInt64(number) &* 7927 &+ 17)
        }

        mutating func add(line rows: [Row], startsPage: Bool = false, takesRoom: Bool = true) {
            if startsPage, !isFresh { startSheet(); skipsEmpty = false }
            let first = baselines.count, word = rows.first?.words.first?.index ?? lines.last?.words.upperBound ?? 0
            let place = baseline
            add(rows: rows)
            if !takesRoom { baseline = place }
            lines.append(Page.Line(rows: first..<baselines.count, words: word..<(rows.last { !$0.words.isEmpty }?.words.last.map { $0.index + 1 } ?? word), left: style.left + (rows.first?.x ?? 0) * scale))
        }

        private mutating func add(rows: [Row]) {
            for row in rows {
                /// Large letters need more room above them: a whole line on printed ones.
                func above() -> Double {
                    if row.factor > 1, isRuled, !isFresh { return line }
                    return row.factor > 1 || !isRuled && !isFresh ? (row.factor - 1) * 2.3 * scale : 0
                }
                if !isFresh, baseline + above() > lowest + 0.01 { startSheet(); skipsEmpty = true }
                if !row.words.isEmpty { skipsEmpty = false }
                baseline += above()
                let number = baselines.count
                baselines.append(baseline)
                sizes.append(row.size)
                let x = style.left + random.next(in: -0.25...0.25) * scale * looseness
                let slope = random.next(in: -0.008...0.008) * looseness
                let first = placed.count
                write(row.words, x: x + row.x * scale, slope: slope, row: number, cell: 0, size: row.size)
                if row.isTitle { drawTitleLine(under: Array(placed[first...]), size: row.size) }
                drawLines(on: Array(placed[first...]))
                if skipsEmpty { continue }
                baseline += (row.words.isEmpty ? style.emptyLine : 1) * line + (isRuled ? 0 : (row.factor - 1) * 1.05 * scale)
            }
        }

        private mutating func write(_ words: [Word], x: Double, slope: Double, row: Int, cell: Int, size: Double = 1, isHeavy: Bool = false) {
            var x = x
            let scale = scale * size
            for word in words {
                let ink = marks.lazy.compactMap { mark in if case .ink(let name) = mark.kind, mark.words.contains(word.index) { name } else { nil } }.first
                let isBold = isHeavy || marks.contains { $0.kind == .bold && $0.words.contains(word.index) }
                for stroke in word.strokes {
                    let first = stroke[0].t
                    let placed = stroke.map { point in
                        let px = x + point.x * scale
                        return InkPoint(x: px - point.y * scale * style.slant, y: baseline + point.y * scale + (px - style.left) * slope,
                                        t: point.t - first)
                    }
                    let length = min(word.longestStroke, max(0.05, placed.last!.t))
                    strokes.append(PlacedStroke(points: placed, word: word.index, row: row, start: clock, end: clock + length, weight: (isBold ? 1.75 : 1) * size.squareRoot(), ink: ink))
                    clock += length + 0.09
                }
                clock += 0.12
                let left = word.strokes.joined().map(\.x).min() ?? 0
                let ends = word.stops.map { x + $0 * scale }
                if word.start > 0 {
                    turns[word.index, default: []].append(Page.Turn(character: word.start, row: row, left: x + left * scale))
                    stops[word.index, default: []] += ends
                } else { stops[word.index] = [x + left * scale] + ends }
                placed.append(PlacedWord(index: word.index, row: row, cell: cell, left: x + left * scale, right: x + word.width * scale,
                                         baseline: baseline + (x - style.left) * slope))
                x += (word.width + word.gapAfter) * scale
            }
        }

        private mutating func draw(_ points: [InkPoint], row: Int, weight: Double = 1) {
            let first = points[0].t, length = max(0.05, points[points.count - 1].t - first)
            strokes.append(PlacedStroke(points: points.map { InkPoint(x: $0.x, y: $0.y, t: $0.t - first) }, word: PlacedStroke.noWord,
                                        row: row, start: clock, end: clock + length, weight: weight))
            clock += length + 0.09
        }

        private mutating func drawTitleLine(under words: [PlacedWord], size: Double) {
            guard let first = words.first, let last = words.last else { return }
            var pen = drawing(first.index &* 41 &+ first.row &+ 12_000)
            let y = 0.55 * size + pen.random.next(in: 0...0.1)
            draw(pen.line(from: (first.left / scale - 0.1, first.baseline / scale + y), to: (last.right / scale + 0.3, last.baseline / scale + y - 0.05)).map(sized), row: first.row)
        }

        /// Underlines and crosses out what was just written, as soon as the line is finished.
        private mutating func drawLines(on words: [PlacedWord]) {
            for mark in marks where mark.kind == .underline || mark.kind == .crossOut {
                let isUnder = mark.kind == .underline
                for run in MarkedRun.runs(of: mark.words, in: words) {
                    var pen = drawing(mark.words.lowerBound &* 31 &+ run.row &+ (isUnder ? 0 : 9000))
                    let y = (isUnder ? 0.5 + pen.random.next(in: 0...0.12) : pen.random.next(in: -0.52 ... -0.4)) * sizes[run.row]
                    // A line through words goes up a little, the way a hand pulls it.
                    let rise = isUnder ? 0.04 : 0.1
                    draw(pen.line(from: (run.left / scale - 0.15, run.from / scale + y), to: (run.right / scale + 0.25, run.to / scale + y - rise)).map(sized), row: run.row)
                }
            }
        }

        private func sized(_ point: InkPoint) -> InkPoint { InkPoint(x: point.x * scale, y: point.y * scale, t: point.t) }

        /// The highlighter comes last, when all ink is dry.
        mutating func highlight() {
            clock = (strokes.last?.end ?? 0) + 0.4
            for mark in marks {
                guard case .highlight(let color) = mark.kind else { continue }
                for run in MarkedRun.runs(of: mark.words, in: placed) {
                    var pen = drawing(mark.words.lowerBound &* 37 &+ run.row &+ 5000)
                    let points = pen.line(from: (run.left / scale - 0.12, run.from / scale - 0.6 * sizes[run.row]), to: (run.right / scale + 0.15, run.to / scale - 0.6 * sizes[run.row])).map(sized)
                    let length = points[points.count - 1].t
                    highlights.append(Highlight(points: points, width: 1.95 * scale * sizes[run.row], color: color, row: run.row, start: clock, end: clock + length))
                    clock += length + 0.25
                }
            }
        }

        mutating func add(_ formula: Formula, hand: Hand, missing: inout [Character]) {
            let size = 1.12 * scale
            var pen = FormulaPen(hand: hand, neatness: style.neatness, seed: seed &* 613 &+ UInt64(baselines.count) &* 7919 &+ 3)
            let start = baselines.count
            let pieces = pen.lines(of: formula, room: room / size - 1)
            // A formula is not cut, unless it is taller than a sheet.
            let needed = pieces.reduce(0) { $0 + max(0, -$1.top * size - 1.8 * scale) + max(0, $1.bottom * size - scale) + (isRuled ? 1.7 : 1) * line } - line
            if !isFresh, baseline + needed > lowest, needed < Double(capacity) * line { startSheet() }
            skipsEmpty = false
            for piece in pieces {
                let room = max(0, -piece.top * size - 2.3 * scale) + max(0, piece.bottom * size - scale)
                if !isFresh, baseline + room > lowest + 0.01 { startSheet() }
                // A normal line has 2.3 above it and 1 below. A tall formula takes more, in whole lines on ruled paper.
                var above = max(0, -piece.top * size - 2.3 * scale)
                let below = max(0, piece.bottom * size - scale)
                // Nothing touches the line above it.
                if !isRuled, above > 0, !isFresh { above += 0.5 * scale }
                // Letters may reach a little over a printed line, as they do in any notebook.
                let whole = max(0, ((above + below) / line - 0.3).rounded(.up)) * line
                // Printed lines are counted from the first line of writing.
                let before = !isRuled ? above : whole == 0 ? 0 : isFresh ? (above / line - 0.02).rounded(.up) * line : above + max(0, whole - above - below) / 2
                let row = baselines.count, y = baseline + before
                baselines.append(y)
                sizes.append(1)
                for stroke in piece.strokes {
                    let first = stroke[0].t
                    draw(stroke.map { InkPoint(x: style.left + (0.6 + $0.x) * size, y: y + $0.y * size, t: $0.t - first) }, row: row)
                }
                clock += 0.12
                baseline += (isRuled ? max(whole, before) : above + below) + line
            }
            for character in pen.missing where !missing.contains(character) { missing.append(character) }
            if baselines.count > start { blocks.append(start..<baselines.count) }
        }

        /// - Parameter isLast: nothing follows, so no line is left free below the table.
        mutating func add(_ table: [[[Word]]], hasHeader: Bool, isLast: Bool, wrap: ([Word], Double) -> [[Word]], width: ([Word]) -> Double) {
            guard let columns = table.first?.count, columns > 0 else { return }
            let pad = 0.75
            let natural = (0..<columns).map { column in max(1.2, table.map { width($0[column]) }.max() ?? 0) }
            let free = room / scale, smallest = 0.3
            var narrowest = (0..<columns).map { column in max(1.2, table.flatMap { $0[column].map(\.width) }.max() ?? 0) }
            let most = free / smallest - (2 * pad + 0.02) * Double(columns)
            // Where even the smallest letters run off the paper, the longest words are cut.
            if narrowest.reduce(0, +) > most { narrowest = narrowest.map { max(1.2, min($0, most / Double(columns))) } }
            let needed = narrowest.reduce(0, +)
            let wish = zip(natural, narrowest).map { $0 - $1 }, wishes = wish.reduce(0, +)
            func widths(_ size: Double) -> [Double] {
                let spare = max(0, free / size - needed - 2 * pad * Double(columns))
                return zip(narrowest, wish).map { ($0 + $1 * (wishes > 0 ? min(1, spare / wishes) : 0) + 0.02 + 2 * pad) * size }
            }
            func cellRows(_ size: Double) -> [[[[Word]]]] {
                let widths = widths(size)
                return table.map { row in row.enumerated().map { column, words in wrap(words, widths[column] / size - 2 * pad + 0.01) } }
            }
            func lines(_ size: Double) -> Int { cellRows(size).reduce(0) { $0 + max(1, $1.map(\.count).max() ?? 1) } }
            // People write a little smaller in a table when that saves lines. Only a table too wide
            // for its longest words is written smaller than that.
            let largest = min(1, max(smallest, free / (needed + (2 * pad + 0.02) * Double(columns))))
            let size = [1, 0.92, 0.85, 0.78].filter { $0 < largest }.reduce(largest) { lines($1) < lines($0) ? $1 : $0 }
            let columnWidths = widths(size)
            var edges = [style.left / scale]
            for width in columnWidths { edges.append(edges[edges.count - 1] + width) }

            if !isRuled && !isFresh { baseline += 0.35 * line }
            skipsEmpty = false
            let cellRows = cellRows(size)
            let heights = cellRows.map { row in max(1, row.map(\.count).max() ?? 1) }
            // Very long tables are cut into parts that fit on a sheet.
            let tallest = min(14, capacity)
            var from = 0
            while from < table.count {
                var to = from, lines = 0
                while to < table.count, to == from || lines + heights[to] <= tallest { lines += heights[to]; to += 1 }
                let isCut = !isFresh && baseline + Double(lines - 1) * line > lowest + 0.01
                if isCut { startSheet() }
                let start = baselines.count, top = baseline / scale - 2.3, step = style.lineHeight
                var pen = drawing(start &+ 9000)
                var y = top, row = start
                for number in from...to {
                    let out = pen.random.next(in: 0.05...0.3), over = pen.random.next(in: 0.05...0.35)
                    if number > from || from == 0 || isCut {
                        draw(pen.line(from: (edges[0] - out, y), to: (edges[columns] + over, y + pen.random.next(in: -0.08...0.08))).map(sized), row: min(row, start + lines - 1))
                    }
                    if number < to { y += Double(heights[number]) * step; row += heights[number] }
                }
                for x in edges {
                    let out = pen.random.next(in: 0.05...0.3), lean = pen.random.next(in: -0.1...0.1)
                    draw(pen.line(from: (x + lean, top - (from == 0 ? out : 0)), to: (x - lean, y + pen.random.next(in: 0.05...0.3))).map(sized), row: start)
                }
                for number in from..<to {
                    let first = placed.count, firstLine = baseline, firstRow = baselines.count
                    for line in 0..<heights[number] { baselines.append(firstLine + Double(line) * self.line); sizes.append(1) }
                    for (column, lines) in cellRows[number].enumerated() {
                        cells += 1
                        for (line, words) in lines.enumerated() {
                            baseline = firstLine + Double(line) * self.line
                            write(words, x: (edges[column] + pad * size) * scale + pen.random.next(in: -0.1...0.1) * scale * looseness, slope: 0,
                                  row: firstRow + line, cell: cells, size: size, isHeavy: hasHeader && number == 0)
                        }
                    }
                    baseline = firstLine + Double(heights[number]) * self.line
                    drawLines(on: Array(placed[first...]))
                }
                blocks.append(start..<baselines.count)
                from = to
            }
            if !isLast { baseline += (isRuled ? 1 : 0.4) * line }
        }
    }

    private func width(_ line: [Word]) -> Double {
        line.reduce(0) { $0 + $1.width } + line.dropLast().reduce(0) { $0 + $1.gapAfter }
    }

    private func rows(of line: Line, room: Double) -> [Row] {
        let room = room / line.size
        let hang = line.isItem && line.style.alignment == .left && line.words.count > 1 ? line.words[0].width + line.words[0].gapAfter : 0
        return wrap(line.words, to: room, hang: hang).enumerated().map { number, words in
            let left = switch line.style.alignment {
            case .left: number == 0 ? 0 : hang
            case .middle: max(0, room - width(words)) / 2
            case .right: max(0, room - width(words))
            }
            return Row(words: words, x: left * line.size, size: line.size, isTitle: line.style.isTitle, factor: line.factor)
        }
    }

    private func wrap(_ line: [Word], to room: Double) -> [[Word]] { wrap(line, to: room, hang: 0) }

    /// - Parameter hang: how much shorter every row after the first one is.
    private func wrap(_ line: [Word], to room: Double, hang: Double) -> [[Word]] {
        var rows: [[Word]] = [[]]
        for word in line {
            // A word longer than a whole line begins right after the dot or number of its list.
            let isBesideSign = hang > 0 && rows.count == 1 && rows[0].count == 1 && word.width > room - hang
            if let last = rows.last, !last.isEmpty, !isBesideSign, width(last + [word]) > room - (rows.count > 1 ? hang : 0) { rows.append([]) }
            var word = word
            // Without a hyphen, which would be wrong in a web address.
            while word.width > room - (rows.count > 1 || isBesideSign ? hang : 0), let (head, rest) = word.cut(to: room - (rows.count > 1 || isBesideSign ? hang : 0)) {
                rows[rows.count - 1].append(head)
                rows.append([])
                word = rest
            }
            rows[rows.count - 1].append(word)
        }
        return rows
    }

    private func write(_ text: String, index: Int, hand: Hand, seed: UInt64, attempt: Int,
                       uses: inout [Character: Int], missing: inout [Character]) -> Word {
        var random = SeededRandom(seed: seed &* 1_000_003 &+ UInt64(index) &* 7919 &+ UInt64(attempt) &* 104_729)
        let looseness = 1.2 - style.neatness
        // The dot of a list is pressed down by the pen, whatever the hand.
        if text == "•" {
            let x = 0.16 + random.next(in: -0.04...0.04) * looseness, y = -0.45 + random.next(in: -0.08...0.08) * looseness
            let dot = (0...8).map { InkPoint(x: x + 0.1 * cos(Double($0) * 0.9), y: y + 0.1 * sin(Double($0) * 0.9), t: Double($0) * 0.015) }
            return Word(index: index, strokes: [dot], width: 0.36, gapAfter: 0.6, stops: [0.36])
        }
        // A rewritten word gets a little more air between letters, which helps most misreadings.
        let gap = 0.3 + 0.05 * Double(min(attempt, 3))
        // A word that stays hard to read after three joined tries is written with separate letters.
        let isJoined = style.isJoined && attempt < 3
        var strokes: [[InkPoint]] = []
        var before: Edges?
        var last: Character = " "
        var marks: [[InkPoint]] = []
        var canContinue = false
        var joins = 0
        var pen = 0.0, lastPen = 0.0, origin = 0.0
        var stops: [Double] = []
        var owners: [Int] = [], markOwners: [Int] = [], tied: Set<Int> = []

        for character in text {
            let versions = hand.versions(of: character)
            guard !versions.isEmpty else {
                if !missing.contains(character) { missing.append(character) }
                stops.append(stops.last ?? 0)
                continue
            }
            let turn = uses[character, default: Int(seed % 97)]
            uses[character] = turn + 1
            let version = versions[(turn + attempt) % versions.count]
            var glyph = hand.sized(version, for: character)

            let size = 1 + random.next(in: -0.05...0.05) * looseness
            // Letters that touch may only move a little, or the joins come apart.
            let calm = hand.spacing?.isJoined == true ? 0.4 : 1
            let angle = random.next(in: -0.04...0.04) * looseness * calm
            let lift = random.next(in: -0.05...0.05) * looseness * calm
            let left = glyph.minX
            let middle = (glyph.maxX - left) / 2
            glyph.strokes = glyph.strokes.map { stroke in
                stroke.map { point in
                    let x = (point.x - left - middle) * size, y = point.y * size
                    return InkPoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle) + lift,
                                    t: point.t)
                }
            }

            var edges = Edges(glyph)
            if let spacing = hand.spacing {
                // The font's own spacing, with a little more air where two parts would touch by accident.
                if let before {
                    pen = origin + (left + middle) * size
                    let air = "!?:;".contains(character) ? 0.28 : spacing.isJoined ? -.infinity : 0.1
                    let crowded = lastPen + before.closest(to: edges, in: Edges.bands) + air - pen
                    if crowded > 0 { pen += crowded; origin += crowded }
                } else {
                    pen = -edges.minX
                    origin = pen - (left + middle) * size
                }
                origin += spacing.advance(of: character, glyph: version) * size + 0.02 * Double(min(attempt, 3))
                strokes += glyph.strokes.map { $0.map { InkPoint(x: $0.x + pen, y: $0.y, t: $0.t) } }
                owners += glyph.strokes.map { _ in stops.count }
                (before, last, lastPen) = (edges, character, pen)
                stops.append(pen + edges.maxX)
                continue
            }
            if let before, "'\"".contains(character) || "'\"".contains(last) {
                // An apostrophe has its own place: nothing tucks under it.
                pen += before.maxX - edges.minX + gap * 0.6
            } else if let before { pen += before.distance(to: edges, gap: gap + ("!?".contains(character) ? 0.15 : 0) + random.next(in: -0.03...0.03) * looseness) }
            else { pen = -edges.minX }
            guard isJoined else {
                strokes += glyph.strokes.map { $0.map { InkPoint(x: $0.x + pen, y: $0.y, t: $0.t) } }
                owners += glyph.strokes.map { _ in stops.count }
                before = edges
                last = character
                stops.append(pen + edges.maxX)
                continue
            }

            var letter = Joinable(glyph.paced, character: character)
            let isTied = canContinue && letter.entry != nil
            if isTied, let end = strokes.last?.last, let before {
                letter = letter.continuing(from: end)
                edges = Edges(Glyph(strokes: letter.body + letter.marks))
                let air = 0.42 + 0.08 * Double(min(attempt, 3)) + random.next(in: -0.04...0.04) * looseness
                pen = max(letter.advance(from: end, gap: air), lastPen + before.closest(to: edges) + 0.1,
                          lastPen + before.closest(to: edges, in: -4 ... -3) + 0.32)
            }
            letter.body = letter.body.map { $0.map { InkPoint(x: $0.x + pen, y: $0.y, t: $0.t) } }
            marks += letter.marks.map { $0.map { InkPoint(x: $0.x + pen, y: $0.y, t: $0.t) } }
            markOwners += letter.marks.map { _ in stops.count }
            if isTied, let line = strokes.popLast() {
                let bridge = letter.join(from: line)
                let start = (bridge.last?.t ?? line[line.count - 1].t) + 0.01 - letter.body[0][0].t
                strokes.append(line + bridge + letter.body[0].map { InkPoint(x: $0.x, y: $0.y, t: $0.t + start) })
                strokes += letter.body.dropFirst()
                owners += letter.body.dropFirst().map { _ in stops.count }
                tied.insert(stops.count)
                joins += 1
            } else {
                strokes += letter.body
                owners += letter.body.map { _ in stops.count }
            }
            canContinue = letter.canLeave
            lastPen = pen
            last = character
            before = edges
            stops.append(pen + edges.maxX)
        }
        strokes += marks
        owners += markOwners
        let width = strokes.joined().map(\.x).max() ?? 0
        return Word(index: index, strokes: strokes, width: width, gapAfter: 0.95 + random.next(in: -0.12...0.12) * looseness,
                    longestStroke: 1.2 * Double(joins + 1) + 0.3 * Double(joins), stops: stops, owners: owners, tied: tied)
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

    /// How far the next letter must move so that the parts above and below the join don't touch.
    /// With `bands`, only at those heights.
    func closest(to next: Edges, in bands: ClosedRange<Int>? = nil) -> Double {
        var closest = -Double.infinity
        for (band, edge) in right where bands?.contains(band) ?? !(-5...0).contains(band) {
            for near in (band - 1)...(band + 1) {
                if let other = next.left[near] { closest = max(closest, edge - other) }
            }
        }
        return closest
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
