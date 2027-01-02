import Compression
import HandwritingEngine
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Gets the words out of files and photos. Most kinds of files have their own reader in FileReaders.swift.
nonisolated enum TextImport {
    enum Problem: Error { case unreadable, locked, empty }

    struct Result: Sendable {
        var contents: [PagePart.Content]
        /// Whether the file was longer than a page can hold.
        var isShortened = false
    }

    /// The kinds of files by the end of their name.
    private enum Kind: String, CaseIterable {
        case pdf, docx, docm, doc, rtf, pptx, pptm, ppt, pps, xls, xlsx, xlsm, odt, ods, odp, pages, numbers, key, epub, html, htm, csv, tsv, md, markdown, txt
    }

    static let types: [UTType] = Kind.allCases.compactMap { UTType(filenameExtension: $0.rawValue) } + [.plainText]
        // These can also be folders that look like a file, which is a type of its own.
        + [Kind.pages, .numbers, .key].flatMap { UTType.types(tag: $0.rawValue, tagClass: .filenameExtension, conformingTo: nil) }
    /// About six written pages.
    static let mostWords = 1500

    @concurrent
    static func read(_ url: URL) async throws -> Result {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        guard let data = try? Data(contentsOf: isFolder ? url.appending(path: "Index.zip") : url, options: .mappedIfSafe) else { throw Problem.unreadable }
        var kind = Kind(rawValue: url.pathExtension.lowercased())
        // Some programs give a file the wrong ending, mostly ".doc".
        if [.doc, .docx].contains(kind) {
            if data.starts(with: Data("{\\rtf".utf8)) { kind = .rtf } else if data.starts(with: Data("PK".utf8)) { kind = .docx } else if data.prefix(300).contains(Data("<html".utf8)) { kind = .html }
        }
        if kind == .xls { if data.starts(with: Data("PK".utf8)) { kind = .xlsx } else if data.prefix(300).contains(where: { $0 == UInt8(ascii: "<") }), OldDisk(data) == nil { kind = .html } }
        if kind == .ppt || kind == .pps, data.starts(with: Data("PK".utf8)) { kind = .pptx }
        let contents: [PagePart.Content] = switch kind {
        case .pdf: [.text(try await pdf(data))]
        case .rtf: [.text(try richText(data))]
        case .doc: try OldWordFile.read(data)
        case .docx, .docm: try unlocked(data, WordFile.read)
        case .pptx, .pptm: try unlocked(data, SlidesFile.read)
        case .ppt, .pps: try OldSlidesFile.read(data)
        case .xls: try OldSheetFile.read(data)
        case .xlsx, .xlsm: try unlocked(data, SheetFile.read)
        case .odt, .ods, .odp: try OpenFile.read(data)
        case .pages: try await work(data, .pages)
        case .numbers: try await work(data, .numbers)
        case .key: try await work(data, .keynote)
        case .epub: try BookFile.read(data)
        case .html, .htm: WebFile.read(try plainText(data, isWeb: true))
        case .csv, .tsv: CommaFile.read(try plainText(data))
        case .md, .markdown: MarkdownFile.read(try plainText(data))
        case .txt, nil: [.text(try plainText(data))]
        }
        let result = shorten(contents.map { if case .text(let text) = $0 { .text(clean(text)) } else { $0 } })
        guard result.contents.contains(where: { PagePart(content: $0).block != nil }) else { throw Problem.empty }
        return result
    }

    private static func work(_ data: Data, _ app: WorkFile.App) async throws -> [PagePart.Content] {
        // Files from before 2013 are built in another way, but most hold a PDF of themselves.
        if let pdf = ZipFile(data).file(named: "QuickLook/Preview.pdf"), !ZipFile(data).names.contains(where: { $0.hasSuffix(".iwa") || $0.hasSuffix("Index.zip") }) { return [.text(try await self.pdf(pdf))] }
        return try WorkFile.read(data, from: app)
    }

    private static func richText(_ data: Data) throws -> String {
        guard let text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) else { throw Problem.unreadable }
        return text.string
    }

    private static func plainText(_ data: Data, isWeb: Bool = false) throws -> String {
        // Empty bytes mean that it is no text, unless the file starts by saying that each letter takes two.
        let isWide = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard isWide || !data.prefix(4000).contains(0) else { throw Problem.unreadable }
        guard let text = isWide ? String(data: data, encoding: .utf16) : isWeb ? WebFile.text(data) : String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else { throw Problem.unreadable }
        return text
    }

    private static func unlocked(_ data: Data, _ read: (Data) throws -> [PagePart.Content]) throws -> [PagePart.Content] {
        if let disk = OldDisk(data), disk.isLocked { throw Problem.locked }
        return try read(data)
    }

    /// Takes out what is only there for the printer.
    static func clean(_ text: String) -> String {
        text.replacing("\r\n", with: "\n").replacing(/[\r\u{2028}\u{2029}\u{0C}\u{0B}]/, with: "\n")
            .replacing(/[\u{AD}\u{200B}\u{FEFF}\u{FFFC}]/, with: "")
            .replacing("ﬁ", with: "fi").replacing("ﬂ", with: "fl").replacing("ﬀ", with: "ff").replacing("ﬃ", with: "ffi").replacing("ﬄ", with: "ffl")
            .replacing(/(?m)^[ \t]*[•◦▪●‣∙\u{F0B7}][ \t]*/, with: "• ")
            .replacing(/[ \t\u{A0}]+\n/, with: "\n")
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Tables of one column only arrange the text, and very large ones do not fit on the paper.
    static func table(_ rows: [[String]]) -> PagePart.Content? {
        let columns = rows.map(\.count).max() ?? 0
        guard (2...6).contains(columns), (2...40).contains(rows.count) else {
            let lines = rows.map { $0.filter { !$0.isEmpty }.joined(separator: ", ") }.joined(separator: "\n")
            return lines.isEmpty ? nil : .text(lines)
        }
        return .table(HandwritingEngine.Table(rows: rows.map { $0 + Array(repeating: "", count: columns - $0.count) }, hasHeader: true))
    }

    static func shorten(_ contents: [PagePart.Content]) -> Result {
        var left = mostWords, kept: [PagePart.Content] = []
        for content in contents {
            let words = PagePart(content: content).plain.split(whereSeparator: \.isWhitespace)
            if words.count <= left { kept.append(content); left -= words.count; continue }
            if case .text(let text) = content, left > 0 { kept.append(.text(String(text[..<words[left - 1].endIndex]))) }
            return Result(contents: kept, isShortened: true)
        }
        return Result(contents: kept)
    }

    // MARK: PDF

    private static func pdf(_ data: Data) async throws -> String {
        guard let document = PDFDocument(data: data) else { throw Problem.unreadable }
        guard !document.isLocked else { throw Problem.locked }
        var pages: [String] = [], words = 0
        for index in 0..<document.pageCount where words <= mostWords {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { continue }
            let area = page.bounds(for: .cropBox)
            var lines = (page.selection(for: area)?.selectionsByLine() ?? []).compactMap { line -> Line? in
                guard let text = line.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
                let box = line.bounds(for: page)
                return Line(text: text, box: CGRect(x: box.minX, y: area.maxY - box.maxY, width: box.width, height: box.height))
            }
            if lines.isEmpty {
                // A scanned page is only a picture.
                let size = CGSize(width: area.width * 2.5, height: area.height * 2.5)
                if let image = page.thumbnail(of: size, for: .cropBox).cgImage { lines = inColumns(self.lines(in: image).map(\.line)) }
            }
            let text = paragraphs(lines)
            words += text.split(whereSeparator: \.isWhitespace).count
            if !text.isEmpty { pages.append(text) }
        }
        // A sentence can go on over the page.
        return pages.reduce("") { all, page in
            guard let last = all.last else { return page }
            return all + (".!?:".contains(last) || page.first?.isLowercase != true ? "\n\n" : " ") + page
        }
    }

    // MARK: Lines

    struct Line: Sendable {
        var text: String
        /// Measured from the top left corner.
        var box: CGRect
    }

    /// Printed lines end where the paper ends. This finds the lines that belong together.
    static func paragraphs(_ lines: [Line]) -> String {
        guard var last = lines.first else { return "" }
        let steps = zip(lines, lines.dropFirst()).map { $1.box.midY - $0.box.midY }.filter { $0 > 0 }.sorted()
        // Words that all stand at the same height have no step, and a damaged file has boxes without a size.
        let step = steps.isEmpty ? max(1, last.box.height * 1.2) : steps[steps.count / 3]
        /// Where the lines of the same column end.
        func right(of line: Line) -> Double {
            let column = lines.filter { abs($0.box.minX - line.box.minX) < step * 2.5 }.map(\.box.maxX).sorted()
            return column.isEmpty ? line.box.maxX : column[column.count * 4 / 5]
        }
        func isItem(_ line: Line) -> Bool {
            line.text.contains(/^([•◦▪●‣∙\u{F0B7}\-–*]|\(?\d{1,3}[.)]|\(?[a-zA-Z][.)])\s/)
        }
        var text = last.text
        for line in lines.dropFirst() {
            let gap = line.box.midY - last.box.midY
            let height = max(line.box.height, last.box.height) / max(1, min(line.box.height, last.box.height))
            let startsItem = isItem(line)
            // The first word of this line would still have fitted on the one before.
            let word = line.box.width / Double(max(1, line.text.count)) * Double((line.text.split(separator: " ").first?.count ?? 0) + 2)
            let endsEarly = last.box.maxX + word * 1.3 < right(of: last)
            if gap > step * 1.45 || height > 1.45 {
                // The lines of a list stay together, however far apart they were printed.
                text += (startsItem && isItem(last) && height <= 1.45 ? "\n" : "\n\n") + line.text
            } else if gap < -step {
                // The top of the next column.
                text += (".!?:".contains(last.text.last ?? " ") ? "\n\n" : " ") + line.text
            } else if startsItem || endsEarly {
                text += "\n" + line.text
            } else if line.text.first?.isLowercase == true, let hyphen = text.firstRange(of: /[\-\u{AD}\u{2010}\u{2}]+$/),
                      text[..<hyphen.lowerBound].last?.isLetter == true {
                // A word that was cut in two at the end of the line.
                text = String(text[..<hyphen.lowerBound]) + line.text
            } else {
                text += " " + line.text
            }
            last = line
        }
        return text
    }

    /// Reads the left column before the right one.
    static func inColumns(_ lines: [Line]) -> [Line] {
        let sorted = lines.sorted { $0.box.midY < $1.box.midY }
        guard sorted.count >= 6 else { return sorted }
        let left = sorted.map(\.box.minX).min()!, right = sorted.map(\.box.maxX).max()!
        let gutter = stride(from: 0.3, through: 0.7, by: 0.02).map { left + (right - left) * $0 }.min { a, b in
            func crossing(_ x: Double) -> Int { sorted.count { $0.box.minX < x && $0.box.maxX > x } }
            return crossing(a) < crossing(b)
        }!
        let crossing = sorted.count { $0.box.minX < gutter && $0.box.maxX > gutter }
        let before = sorted.count { $0.box.maxX <= gutter }, after = sorted.count { $0.box.minX >= gutter }
        guard min(before, after) >= 3, crossing * 3 <= sorted.count else { return sorted }
        // A line over both columns, such as a title, ends the columns above it.
        var result: [Line] = [], one: [Line] = [], two: [Line] = []
        for line in sorted {
            if line.box.maxX <= gutter { one.append(line) } else if line.box.minX >= gutter { two.append(line) } else {
                result += one + two + [line]
                one = []; two = []
            }
        }
        return result + one + two
    }

    // MARK: Photos

    struct PhotoLine: Sendable {
        /// Upright, even when the page lies at an angle.
        var line: Line
        /// The corners, from 0 to 1, from the top left of the picture.
        var corners: [CGPoint]
    }

    static func lines(in image: CGImage) -> [PhotoLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        request.recognitionLanguages = ["en-US", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR"]
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        let size = CGSize(width: image.width, height: image.height)
        let found = (request.results ?? []).compactMap { seen -> (String, [CGPoint])? in
            guard let best = seen.topCandidates(1).first, best.confidence > 0.25 else { return nil }
            return (best.string, [seen.topLeft, seen.topRight, seen.bottomRight, seen.bottomLeft].map { CGPoint(x: $0.x, y: 1 - $0.y) })
        }
        let angles = found.filter { $0.0.count > 6 }.map { atan2(($0.1[1].y - $0.1[0].y) * size.height, ($0.1[1].x - $0.1[0].x) * size.width) }.sorted()
        let turn = angles.isEmpty ? 0 : -angles[angles.count / 2]
        return found.map { text, corners in
            let turned = corners.map { corner in
                let x = corner.x * size.width, y = corner.y * size.height
                return CGPoint(x: x * cos(turn) - y * sin(turn), y: x * sin(turn) + y * cos(turn))
            }
            let xs = turned.map(\.x), ys = turned.map(\.y)
            return PhotoLine(line: Line(text: text, box: CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)), corners: corners)
        }.sorted { $0.line.box.midY < $1.line.box.midY }
    }
}

