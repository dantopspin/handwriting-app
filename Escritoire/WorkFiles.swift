import Foundation

// Apple does not describe these files. Inside the zip archive are ".iwa" files: packed pieces that hold
// numbered objects, and each object is a list of numbered fields. The numbers below were found by looking
// into files, and compared with what the open projects numbers-parser (MIT) and SheetJS (Apache 2.0) say.

/// Pages, Numbers and Keynote, as they are since 2013.
nonisolated enum WorkFile {
    enum App { case pages, numbers, keynote }

    static func read(_ data: Data, from app: App) throws -> [PagePart.Content] {
        let archive = try WorkArchive(data)
        var reader = Reader(archive: archive)
        switch app {
        case .pages: reader.pages()
        case .numbers: reader.sheets()
        case .keynote: reader.slides()
        }
        return reader.found.finish()
    }

    private struct Reader {
        let archive: WorkArchive
        var found = FoundContents()
        /// A damaged file could send us round in circles.
        private var seen: Set<Int> = []

        init(archive: WorkArchive) { self.archive = archive }

        // MARK: The three programs

        mutating func pages() {
            guard let document = archive.all(.pagesDocument).first else { return }
            if let body = archive.object(document[4]) { text(of: body) }
            // Boxes that stand on a page instead of in its text.
            let groups = archive.object(document[3])?.messages(1) ?? []
            for group in groups.sorted(by: { ($0.number(1) ?? 0) < ($1.number(1) ?? 0) }) {
                things((group.messages(3) + group.messages(4)).compactMap { $0.reference(1) })
            }
        }

        mutating func sheets() {
            guard let document = archive.all(.document).first else { return }
            let sheets = document.references(1).compactMap { archive.object($0) }
            for sheet in sheets {
                if sheets.count > 1, let name = sheet.string(1) { found.text += "\n\n" + name + "\n\n" }
                things(sheet.references(2), areNamed: true)
            }
        }

        mutating func slides() {
            guard let show = archive.all(.document).first.flatMap({ archive.object($0[2]) }), let tree = show.message(3) else { return }
            var nodes = tree.references(2)
            if nodes.isEmpty, let first = tree.reference(1) { nodes = below(first) }
            for node in nodes.compactMap({ archive.object($0) }) where node.number(4) != 1 {
                guard let slide = archive.object(node[2]) else { continue }
                found.text += "\n\n"
                let title = slide.reference(5), body = slide.reference(6), number = slide.reference(20)
                if let title { thing(title) }
                if let body { thing(body) }
                things(slide.references(7).filter { $0 != title && $0 != body && $0 != number })
            }
        }

        /// Older files keep slides below other slides.
        private mutating func below(_ node: Int) -> [Int] {
            guard seen.insert(node).inserted, let node = archive.object(node) else { return [] }
            var all: [Int] = []
            for next in node.references(1) { all += [next] + below(next) }
            return all
        }

        // MARK: What lies on a page

        /// In the order one reads them: from the top, then from the left.
        private mutating func things(_ all: [Int], areNamed: Bool = false) {
            let places = all.map { id -> (id: Int, x: Double, y: Double) in
                var box = archive.object(id)
                // A shape is a drawing with more to it, so its place lies deeper.
                for _ in 0..<4 {
                    box = box?.message(1)
                    if let place = box?.message(1), let x = place.float(1), let y = place.float(2) { return (id, x, y) }
                }
                return (id, 0, 0)
            }
            for place in places.sorted(by: { abs($0.y - $1.y) > 8 ? $0.y < $1.y : $0.x < $1.x }) { thing(place.id, isNamed: areNamed) }
        }

        private mutating func thing(_ id: Int, isNamed: Bool = false) {
            guard seen.insert(id).inserted, var object = archive.object(id) else { return }
            switch archive.kind(id) {
            case .table:
                if let model = archive.object(object[2]) { table(model, isNamed: isNamed) }
            case .group: things(object.references(2))
            case .shape, .placeholder:
                if archive.kind(id) == .placeholder { guard let shape = object.message(1) else { return }; object = shape }
                if let words = archive.object(object[4] ?? object[2]) { found.text += "\n\n"; text(of: words) }
            default: break
            }
        }

        // MARK: Text

        private mutating func text(of storage: WorkMessage) {
            let letters = Array(storage.strings(3).joined().utf16)
            guard !letters.isEmpty else { return }
            /// From which letter on something holds.
            func table(_ field: Int) -> [(from: Int, entry: WorkMessage)] {
                (storage.message(field)?.messages(1) ?? []).map { ($0.number(1) ?? 0, $0) }.sorted { $0.from < $1.from }
            }
            let things = Dictionary(table(9).compactMap { row in row.entry.reference(2).map { (row.from, $0) } }, uniquingKeysWith: { first, _ in first })
            var lists = table(7)[...], levels = table(6)[...], deleted = table(22)[...]
            var list: WorkMessage?, level = 0, isDeleted = false
            var counts: [Int: Int] = [:], last = (length: 0, isItem: false), isFirst = true
            var line: [UInt16] = [], start = 0

            func endLine(_ found: inout FoundContents) {
                let words = String(decoding: line, as: UTF16.self)
                line = []
                guard words.contains(where: { !$0.isWhitespace }) else { found.text += "\n"; last = (0, false); isFirst = false; return }
                let mark: String
                switch list.map({ archive.label($0, at: level) }) ?? .none {
                case .none: mark = ""; counts = [:]
                case .dot: mark = "• "
                case .number:
                    counts = counts.filter { $0.key <= level }
                    counts[level, default: 0] += 1
                    mark = "\(counts[level]!). "
                }
                // The space between paragraphs is not in the text. Short lines, as in an address, stay together.
                if !isFirst, words.count > 60 || last.length > 60, mark.isEmpty || !last.isItem { found.text += "\n" }
                found.text += mark + words + "\n"
                last = (words.count, !mark.isEmpty); isFirst = false
            }

            for (place, letter) in letters.enumerated() {
                while let next = deleted.first, next.from <= place { isDeleted = next.entry.reference(2) != nil; deleted.removeFirst() }
                if place == start {
                    while let next = lists.first, next.from <= place { if let id = next.entry.reference(2) { list = archive.object(id) }; lists.removeFirst() }
                    while let next = levels.first, next.from <= place { level = next.entry.number(2) ?? 0; levels.removeFirst() }
                }
                switch letter {
                case 0x0A, 0x0D, 0x2029, 0x04, 0x05, 0x06, 0x0C:
                    start = place + 1
                    if !isDeleted { endLine(&found) }
                case 0xFFFC:
                    // A table or a box that stands in the text.
                    guard !isDeleted, let id = things[place], archive.kind(id) == .attachment, let inside = archive.object(id)?.reference(1) else { continue }
                    if !line.isEmpty { endLine(&found) }
                    thing(inside)
                case 0x2028, 0x0B: if !isDeleted { line.append(0x0A) }
                case 0..<0x20 where letter != 0x09: break
                default: if !isDeleted { line.append(letter) }
                }
            }
            if !line.isEmpty { endLine(&found) }
        }

        /// The words of a cell that has more than one kind of letters.
        private func plain(_ storage: WorkMessage) -> String { storage.strings(3).joined().replacing("\u{FFFC}", with: "").oneLine }

        // MARK: Tables

        private mutating func table(_ model: WorkMessage, isNamed: Bool) {
            guard let store = model.message(4), let tiles = store.message(3) else { return }
            let columns = min(200, model.number(7) ?? 0), size = tiles.number(2) ?? 256
            let words = list(store[4]).compactMapValues { $0.string(3) }
            let rich = list(store[17]).compactMapValues { archive.object($0[9]).flatMap { archive.object($0[1]) } }
            let oldFormats = list(store[11]).compactMapValues { $0.message(6) }, formats = list(store[22]).compactMapValues { $0.message(6) }
            let menus = list(store[16]).compactMapValues { archive.object($0[4]).map(choices) }
            var rows: [(Int, [String])] = []
            for part in tiles.messages(1) where rows.count < 2000 {
                guard let tile = archive.object(part[2]) else { continue }
                for row in tile.messages(5) where rows.count < 2000 {
                    // Newer versions write the cells twice, the second time in the newer way.
                    let isNew = !(row.bytes(6) ?? []).isEmpty
                    guard let cells = row.bytes(isNew ? 6 : 3), let places = row.bytes(isNew ? 7 : 4) else { continue }
                    let step = isNew && row.number(8) == 1 ? 4 : 1
                    let line = (0..<columns).map { column -> String in
                        guard let place = places.whole(column * 2, 2), place < 0xFFFF, let cell = WorkCell(cells, at: place * step) else { return "" }
                        return cell.words(words: words, rich: { rich[$0].map(plain) }, formats: cell.isNew ? formats : oldFormats, menus: menus)
                    }
                    rows.append(((part.number(1) ?? 0).multipliedReportingOverflow(by: size).partialValue &+ (row.number(1) ?? 0), line))
                }
            }
            let all = SheetFile.tidy(rows.sorted { $0.0 < $1.0 }.map(\.1))
            guard !all.isEmpty else { return }
            if isNamed, model.number(22) == 1, let name = model.string(8) { found.text += "\n\n" + name + "\n" }
            found.add(all)
        }

        /// What a cell with a pop-up menu offers.
        private func choices(_ menu: WorkMessage) -> [String] {
            menu.messages(2).map { $0.message(5)?.string(1)?.oneLine ?? "" }
        }

        /// Words and formats are kept apart from the cells, by number.
        private func list(_ id: WorkMessage.Value?) -> [Int: WorkMessage] {
            guard let list = archive.object(id) else { return [:] }
            // Very long lists are cut into pieces.
            let entries = list.messages(3) + list.references(4).compactMap { archive.object($0) }.flatMap { $0.messages(3) }
            return Dictionary(entries.compactMap { entry in entry.number(1).map { ($0, entry) } }, uniquingKeysWith: { first, _ in first })
        }
    }
}

