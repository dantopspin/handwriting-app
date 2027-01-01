import Foundation

// Excel and PowerPoint files from before 2007, after Microsoft's public descriptions MS-XLS and MS-PPT.

/// An ".xls" file is a long row of small records: a number for its kind, its length, and its contents.
nonisolated enum OldSheetFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        guard let disk = OldDisk(data) else { throw TextImport.Problem.unreadable }
        guard !disk.isLocked else { throw TextImport.Problem.locked }
        // Excel 5 and 95 call it "Book", and write one byte for each letter.
        guard let book = disk.file(named: "Workbook") ?? disk.file(named: "Book") else { throw TextImport.Problem.unreadable }
        var reader = Reader(book: Data(book))
        return try reader.read()
    }

    private struct Record { let kind: Int, from: Int, size: Int }

    private struct Reader {
        let book: Data
        private var isWide = true, isFrom1904 = false, encoding = String.Encoding.windowsCP1252
        private var words: [String] = [], codes: [Int: String] = [:], formats: [Int] = []

        init(book: Data) { self.book = book }

        private func record(at: Int) -> Record? {
            guard let kind = book.number(at, 2), let size = book.number(at + 2, 2), at + 4 + size <= book.count else { return nil }
            return Record(kind: kind, from: at + 4, size: size)
        }

        mutating func read() throws -> [PagePart.Content] {
            guard let first = record(at: 0), first.kind == 0x809, let version = book.number(4, 2) else { throw TextImport.Problem.unreadable }
            isWide = version >= 0x600
            var at = 0, sheets: [(name: String, at: Int)] = []
            while let next = record(at: at), next.kind != 0x0A {
                let from = next.from
                at = from + next.size
                switch next.kind {
                case 0x2F: throw TextImport.Problem.locked
                case 0x42: if let page = book.number(from, 2), page != 1200 { encoding = Self.encoding(page) }
                case 0x22: isFrom1904 = book.number(from, 2) == 1
                case 0x41E: if next.size > 4, let id = book.number(from, 2) { codes[id] = text(at: from + 2, lengthOf: isWide ? 2 : 1, end: at) }
                case 0xE0: formats.append(book.number(from + 2, 2) ?? 0)
                case 0x85:
                    // Hidden sheets, charts and macros stay out.
                    if let place = book.number(from, 4), book.number(from + 4, 1).map({ $0 & 3 }) == 0, book.number(from + 5, 1) == 0 { sheets.append((text(at: from + 6, lengthOf: 1, end: at), place)) }
                case 0xFC:
                    var pieces = [from..<at]
                    while let more = record(at: at), more.kind == 0x3C { pieces.append(more.from..<more.from + more.size); at = more.from + more.size }
                    words = shared(pieces)
                default: break
                }
            }
            let styles = formats.map { SheetFile.style($0, codes: codes) }
            return SheetFile.contents(sheets.map { ($0.name, rows(at: $0.at, styles: styles)) })
        }

        private static func encoding(_ page: Int) -> String.Encoding {
            // 32768 and 32769 are old names for the Mac and for Western Europe.
            let code = CFStringConvertWindowsCodepageToEncoding(UInt32(page))
            return page == 32768 || page == 10000 ? .macOSRoman : code == kCFStringEncodingInvalidId ? .windowsCP1252 : .init(rawValue: CFStringConvertEncodingToNSStringEncoding(code))
        }

        /// A text that is not cut in two.
        private func text(at: Int, lengthOf size: Int, end: Int) -> String {
            guard let count = book.number(at, size) else { return "" }
            let from = at + size
            guard isWide else { return String(data: book[min(from, end)..<min(from + count, end)], encoding: encoding) ?? "" }
            guard let flags = book.number(from, 1) else { return "" }
            return letters(from + 1 + (flags & 8 != 0 ? 2 : 0) + (flags & 4 != 0 ? 4 : 0), count, isDouble: flags & 1 != 0, end: end)
        }

        private func letters(_ from: Int, _ count: Int, isDouble: Bool, end: Int) -> String {
            let step = isDouble ? 2 : 1, most = max(0, min(count, (end - from) / step))
            return String(decoding: (0..<most).map { UInt16(book.number(from + $0 * step, step) ?? 0) }, as: UTF16.self)
        }

        /// The words of all cells. They go on from one record to the next, and can be cut inside a word.
        private func shared(_ pieces: [Range<Int>]) -> [String] {
            var piece = 0, at = pieces[0].lowerBound + 8, all: [String] = []
            func skip(_ count: Int) {
                var left = count
                while piece < pieces.count, left > 0 {
                    let here = min(left, pieces[piece].upperBound - at)
                    at += here; left -= here
                    if left > 0 { piece += 1; if piece < pieces.count { at = pieces[piece].lowerBound } }
                }
            }
            func number(_ size: Int) -> Int? {
                if piece < pieces.count, at >= pieces[piece].upperBound { piece += 1; if piece < pieces.count { at = pieces[piece].lowerBound } }
                guard piece < pieces.count, at + size <= pieces[piece].upperBound else { return nil }
                defer { at += size }
                return book.number(at, size)
            }
            let total = book.number(pieces[0].lowerBound + 4, 4) ?? 0
            while all.count < min(total, 1_000_000), var left = number(2), var flags = number(1) {
                let runs = flags & 8 != 0 ? number(2) ?? 0 : 0, extra = flags & 4 != 0 ? number(4) ?? 0 : 0
                var word: [UInt16] = []
                while left > 0, piece < pieces.count {
                    let step = flags & 1 + 1, here = min(left, (pieces[piece].upperBound - at) / step)
                    for _ in 0..<here { word.append(UInt16(book.number(at, step) ?? 0)); at += step }
                    left -= here
                    // The rest of a word says again how it is written.
                    if left > 0 { piece += 1; if piece < pieces.count { at = pieces[piece].lowerBound; flags = number(1) ?? 0 } }
                }
                all.append(String(decoding: word, as: UTF16.self).oneLine)
                skip(runs * 4 + extra)
            }
            return all
        }

        private func rows(at start: Int, styles: [SheetFile.Style]) -> [[String]] {
            var at = start, depth = 0, cells: [Int: [Int: String]] = [:], hidden: Set<Int> = [], waiting: (row: Int, column: Int)?
            func put(_ row: Int, _ column: Int, _ text: String) { if column < 200, row < 65_536, cells.count < 2000 || cells[row] != nil, !text.isEmpty { cells[row, default: [:]][column] = text } }
            func number(_ value: Double?, _ style: Int) -> String {
                guard let value, value.isFinite else { return "" }
                return SheetFile.words(value, as: styles.indices.contains(style) ? styles[style] : .general, isFrom1904: isFrom1904)
            }
            func double(_ at: Int) -> Double? { book.number(at, 4).flatMap { low in book.number(at + 4, 4).map { Double(bitPattern: UInt64($0) << 32 | UInt64(low)) } } }
            /// A number in four bytes: a whole one, or the first half of a longer one, and perhaps a hundred times too large.
            func short(_ at: Int) -> Double? {
                guard let bits = book.number(at, 4) else { return nil }
                let value = bits & 2 != 0 ? Double(Int32(bitPattern: UInt32(bits)) >> 2) : Double(bitPattern: UInt64(bits & ~3) << 32)
                return bits & 1 != 0 ? value / 100 : value
            }
            while let next = record(at: at) {
                let from = next.from
                at = from + next.size
                // A chart in a sheet is a small file of its own.
                if next.kind == 0x809 { depth += 1; continue }
                if next.kind == 0x0A { depth -= 1; if depth <= 0 { break }; continue }
                guard depth == 1, next.size >= 4, let row = book.number(from, 2), let column = book.number(from + 2, 2) else { continue }
                let style = book.number(from + 4, 2).map { $0 } ?? 0
                switch next.kind {
                case 0x208: if next.size >= 14, let flags = book.number(from + 12, 2), flags & 0x20 != 0 { hidden.insert(row) }
                case 0xFD: if let word = book.number(from + 6, 4), words.indices.contains(word) { put(row, column, words[word]) }
                case 0x204, 0xD6: put(row, column, text(at: from + 6, lengthOf: 2, end: at).oneLine)
                case 0x203: put(row, column, number(double(from + 6), style))
                case 0x27E: put(row, column, number(short(from + 6), style))
                case 0xBD: for index in 0..<max(0, (next.size - 6) / 6) { put(row, column + index, number(short(from + 6 + index * 6), book.number(from + 4 + index * 6, 2) ?? 0)) }
                case 0x205: if book.number(from + 7, 1) == 0, book.number(from + 6, 1) == 1 { put(row, column, "✓") }
                case 0x06:
                    // The result of a formula: a number, or a sign of what else it is.
                    waiting = nil
                    guard next.size >= 14 else { break }
                    if book.number(from + 12, 2) != 0xFFFF { put(row, column, number(double(from + 6), style)) } else if book.number(from + 6, 1) == 0 { waiting = (row, column) } else if book.number(from + 6, 1) == 1, book.number(from + 8, 1) == 1 { put(row, column, "✓") }
                case 0x207: if let cell = waiting { put(cell.row, cell.column, text(at: from, lengthOf: 2, end: at).oneLine); waiting = nil }
                default: break
                }
            }
            return SheetFile.tidy(cells.keys.sorted().filter { !hidden.contains($0) }.map { row in
                let cells = cells[row]!
                return (0...(cells.keys.max() ?? 0)).map { cells[$0] ?? "" }
            })
        }
    }
}