/// A Word file is a zip archive with the text in one XML file.
nonisolated enum WordFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        let zip = ZipFile(data)
        guard let xml = zip.file(named: "word/document.xml") else { throw TextImport.Problem.unreadable }
        let reader = Reader(lists: WordLists(numbering: zip.file(named: "word/numbering.xml"), styles: zip.file(named: "word/styles.xml")))
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        guard parser.parse() else { throw TextImport.Problem.unreadable }
        return reader.finish()
    }

    private final class Reader: NSObject, XMLParserDelegate {
        private var contents: [PagePart.Content] = []
        private var text = "", paragraph = "", cell = ""
        private var rows: [[String]] = [], row: [String] = []
        private var tables = 0, skipped = 0, isText = false, lastWasItem = false
        private var lastParagraph = ""
        private let lists: WordLists
        private var list: String?, level: Int?, style: String?, sign: ItemSign?
        /// Paragraphs that are not finished, because a text box with its own paragraphs stands in them.
        private var outer: [(paragraph: String, sign: ItemSign?)] = []

        init(lists: WordLists) { self.lists = lists }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            // The same words again, for old versions of Word, and how a paragraph was before a change.
            if name == "mc:Fallback" || name == "w:pPrChange" { skipped += 1 }
            guard skipped == 0 else { return }
            switch name {
            case "w:p": outer.append((paragraph, sign)); if tables == 0 { paragraph = "" }; (list, level, style, sign) = (nil, nil, nil, nil)
            case "w:pStyle": style = attributes["w:val"]
            case "w:numId": list = attributes["w:val"]
            case "w:ilvl": level = attributes["w:val"].flatMap(\.listNumber)
            case "w:t": isText = true
            case "w:tab": write(" ")
            case "w:br", "w:cr": write(attributes["w:type"] == "page" ? "" : "\n")
            case "w:noBreakHyphen": write("-")
            case "w:tbl": tables += 1; if tables == 1 { rows = [] }
            case "w:tr": if tables == 1 { row = [] }
            case "w:tc": if tables == 1 { cell = "" }
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if isText, skipped == 0 { write(string) }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "mc:Fallback" || name == "w:pPrChange" { skipped -= 1; return }
            guard skipped == 0 else { return }
            switch name {
            case "w:t": isText = false
            case "w:pPr":
                sign = lists.next(list: list, level: level, style: style)
                if tables > 0, let number = sign?.number { cell += number }
            case "w:p":
                if tables == 0 { addParagraph() } else { cell += " " }
                if let last = outer.popLast() { (paragraph, sign) = last }
            case "w:tc": if tables == 1 { row.append(cell.split(whereSeparator: \.isWhitespace).joined(separator: " ")) }
            case "w:tr": if tables == 1 { rows.append(row) }
            case "w:tbl": tables -= 1; if tables == 0 { addTable() }
            default: break
            }
        }

        private func addParagraph() {
            let isItem = sign != nil
            // Word leaves a space between paragraphs that is not in the text. Short lines, as in an address, stay together.
            let isLong = paragraph.count > 60 || lastParagraph.count > 60
            if isLong, !(isItem && lastWasItem), !text.isEmpty { text += "\n" }
            text += (paragraph.isEmpty ? "" : sign?.text ?? "") + paragraph + "\n"
            lastParagraph = paragraph
            lastWasItem = isItem
        }

        private func write(_ string: String) {
            if tables > 0 { cell += string } else { paragraph += string }
        }

        private func addTable() {
            switch TextImport.table(rows) {
            case .text(let lines)?: text += lines + "\n"
            case let table?: addText(); contents.append(table)
            case nil: break
            }
        }

        private func addText() {
            if text.contains(where: { !$0.isWhitespace }) { contents.append(.text(text)) }
            text = ""
        }

        func finish() -> [PagePart.Content] { addText(); return contents }
    }
}