// MARK: - Cells

/// One cell of a table, as the two versions of the format write it.
private nonisolated struct WorkCell {
    let isNew: Bool
    private let kind: Int
    private var number: Double?, seconds: Double?, word: Int?, rich: Int?
    private var formats: [Int] = []

    init?(_ bytes: ArraySlice<UInt8>, at start: Int) {
        guard let version = bytes.whole(start, 1), let kind = bytes.whole(start + 1, 1) else { return nil }
        self.kind = kind
        isNew = version == 5
        var at = start + 12
        func whole() -> Int? { defer { at += 4 }; return bytes.whole(at, 4) }
        func double() -> Double? { defer { at += 8 }; return bytes.bits(at).map { Double(bitPattern: $0) } }
        if isNew {
            guard let flags = bytes.whole(start + 8, 4) else { return nil }
            if flags & 0x1 != 0 { number = Self.decimal(bytes, at: at); at += 16 }
            if flags & 0x2 != 0 { number = double() }
            if flags & 0x4 != 0 { seconds = double() }
            if flags & 0x8 != 0 { word = whole() }
            if flags & 0x10 != 0 { rich = whole() }
            // Styles, formulas and the like.
            at += 4 * (flags & 0x1FE0).nonzeroBitCount
            for bit in 13...18 where flags & 1 << bit != 0 { if let id = whole() { formats.append(id) } }
        } else if version == 3 || version == 4 {
            guard let flags = bytes.whole(start + 4, 4) else { return nil }
            at += 4 * (flags & 0xC82).nonzeroBitCount
            if flags & 0x4 != 0, let id = whole() { formats.append(id) }
            at += 4 * (flags & 0x108).nonzeroBitCount
            if flags & 0x200 != 0 { rich = whole() }
            at += 4 * (flags & 0x3000).nonzeroBitCount
            if flags & 0x10 != 0 { word = whole() }
            if flags & 0x20 != 0 { number = double() }
            if flags & 0x40 != 0 { seconds = double() }
        } else { return nil }
    }

    /// A number of 16 bytes: a whole number of up to 34 digits, and where its point is.
    private static func decimal(_ bytes: ArraySlice<UInt8>, at: Int) -> Double? {
        guard let low = bytes.bits(at), let high = bytes.bits(at + 8) else { return nil }
        let power = Int(high >> 49 & 0x3FFF) - 6176
        guard abs(power) < 400 else { return nil }
        let digits = Decimal(high & 0x1_FFFF_FFFF_FFFF) * Decimal(sign: .plus, exponent: 0, significand: Decimal(UInt64.max) + 1) + Decimal(low)
        // Through text, so that 0.1 stays 0.1.
        guard let value = Double("\(digits)e\(power)") else { return nil }
        return high >> 63 == 1 ? -value : value
    }

    func words(words: [Int: String], rich: (Int) -> String?, formats all: [Int: WorkMessage], menus: [Int: [String]]) -> String {
        let format = formats.lazy.compactMap { all[$0] }.first
        // Older versions write which choice of a menu it is, newer ones the choice itself.
        if format?.number(1) == 266, let number, let menu = format?.number(39).flatMap({ menus[$0] }), let choice = Int(exactly: number), menu.indices.contains(choice), !menu[choice].isEmpty { return menu[choice] }
        switch kind {
        case 2, 10: return number.map { Self.words($0, in: format) } ?? ""
        case 3: return word.flatMap { words[$0] }?.oneLine ?? ""
        case 5:
            guard let seconds, abs(seconds) < 1e11 else { return "" }
            let code = format?.string(14)?.replacing(/'[^']*'/, with: "") ?? "d"
            let hasDate = code.contains { "yMdE".contains($0) }, hasTime = code.contains { "hHkKms".contains($0) }
            // Apple counts seconds from 2001, Excel days from 1899.
            return SheetFile.words(seconds / 86_400 + 36_892, as: hasDate ? hasTime ? .dateAndTime : .date : hasTime ? .time : .date, isFrom1904: false)
        case 6: return number.map { $0 > 0 ? "✓" : "" } ?? ""
        case 7:
            guard let number, abs(number) < 1e11 else { return "" }
            return Duration.seconds(number).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
        case 9: return self.rich.flatMap(rich) ?? word.flatMap { words[$0] }?.oneLine ?? ""
        default: return ""
        }
    }

    private static func words(_ number: Double, in format: WorkMessage?) -> String {
        guard number.isFinite else { return "" }
        // 253 means as many as there are.
        let places = format?.number(2).flatMap { $0 <= 30 ? $0 : nil }
        switch format?.number(1) {
        case 257:
            let count = places.map { $0...$0 } ?? 0...2
            let amount = abs(number).formatted(.currency(code: format?.string(3) ?? "USD").precision(.fractionLength(count)))
            return (number < 0 ? "−" : "") + amount
        case 258: return number.formatted(.percent.precision(.fractionLength(places.map { $0...$0 } ?? 0...6)))
        case 256: return places.map { SheetFile.words(number, as: .decimals($0), isFrom1904: false) } ?? SheetFile.words(number, as: .general, isFrom1904: false)
        case 263: return number > 0 ? "✓" : ""
        default: return SheetFile.words(number, as: .general, isFrom1904: false)
        }
    }
}

