import Compression
import HandwritingEngine
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Gets the words out of PDF and Word files and out of photos.
nonisolated enum TextImport {
    enum Problem: Error { case unreadable, locked, empty }

    struct Result: Sendable {
        var contents: [PagePart.Content]
        /// Whether the file was longer than a page can hold.
        var isShortened = false
    }

    static let types: [UTType] = [.pdf, UTType("org.openxmlformats.wordprocessingml.document"), .rtf, .plainText].compactMap(\.self)
    /// About six written pages.
    static let mostWords = 1500

    @concurrent
    static func read(_ url: URL) async throws -> Result {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw Problem.unreadable }
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        let contents: [PagePart.Content]
        if type.conforms(to: .pdf) {
            contents = [.text(try await pdf(data))]
        } else if type.conforms(to: .rtf) {
            guard let text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) else { throw Problem.unreadable }
            contents = [.text(text.string)]
        } else if type.conforms(to: .text) {
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .windowsCP1252) else { throw Problem.unreadable }
            contents = [.text(text)]
        } else {
            contents = try WordFile.read(data)
        }
        let result = shorten(contents.map { if case .text(let text) = $0 { .text(clean(text)) } else { $0 } })
        guard result.contents.contains(where: { PagePart(content: $0).block != nil }) else { throw Problem.empty }
        return result
    }

    /// Takes out what is only there for the printer.
    static func clean(_ text: String) -> String {
        text.replacing("\r\n", with: "\n").replacing(/[\r\u{2028}\u{2029}\u{0C}\u{0B}]/, with: "\n")
            .replacing(/[\u{AD}\u{200B}\u{FEFF}\u{FFFC}]/, with: "")
            .replacing("ﬁ", with: "fi").replacing("ﬂ", with: "fl").replacing("ﬀ", with: "ff").replacing("ﬃ", with: "ffi").replacing("ﬄ", with: "ffl")
            .replacing(/(?m)^[ \t]*[•◦▪●‣∙\u{F0B7}][ \t]*/, with: "- ")
            .replacing(/[ \t\u{A0}]+\n/, with: "\n")
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
        let step = steps.isEmpty ? 0 : steps[steps.count / 3]
        /// Where the lines of the same column end.
        func right(of line: Line) -> Double {
            let column = lines.filter { abs($0.box.minX - line.box.minX) < step * 2.5 }.map(\.box.maxX).sorted()
            return column[column.count * 4 / 5]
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
        guard let xml = file(named: "word/document.xml", in: [UInt8](data)) else { throw TextImport.Problem.unreadable }
        let reader = Reader()
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        guard parser.parse() else { throw TextImport.Problem.unreadable }
        return reader.finish()
    }

    private static func file(named name: String, in bytes: [UInt8]) -> Data? {
        func number(_ at: Int, _ count: Int) -> Int? {
            guard at >= 0, at + count <= bytes.count else { return nil }
            return (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }
        // The list of files is at the end of the archive.
        guard bytes.count > 22, let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 66_000), by: -1).first(where: { number($0, 4) == 0x06054b50 }),
              let count = number(end + 10, 2), var at = number(end + 16, 4) else { return nil }
        for _ in 0..<count {
            guard number(at, 4) == 0x02014b50, let method = number(at + 10, 2), let packed = number(at + 20, 4), let size = number(at + 24, 4),
                  let nameLength = number(at + 28, 2), let extra = number(at + 30, 2), let comment = number(at + 32, 2), let start = number(at + 42, 4),
                  at + 46 + nameLength <= bytes.count else { return nil }
            if String(decoding: bytes[at + 46..<at + 46 + nameLength], as: UTF8.self) == name {
                guard let localName = number(start + 26, 2), let localExtra = number(start + 28, 2) else { return nil }
                let from = start + 30 + localName + localExtra
                guard from + packed <= bytes.count, size > 0, size < 60_000_000 else { return nil }
                if method == 0 { return Data(bytes[from..<from + packed]) }
                guard method == 8 else { return nil }
                var out = [UInt8](repeating: 0, count: size)
                let written = bytes[from..<from + packed].withUnsafeBufferPointer {
                    compression_decode_buffer(&out, size, $0.baseAddress!, packed, nil, COMPRESSION_ZLIB)
                }
                return written == size ? Data(out) : nil
            }
            at += 46 + nameLength + extra + comment
        }
        return nil
    }

    private final class Reader: NSObject, XMLParserDelegate {
        private var contents: [PagePart.Content] = []
        private var text = "", paragraph = "", cell = ""
        private var rows: [[String]] = [], row: [String] = []
        private var tables = 0, skipped = 0, isText = false, isItem = false, lastWasItem = false
        private var lastParagraph = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            // The same words again, for old versions of Word.
            if name == "mc:Fallback" { skipped += 1 }
            guard skipped == 0 else { return }
            switch name {
            case "w:p": if tables == 0 { paragraph = ""; isItem = false }
            case "w:numPr": isItem = true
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
            if name == "mc:Fallback" { skipped -= 1; return }
            guard skipped == 0 else { return }
            switch name {
            case "w:t": isText = false
            case "w:p": if tables == 0 { addParagraph() } else { cell += " " }
            case "w:tc": if tables == 1 { row.append(cell.split(whereSeparator: \.isWhitespace).joined(separator: " ")) }
            case "w:tr": if tables == 1 { rows.append(row) }
            case "w:tbl": tables -= 1; if tables == 0 { addTable() }
            default: break
            }
        }

        private func addParagraph() {
            // Word leaves a space between paragraphs that is not in the text. Short lines, as in an address, stay together.
            let isLong = paragraph.count > 60 || lastParagraph.count > 60
            if isLong, !(isItem && lastWasItem), !text.isEmpty { text += "\n" }
            text += (isItem && !paragraph.isEmpty ? "- " : "") + paragraph + "\n"
            lastParagraph = paragraph
            lastWasItem = isItem
        }

        private func write(_ string: String) {
            if tables > 0 { cell += string } else { paragraph += string }
        }

        private func addTable() {
            let columns = rows.map(\.count).max() ?? 0
            // Tables of one column only arrange the text, and very large ones do not fit on the paper.
            guard (2...6).contains(columns), (2...40).contains(rows.count) else {
                text += rows.map { $0.filter { !$0.isEmpty }.joined(separator: ", ") }.joined(separator: "\n") + "\n"
                return
            }
            addText()
            contents.append(.table(HandwritingEngine.Table(rows: rows.map { $0 + Array(repeating: "", count: columns - $0.count) }, hasHeader: true)))
        }

        private func addText() {
            if text.contains(where: { !$0.isWhitespace }) { contents.append(.text(text)) }
            text = ""
        }

        func finish() -> [PagePart.Content] { addText(); return contents }
    }
}