/// The files inside Word, Excel, PowerPoint and OpenDocument files and books.
nonisolated struct ZipFile {
    private let bytes: Data

    init(_ data: Data) { bytes = data.startIndex == 0 ? data : Data(data) }

    /// The names of all files, as the archive lists them.
    var names: [String] {
        var all: [String] = []
        walk { name, _ in all.append(name); return true }
        return all
    }

    func file(named name: String) -> Data? {
        var found: Data?
        walk { next, at in
            if next == name { found = unpack(at); return false }
            return true
        }
        return found
    }

    private func number(_ at: Int, _ count: Int) -> Int? {
        guard at >= 0, at + count <= bytes.count else { return nil }
        return (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
    }

    /// Goes over the list of files, which is at the end of the archive, for as long as it is told to.
    private func walk(_ visit: (String, Int) -> Bool) {
        guard bytes.count > 22, let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 66_000), by: -1).first(where: { number($0, 4) == 0x06054b50 }),
              let count = number(end + 10, 2), var at = number(end + 16, 4) else { return }
        for _ in 0..<count {
            guard number(at, 4) == 0x02014b50, let length = number(at + 28, 2), let extra = number(at + 30, 2), let comment = number(at + 32, 2),
                  at + 46 + length <= bytes.count, visit(String(decoding: bytes[at + 46..<at + 46 + length], as: UTF8.self), at) else { return }
            at += 46 + length + extra + comment
        }
    }

    private func unpack(_ at: Int) -> Data? {
        guard let method = number(at + 10, 2), let packed = number(at + 20, 4), let size = number(at + 24, 4), let start = number(at + 42, 4),
              let localName = number(start + 26, 2), let localExtra = number(start + 28, 2) else { return nil }
        let from = start + 30 + localName + localExtra
        guard from + packed <= bytes.count, size > 0, size < 60_000_000 else { return nil }
        if method == 0 { return Data(bytes[from..<from + packed]) }
        guard method == 8 else { return nil }
        var out = [UInt8](repeating: 0, count: size)
        let written = [UInt8](bytes[from..<from + packed]).withUnsafeBufferPointer {
            compression_decode_buffer(&out, size, $0.baseAddress!, packed, nil, COMPRESSION_ZLIB)
        }
        return written == size ? Data(out) : nil
    }
}