// MARK: - The archive

/// All the objects of a file, by their number.
private nonisolated struct WorkArchive {
    enum Kind: Int { case document = 1, placeholder = 7, attachment = 2003, shape = 2011, group = 3008, table = 6000, pagesDocument = 10000 }
    enum Label { case none, dot, number }

    private var objects: [Int: (kind: Int, bytes: ArraySlice<UInt8>)] = [:]

    init(_ data: Data) throws {
        var zip = ZipFile(data), names = zip.names
        // A file with a password says so here.
        guard !names.contains(where: { $0.hasSuffix(".iwpv2") || $0.hasSuffix(".iwph") }) else { throw TextImport.Problem.locked }
        if let inner = names.first(where: { $0.hasSuffix("Index.zip") }).flatMap({ zip.file(named: $0) }) { zip = ZipFile(inner); names = zip.names }
        var size = 0
        for name in names where name.hasSuffix(".iwa") {
            // Nothing in a sane file is this large without its pictures.
            guard size < 150_000_000, let packed = zip.file(named: name), let bytes = Self.unpack([UInt8](packed)) else { continue }
            size += bytes.count
            add(bytes)
        }
        guard !objects.isEmpty else { throw TextImport.Problem.unreadable }
    }

    private mutating func add(_ bytes: [UInt8]) {
        var rest = bytes[...]
        while !rest.isEmpty {
            guard let length = rest.popNumber(), let head = rest.pop(length), let info = WorkMessage(head), let id = info.number(1) else { return }
            for (index, part) in info.messages(2).enumerated() {
                guard let kind = part.number(1), let count = part.number(3), let body = rest.pop(count) else { return }
                if index == 0 { objects[id] = (kind, body) }
            }
        }
    }

    func kind(_ id: Int) -> Kind? { objects[id].flatMap { Kind(rawValue: $0.kind) } }
    func object(_ id: Int) -> WorkMessage? { objects[id].flatMap { WorkMessage($0.bytes) } }
    func object(_ value: WorkMessage.Value?) -> WorkMessage? { value?.reference.flatMap { object($0) } }
    func all(_ kind: Kind) -> [WorkMessage] { objects.filter { $0.value.kind == kind.rawValue }.sorted { $0.key < $1.key }.compactMap { WorkMessage($0.value.bytes) } }

    /// What stands before the lines of a list. A style only says what differs from the one it is made from.
    func label(_ style: WorkMessage, at level: Int) -> Label {
        var style = style
        for _ in 0..<10 {
            let labels = style.numbers(11)
            if labels.indices.contains(level) {
                return switch labels[level] { case 0: .none; case 3: .number; default: .dot }
            }
            guard let parent = style.message(1)?.reference(3).flatMap({ object($0) }) else { break }
            style = parent
        }
        return .none
    }

    /// Pieces of up to 64 KB, each packed with Snappy but without its usual checks.
    private static func unpack(_ bytes: [UInt8]) -> [UInt8]? {
        var out: [UInt8] = [], rest = bytes[...]
        while !rest.isEmpty {
            guard let head = rest.pop(4), head.first == 0, let piece = rest.pop(head.whole(1, 3)!), let whole = snappy(piece) else { return nil }
            out += whole
        }
        return out
    }

    private static func snappy(_ bytes: ArraySlice<UInt8>) -> [UInt8]? {
        var rest = bytes
        guard let size = rest.popNumber(), size <= 20_000_000 else { return nil }
        var out: [UInt8] = []
        out.reserveCapacity(size)
        while let tag = rest.popFirst() {
            var length = Int(tag >> 2) + 1
            if tag & 3 == 0 {
                // New bytes.
                if length > 60 {
                    let count = length - 60
                    guard let more = rest.pop(count) else { return nil }
                    length = more.whole(0, count)! + 1
                }
                guard let new = rest.pop(length), out.count + length <= size else { return nil }
                out += new
            } else {
                // Bytes that were there before.
                let back: Int
                if tag & 3 == 1 {
                    length = Int(tag >> 2 & 7) + 4
                    guard let low = rest.popFirst() else { return nil }
                    back = Int(tag >> 5) << 8 | Int(low)
                } else {
                    let count = tag & 3 == 2 ? 2 : 4
                    guard let more = rest.pop(count) else { return nil }
                    back = more.whole(0, count)!
                }
                guard back > 0, back <= out.count, out.count + length <= size else { return nil }
                for _ in 0..<length { out.append(out[out.count - back]) }
            }
        }
        return out.count == size ? out : nil
    }
}