/// A ".ppt" file is made of records inside records. Each time it was saved, the changes were only added at its end.
nonisolated enum OldSlidesFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        guard let disk = OldDisk(data) else { throw TextImport.Problem.unreadable }
        guard !disk.isLocked else { throw TextImport.Problem.locked }
        guard let file = disk.file(named: "PowerPoint Document").map({ Data($0) }), let user = disk.file(named: "Current User").map({ Data($0) }) else { throw TextImport.Problem.unreadable }
        guard user.number(12, 4) != 0xF3D1_C4DF else { throw TextImport.Problem.locked }
        return try Reader(file: file).read(from: user.number(16, 4) ?? 0)
    }

    private struct Record { let kind: Int, number: Int, from: Int, end: Int, isBox: Bool }
    private enum Place { case title, list, other }
    private struct Words { var place = Place.other, text = "", dots: [Bool?] = [] }
    private struct Box { var left = 0, top = 0, words = Words() }

    private struct Reader {
        let file: Data

        private func record(at: Int, end: Int) -> Record? {
            guard let head = file.number(at, 2), let kind = file.number(at + 2, 2), let size = file.number(at + 4, 4), at + 8 + size <= end else { return nil }
            return Record(kind: kind, number: head >> 4, from: at + 8, end: at + 8 + size, isBox: head & 0xF == 0xF)
        }

        private func inside(_ record: Record) -> [Record] {
            guard record.isBox || record.kind == 0xF00D else { return [] }
            var all: [Record] = [], at = record.from
            while let next = self.record(at: at, end: record.end) { all.append(next); at = next.end }
            return all
        }

        func read(from start: Int) throws -> [PagePart.Content] {
            // The newest place of each part comes first.
            var places: [Int: Int] = [:], edit = start, document: Int?, seen: Set<Int> = []
            while seen.insert(edit).inserted, let last = record(at: edit, end: file.count), last.kind == 0xFF5 {
                if last.end - last.from >= 32, let key = file.number(last.from + 28, 4), key != 0 { throw TextImport.Problem.locked }
                document = document ?? file.number(last.from + 16, 4)
                if let list = file.number(last.from + 12, 4).flatMap({ record(at: $0, end: file.count) }), list.kind == 0x1772 {
                    var at = list.from
                    while at < list.end, let head = file.number(at, 4) {
                        for index in 0..<head >> 20 where at + 8 + index * 4 <= list.end {
                            let id = head & 0xFFFFF + index
                            if places[id] == nil { places[id] = file.number(at + 4 + index * 4, 4) }
                        }
                        at += 4 + (head >> 20) * 4
                    }
                }
                edit = file.number(last.from + 8, 4) ?? 0
                if edit == 0 { break }
            }
            guard let main = document.flatMap({ places[$0] }).flatMap({ record(at: $0, end: file.count) }), main.kind == 0x3E8 else { throw TextImport.Problem.unreadable }
            var found = FoundContents(), words = 0
            // Two other lists like this hold the masters and the notes.
            for list in inside(main) where list.kind == 0xFF0 && list.number == 0 {
                var slides: [(id: Int, outline: [Record])] = []
                for part in inside(list) {
                    if part.kind == 0x3F3 { slides.append((file.number(part.from, 4) ?? 0, [])) } else if !slides.isEmpty { slides[slides.count - 1].outline.append(part) }
                }
                for slide in slides where words < TextImport.mostWords {
                    guard let place = places[slide.id].flatMap({ record(at: $0, end: file.count) }), place.kind == 0x3EE else { continue }
                    let parts = inside(place)
                    if let show = parts.first(where: { $0.kind == 0x3F9 }), (file.number(show.from + 10, 1) ?? 0) & 4 != 0 { continue }
                    words += add(parts, outline: texts(slide.outline), to: &found)
                }
            }
            return found.finish()
        }

        private func add(_ parts: [Record], outline: [Words], to found: inout FoundContents) -> Int {
            var boxes: [Words] = [], tables: [[[String]]] = []
            func look(_ record: Record) {
                switch record.kind {
                case 0xF003:
                    let all = inside(record)
                    // A table is a group of boxes, and only its first one says that it is a table.
                    if let first = all.first, inside(first).contains(where: isTable) {
                        let cells = all.dropFirst().compactMap { box($0, outline: outline) }
                        let tops = Set(cells.map(\.top)).sorted(), lefts = Set(cells.map(\.left)).sorted()
                        if tops.count * lefts.count <= 10_000 {
                            var rows = Array(repeating: Array(repeating: "", count: lefts.count), count: tops.count)
                            for cell in cells { rows[tops.firstIndex(of: cell.top)!][lefts.firstIndex(of: cell.left)!] = cell.words.text.oneLine }
                            tables.append(SheetFile.tidy(rows))
                        }
                    } else { all.forEach(look) }
                case 0xF004: if let box = box(record, outline: outline) { boxes.append(box.words) }
                case 0x40C, 0xF002: inside(record).forEach(look)
                default: break
                }
            }
            parts.forEach(look)
            // Some programs leave the words in the outline only.
            if boxes.isEmpty { boxes = outline }
            boxes = boxes.filter { $0.text.contains { !$0.isWhitespace } }
            for words in boxes.filter({ $0.place == .title }) + boxes.filter({ $0.place != .title }) { found.text += "\n\n" + written(words) }
            for table in tables where !table.isEmpty { found.add(table) }
            return boxes.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
        }

        private func written(_ words: Words) -> String {
            let lines = words.text.split(separator: "\r", omittingEmptySubsequences: false).map { $0.replacing("\u{0B}", with: words.place == .title ? " " : "\n") }
            guard words.place != .title else { return lines.joined(separator: " ").oneLine }
            // A single sentence is not a list.
            let isList = lines.count { $0.contains { !$0.isWhitespace } } > 1
            return lines.enumerated().map { index, line in
                let hasDot = (words.dots.indices.contains(index) ? words.dots[index] : nil) ?? (words.place == .list)
                return (isList && hasDot && line.contains { !$0.isWhitespace } ? "• " : "") + line
            }.joined(separator: "\n")
        }

        private func isTable(_ record: Record) -> Bool {
            guard record.kind == 0xF122 else { return false }
            return (0..<record.number).contains { file.number(record.from + $0 * 6, 2).map { $0 & 0x3FFF } == 0x39F && (file.number(record.from + $0 * 6 + 2, 4) ?? 0) & 1 != 0 }
        }

        private func box(_ shape: Record, outline: [Words]) -> Box? {
            guard shape.kind == 0xF004 else { return nil }
            var box = Box(), hasWords = false
            for part in inside(shape) {
                switch part.kind {
                case 0xF00F: box.left = file.number(part.from, 4) ?? 0; box.top = file.number(part.from + 4, 4) ?? 0
                case 0xF011:
                    // The date, the number of the slide, and what stands at its head and foot.
                    if let kind = inside(part).first(where: { $0.kind == 0xBC3 }).flatMap({ file.number($0.from + 4, 1) }), 7...10 ~= kind { return nil }
                case 0xF00D:
                    let all = inside(part)
                    if let text = texts(all).first { box.words = text; hasWords = true } else if let link = all.first(where: { $0.kind == 0xF9E }), let index = file.number(link.from, 4), outline.indices.contains(index) { box.words = outline[index]; hasWords = true }
                default: break
                }
            }
            return hasWords ? box : nil
        }

        /// The texts in a row of records: each begins with what it is for.
        private func texts(_ records: [Record]) -> [Words] {
            var all: [Words] = []
            for record in records {
                switch record.kind {
                case 0xF9F:
                    let place: Place = switch file.number(record.from, 4) { case 0, 6: .title; case 1, 7, 8: .list; default: .other }
                    all.append(Words(place: place))
                case 0xFA0 where !all.isEmpty:
                    all[all.count - 1].text = String(decoding: stride(from: record.from, to: record.end - 1, by: 2).map { UInt16(file.number($0, 2) ?? 0) }, as: UTF16.self)
                case 0xFA8 where !all.isEmpty:
                    all[all.count - 1].text = String(decoding: file[record.from..<record.end].map { UInt16($0) }, as: UTF16.self)
                case 0xFA1 where !all.isEmpty: all[all.count - 1].dots = dots(record, for: all[all.count - 1].text)
                default: break
                }
            }
            return all
        }

        /// Whether each paragraph has a dot. Nothing where the slide does not say, and then it is as usual for its place.
        private func dots(_ record: Record, for text: String) -> [Bool?] {
            var at = record.from, runs: [(end: Int, dot: Bool?)] = [], end = 0
            let length = text.utf16.count + 1
            while end < length, at + 10 <= record.end, let count = file.number(at, 4), let mask = file.number(at + 6, 4), count > 0 {
                at += 10
                end += count
                var dot: Bool?
                if mask & 0xF != 0 { if mask & 1 != 0 { dot = (file.number(at, 2) ?? 0) & 1 != 0 }; at += 2 }
                at += 2 * (mask & 0x0001_FDD0).nonzeroBitCount + (mask & 0x20 != 0 ? 4 : 0)
                if mask & 0x10_0000 != 0 { at += 2 + 4 * (file.number(at, 2) ?? 0) }
                at += (mask & 0xE_0000 != 0 ? 2 : 0) + (mask & 0x20_0000 != 0 ? 2 : 0)
                runs.append((end, dot))
            }
            var place = 0
            return text.split(separator: "\r", omittingEmptySubsequences: false).map { line in
                defer { place += line.utf16.count + 1 }
                return runs.first { $0.end > place }?.dot ?? nil
            }
        }
    }
}