/// A PowerPoint file has one XML file for each slide.
nonisolated enum SlidesFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        let zip = ZipFile(data)
        guard let list = zip.file(named: "ppt/presentation.xml").flatMap({ XMLAttributes.of("p:sldId", in: $0) }),
              let links = zip.file(named: "ppt/_rels/presentation.xml.rels").flatMap({ XMLAttributes.of("Relationship", in: $0) })
        else { throw TextImport.Problem.unreadable }
        let targets = Dictionary(links.compactMap { link in link["Id"].flatMap { id in link["Target"].map { (id, $0) } } }, uniquingKeysWith: { first, _ in first })
        var contents: [PagePart.Content] = [], words = 0
        // The order of the list is the order of the slides, whatever the files are called.
        for slide in list where words <= TextImport.mostWords {
            guard let target = slide["r:id"].flatMap({ targets[$0] }),
                  let xml = zip.file(named: target.hasPrefix("/") ? String(target.dropFirst()) : "ppt/" + target) else { continue }
            let reader = Reader(), parser = XMLParser(data: xml)
            parser.delegate = reader
            guard parser.parse() else { throw TextImport.Problem.unreadable }
            for content in reader.finish() {
                words += PagePart(content: content).plain.split(whereSeparator: \.isWhitespace).count
                if case .text(let new) = content, case .text(let text)? = contents.last {
                    contents[contents.count - 1] = .text(text + "\n\n" + new)
                } else {
                    contents.append(content)
                }
            }
        }
        return contents
    }

    private final class Reader: NSObject, XMLParserDelegate {
        private enum Place { case title, list, other, footer }
        private var title = "", contents: [PagePart.Content] = []
        private var place = Place.other, paragraphs: [(text: String, sign: ItemSign?)] = []
        private var paragraph = "", hasDot = false, number: (kind: String, start: Int)?, level = 0, counter = SlideCounter(), cell = ""
        private var rows: [[String]] = [], row: [String] = []
        private var skipped = 0, isText = false, isTable = false, isHidden = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            if name == "mc:Fallback" { skipped += 1 }
            guard skipped == 0 else { return }
            switch name {
            case "p:sld": isHidden = ["0", "false"].contains(attributes["show"])
            case "p:sp": place = .other; paragraphs = []; counter = SlideCounter()
            case "p:ph":
                place = switch attributes["type"] {
                case "title", "ctrTitle": .title
                case "sldNum", "dt", "ftr", "hdr": .footer
                case "subTitle": .other
                // The main text of a slide has dots unless it says otherwise.
                default: .list
                }
            case "a:p": paragraph = ""; hasDot = place == .list; number = nil; level = 0
            case "a:pPr": level = attributes["lvl"].flatMap(\.listNumber) ?? 0
            case "a:buNone": hasDot = false
            case "a:buChar": hasDot = true
            case "a:buAutoNum": number = (attributes["type"] ?? "arabicPeriod", attributes["startAt"].flatMap(\.listNumber) ?? 1)
            case "a:t": isText = true
            case "a:br": paragraph += place == .title || isTable ? " " : "\n"
            case "a:tbl": isTable = true; rows = []
            case "a:tr": row = []
            case "a:tc": cell = ""; counter = SlideCounter()
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if isText, skipped == 0 { paragraph += string }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "mc:Fallback" { skipped -= 1; return }
            guard skipped == 0 else { return }
            switch name {
            case "a:t": isText = false
            case "a:p":
                guard paragraph.contains(where: { !$0.isWhitespace }) else { break }
                let sign = number.map { ItemSign.number(counter.next($0.kind, start: $0.start, level: level)) } ?? (hasDot ? .dot : nil)
                if number == nil { counter.skip(level: level) }
                if isTable { cell += (sign?.number ?? "") + paragraph + " " } else { paragraphs.append((paragraph, sign)) }
            case "a:tc": row.append(cell.split(whereSeparator: \.isWhitespace).joined(separator: " "))
            case "a:tr": rows.append(row)
            case "a:tbl": isTable = false; addTable()
            case "p:sp": addShape()
            default: break
            }
        }

        private func addShape() {
            defer { paragraphs = []; place = .other }
            guard !paragraphs.isEmpty else { return }
            switch place {
            case .footer: break
            case .title: title = paragraphs.map(\.text).joined(separator: " ")
            case .list, .other:
                // A single sentence is not a list.
                let isList = paragraphs.count > 1
                contents.append(.text(paragraphs.map { ((isList ? $0.sign?.text : $0.sign?.number) ?? "") + $0.text }.joined(separator: "\n")))
            }
        }

        private func addTable() {
            if let table = TextImport.table(rows) { contents.append(table) }
        }

        /// The title first, wherever it is in the file.
        func finish() -> [PagePart.Content] {
            guard !isHidden else { return [] }
            return (title.isEmpty ? [] : [.text(title)]) + contents
        }
    }
}