/// A list of numbered fields (Protocol Buffers).
nonisolated struct WorkMessage {
    enum Value {
        case number(UInt64), bytes(ArraySlice<UInt8>)

        /// Another object, by its number.
        var reference: Int? { if case .bytes(let bytes) = self { WorkMessage(bytes)?.number(1) } else { nil } }
    }

    private var fields: [(Int, Value)] = []

    init?(_ bytes: ArraySlice<UInt8>) {
        var rest = bytes
        while !rest.isEmpty {
            guard let key = rest.popNumber(), key >> 3 > 0 else { return nil }
            let value: Value
            switch key & 7 {
            case 0: guard let number = rest.popBits() else { return nil }; value = .number(number)
            case 1: guard let eight = rest.pop(8) else { return nil }; value = .number(eight.bits(0)!)
            case 2: guard let length = rest.popNumber(), let inside = rest.pop(length) else { return nil }; value = .bytes(inside)
            case 5: guard let four = rest.pop(4) else { return nil }; value = .number(UInt64(four.whole(0, 4)!))
            default: return nil
            }
            fields.append((key >> 3, value))
        }
    }

    subscript(field: Int) -> Value? { fields.first { $0.0 == field }?.1 }
    private func all(_ field: Int) -> [Value] { fields.filter { $0.0 == field }.map(\.1) }

    func number(_ field: Int) -> Int? { if case .number(let number)? = self[field] { Int(exactly: number) } else { nil } }
    func float(_ field: Int) -> Double? { if case .number(let bits)? = self[field], let bits = UInt32(exactly: bits) { Double(Float(bitPattern: bits)).finite } else { nil } }
    func bytes(_ field: Int) -> ArraySlice<UInt8>? { if case .bytes(let bytes)? = self[field] { bytes } else { nil } }
    func string(_ field: Int) -> String? { bytes(field).map { String(decoding: $0, as: UTF8.self) } }
    func message(_ field: Int) -> WorkMessage? { bytes(field).flatMap { WorkMessage($0) } }
    func reference(_ field: Int) -> Int? { self[field]?.reference }

    func messages(_ field: Int) -> [WorkMessage] { all(field).compactMap { if case .bytes(let bytes) = $0 { WorkMessage(bytes) } else { nil } } }
    func strings(_ field: Int) -> [String] { all(field).compactMap { if case .bytes(let bytes) = $0 { String(decoding: bytes, as: UTF8.self) } else { nil } } }
    func references(_ field: Int) -> [Int] { all(field).compactMap(\.reference) }

    /// One after the other, or all in one field.
    func numbers(_ field: Int) -> [Int] {
        all(field).flatMap { value -> [Int] in
            switch value {
            case .number(let number): return [Int(exactly: number) ?? 0]
            case .bytes(var rest):
                var found: [Int] = []
                while let next = rest.popNumber() { found.append(next) }
                return found
            }
        }
    }
}

private nonisolated extension Double {
    var finite: Double? { isFinite ? self : nil }
}

private nonisolated extension ArraySlice<UInt8> {
    mutating func pop(_ count: Int) -> ArraySlice<UInt8>? {
        guard count >= 0, count <= self.count else { return nil }
        defer { removeFirst(count) }
        return prefix(count)
    }

    /// A number that takes as many bytes as it needs.
    mutating func popBits() -> UInt64? {
        var all: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 70, by: 7) {
            guard let next = popFirst() else { return nil }
            all |= UInt64(next & 0x7F) << shift
            if next < 0x80 { return all }
        }
        return nil
    }
    mutating func popNumber() -> Int? { popBits().flatMap { Int(exactly: $0) } }

    /// The smallest part first, counted from the start of this piece.
    func whole(_ at: Int, _ size: Int) -> Int? {
        guard at >= 0, size <= 7, at <= count - size else { return nil }
        return (0..<size).reduce(0) { $0 | Int(self[startIndex + at + $1]) << (8 * $1) }
    }
    func bits(_ at: Int) -> UInt64? {
        guard at >= 0, at <= count - 8 else { return nil }
        return (0..<8).reduce(0) { $0 | UInt64(self[startIndex + at + $1]) << UInt64(8 * $1) }
    }
}
