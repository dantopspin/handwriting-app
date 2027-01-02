import Foundation
import HandwritingEngine

/// Text and tables in the order they stand in a file.
nonisolated struct FoundContents {
    private(set) var all: [PagePart.Content] = []
    var text = ""

    mutating func add(_ rows: [[String]]) {
        switch TextImport.table(rows) {
        case .text(let lines)?: text += "\n" + lines + "\n"
        case let table?: endText(); all.append(table)
        case nil: break
        }
    }

    private mutating func endText() {
        if text.contains(where: { !$0.isWhitespace }) { all.append(.text(text)) }
        text = ""
    }

    mutating func finish() -> [PagePart.Content] { endText(); return all }
}

nonisolated extension String {
    /// Without line ends and double spaces.
    var oneLine: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}

// MARK: - Comma-separated values

nonisolated enum CommaFile {
    static func read(_ text: String) -> [PagePart.Content] {
        var found = FoundContents()
        found.add(rows(text).filter { $0.contains { !$0.isEmpty } })
        return found.finish()
    }

    static func rows(_ text: String) -> [[String]] {
        let text = text.replacing("\r\n", with: "\n").replacing("\r", with: "\n").replacing("\u{FEFF}", with: "")
        // Countries that write 1,5 put semicolons between the cells.
        let first = text.split(separator: "\n").prefix(10)
        let mark = ["\t", ";"].first { mark in first.allSatisfy { $0.contains(mark) } } as Character? ?? ","
        var rows: [[String]] = [], row: [String] = [], cell = "", isQuoted = false
        var rest = text[...]
        while let next = rest.popFirst() {
            if isQuoted {
                if next != "\"" { cell.append(next) } else if rest.first == "\"" { cell.append("\""); rest.removeFirst() } else { isQuoted = false }
            } else if next == "\"", cell.allSatisfy(\.isWhitespace) { cell = ""; isQuoted = true } else if next == mark { row.append(cell.oneLine); cell = "" } else if next == "\n" {
                rows.append(row + [cell.oneLine]); row = []; cell = ""
            } else { cell.append(next) }
        }
        if !cell.isEmpty || !row.isEmpty { rows.append(row + [cell.oneLine]) }
        return rows
    }
}

// MARK: - Markdown

nonisolated enum MarkdownFile {
    static func read(_ text: String) -> [PagePart.Content] {
        var found = FoundContents(), rows: [[String]] = [], isCode = false
        func cells(_ line: String) -> [String] {
            var line = line[...]
            if line.first == "|" { line = line.dropFirst() }
            if line.last == "|" { line = line.dropLast() }
            return line.split(separator: "|", omittingEmptySubsequences: false).map { plain(String($0)).oneLine }
        }
        let lines = text.replacing("\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for (index, line) in lines.enumerated() {
            let bare = line.trimmingCharacters(in: .whitespaces)
            if bare.hasPrefix("```") || bare.hasPrefix("~~~") { isCode.toggle(); continue }
            if isCode { found.text += line + "\n"; continue }
            let isRule = bare.contains("-") && bare.contains("|") && bare.allSatisfy { "|-: ".contains($0) }
            if !rows.isEmpty {
                if isRule { continue }
                if bare.contains("|") { rows.append(cells(bare)); continue }
                found.add(rows); rows = []
            } else if bare.contains("|"), index + 1 < lines.count, case let next = lines[index + 1].trimmingCharacters(in: .whitespaces),
                      next.contains("-"), next.contains("|"), next.allSatisfy({ "|-: ".contains($0) }) {
                rows = [cells(bare)]; continue
            }
            // A line of dashes only divides the text.
            if bare.count > 2, Set(bare.filter { $0 != " " }).count == 1, let sign = bare.first, "-*_=".contains(sign) { found.text += "\n"; continue }
            var words = bare.replacing(/^(>\s*)+/, with: "")
            if words.contains(/^#{1,6}\s/) {
                found.text += "\n" + plain(words.replacing(/^#+\s+|\s+#+$/, with: "")) + "\n\n"
                continue
            }
            words = words.replacing(/^[-*+]\s+(\[[ xX]\]\s+)?/, with: "• ")
            found.text += plain(words) + "\n"
        }
        found.add(rows)
        return found.finish()
    }

    /// Takes out the signs for bold, links and the like.
    private static func plain(_ text: String) -> String {
        text.replacing(/!\[([^\]]*)\]\([^)]*\)/) { $0.1 }
            .replacing(/\[([^\]]+)\]\([^)]*\)/) { $0.1 }
            .replacing(/\*\*(.+?)\*\*|__(.+?)__/) { $0.1 ?? $0.2 ?? "" }
            .replacing(/(^|[^\w*])\*([^*\s](?:[^*]*[^*\s])?)\*(?![\w*])/) { $0.1 + $0.2 }
            .replacing(/(^|[^\w])_([^_\s](?:[^_]*[^_\s])?)_(?!\w)/) { $0.1 + $0.2 }
            .replacing(/~~(.+?)~~/) { $0.1 }
            .replacing(/`([^`]+)`/) { $0.1 }
            .replacing(/\\([\\`*_{}\[\]()#+\-.!|>~])/) { $0.1 }
    }
}

// MARK: - Web pages

nonisolated enum WebFile {
    static func text(_ data: Data) -> String? {
        // Pages can say which alphabet they use.
        let head = String(decoding: data.prefix(2000), as: UTF8.self).lowercased()
        if head.contains(/charset\s*=\s*["']?(iso-8859-1|windows-1252|latin1)/), let text = String(data: data, encoding: .windowsCP1252) { return text }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .windowsCP1252)
    }

    private static let blocks: Set<String> = ["p", "div", "section", "article", "header", "footer", "main", "blockquote", "ul", "ol", "dl", "dt", "dd", "pre", "figure",
                                              "figcaption", "address", "h1", "h2", "h3", "h4", "h5", "h6", "form", "nav", "aside", "hr", "body"]
    private static let spaced: Set<String> = ["p", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "ul", "ol", "dl", "pre", "hr"]
    private static let hidden: Set<String> = ["script", "style", "head", "template", "noscript", "svg", "math", "nav", "select", "button"]

    static func read(_ page: String) -> [PagePart.Content] {
        var found = FoundContents(), rest = page[...]
        var rows: [[String]] = [], row: [String] = [], cell = "", tables = 0, lists: [Int?] = [], isPre = false

        func write(_ words: String) {
            if tables > 0 { cell += words; return }
            if isPre { found.text += words; return }
            let isStart = found.text.isEmpty || found.text.last?.isWhitespace == true
            let line = words.replacing(/[ \t\r\n]+/, with: " ")
            found.text += isStart && line.first == " " ? String(line.dropFirst()) : line
        }
        func end(_ gap: String) {
            if tables > 0 { cell += " "; return }
            while found.text.last == " " { found.text.removeLast() }
            guard !found.text.isEmpty, !found.text.hasSuffix("\n\n") else { return }
            found.text += found.text.hasSuffix("\n") ? String(gap.dropFirst()) : gap
        }

        while !rest.isEmpty {
            guard let open = rest.firstIndex(of: "<") else { write(letters(String(rest))); break }
            if open > rest.startIndex { write(letters(String(rest[..<open]))) }
            rest = rest[open...]
            if rest.hasPrefix("<!--") {
                rest = rest.range(of: "-->").map { rest[$0.upperBound...] } ?? ""
                continue
            }
            // "a < b" is not a tag.
            guard let sign = rest.dropFirst().first, sign.isLetter || "/!?".contains(sign) else { write("<"); rest = rest.dropFirst(); continue }
            guard let close = rest.firstIndex(of: ">") else { break }
            let inside = rest[rest.index(after: open)..<close]
            rest = rest[rest.index(after: close)...]
            let isEnd = inside.first == "/"
            let name = String((isEnd ? inside.dropFirst() : inside).prefix { !$0.isWhitespace && $0 != "/" }).lowercased().split(separator: ":").last.map(String.init) ?? ""
            if hidden.contains(name) {
                if !isEnd, inside.last != "/", let stop = rest.range(of: "</\(name)", options: .caseInsensitive) {
                    rest = rest[stop.upperBound...]
                    rest = rest.firstIndex(of: ">").map { rest[rest.index(after: $0)...] } ?? ""
                }
                continue
            }
            switch name {
            case "br": if tables > 0 { cell += " " } else { found.text += "\n" }
            case "ul", "ol":
                if isEnd { _ = lists.popLast() } else { lists.append(name == "ol" ? 0 : nil) }
                end(lists.count > (isEnd ? 0 : 1) ? "\n" : "\n\n")
            case "li":
                end("\n")
                guard !isEnd, tables == 0 else { break }
                if let last = lists.last, let count = last { lists[lists.count - 1] = count + 1; found.text += "\(count + 1). " } else { found.text += "• " }
            case "table":
                if !isEnd { if tables == 0 { end("\n"); rows = [] }; tables += 1 } else if tables > 0 {
                    tables -= 1
                    if tables == 0 { found.add(rows); cell = "" }
                }
            case "tr" where tables == 1:
                if !row.isEmpty { rows.append(row) }
                row = []
            case "td" where tables == 1, "th" where tables == 1:
                if isEnd { row.append(cell.oneLine) }
                cell = ""
            case "pre": isPre = !isEnd; end("\n\n")
            case _ where blocks.contains(name):
                // The dot and its words stay on one line.
                if !isEnd, found.text.hasSuffix("• ") || found.text.hasSuffix(". ") && !lists.isEmpty { break }
                end(spaced.contains(name) && lists.isEmpty ? "\n\n" : "\n")
            default: break
            }
        }
        return found.finish()
    }

    private static let names = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "hellip": "…", "lsquo": "‘", "rsquo": "’",
                                "ldquo": "“", "rdquo": "”", "sbquo": "‚", "bdquo": "„", "laquo": "«", "raquo": "»", "bull": "•", "middot": "·", "copy": "©", "reg": "®", "trade": "™",
                                "euro": "€", "pound": "£", "yen": "¥", "cent": "¢", "deg": "°", "times": "×", "divide": "÷", "plusmn": "±", "frac12": "½", "frac14": "¼", "frac34": "¾",
                                "sect": "§", "para": "¶", "iexcl": "¡", "iquest": "¿", "szlig": "ß", "aelig": "æ", "AElig": "Æ", "oelig": "œ", "OElig": "Œ", "oslash": "ø", "Oslash": "Ø",
                                "eth": "ð", "thorn": "þ", "shy": "", "ensp": " ", "emsp": " ", "thinsp": " ", "zwnj": "", "zwj": "", "minus": "−", "ne": "≠", "le": "≤", "ge": "≥"]
    private static let accents = ["acute": "\u{301}", "grave": "\u{300}", "circ": "\u{302}", "uml": "\u{308}", "tilde": "\u{303}", "cedil": "\u{327}", "ring": "\u{30A}", "caron": "\u{30C}"]

    /// "&eacute;" is "é".
    private static func letters(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[A-Za-z][A-Za-z0-9]{1,8});/) { match in
            let name = String(match.1)
            if name.hasPrefix("#") {
                let isHex = name.dropFirst().first?.lowercased() == "x"
                return UInt32(name.dropFirst(isHex ? 2 : 1), radix: isHex ? 16 : 10).flatMap(Unicode.Scalar.init).map { String($0) } ?? ""
            }
            if let sign = names[name] { return sign }
            if let accent = accents[String(name.dropFirst())] { return (String(name.prefix(1)) + accent).precomposedStringWithCanonicalMapping }
            return String(match.0)
        }
    }
}

/// A book is a zip archive of web pages.
nonisolated enum BookFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        let zip = ZipFile(data)
        guard let root = zip.file(named: "META-INF/container.xml").flatMap({ XMLAttributes.of("rootfile", in: $0) })?.first?["full-path"],
              let package = zip.file(named: root), let items = XMLAttributes.of("item", in: package), let order = XMLAttributes.of("itemref", in: package)
        else { throw TextImport.Problem.unreadable }
        // Bought books are locked. Some only hide their fonts, which does not matter here.
        let locked = Set((zip.file(named: "META-INF/encryption.xml").flatMap { XMLAttributes.of("CipherReference", in: $0) } ?? []).compactMap { $0["URI"]?.removingPercentEncoding })
        let folder = root.split(separator: "/").dropLast().map(String.init)
        let places = Dictionary(items.compactMap { item in item["id"].flatMap { id in item["href"].map { (id, $0) } } }, uniquingKeysWith: { first, _ in first })
        var contents: [PagePart.Content] = [], words = 0
        for item in order where item["linear"] != "no" && words <= TextImport.mostWords {
            guard let href = item["idref"].flatMap({ places[$0] })?.removingPercentEncoding else { continue }
            var path = folder
            for step in href.split(separator: "/") { if step == ".." { _ = path.popLast() } else if step != "." { path.append(String(step)) } }
            let name = path.joined(separator: "/")
            guard !locked.contains(name) else { throw TextImport.Problem.locked }
            guard let page = zip.file(named: name).flatMap(WebFile.text) else { continue }
            let new = WebFile.read(page)
            words += new.reduce(0) { $0 + PagePart(content: $1).plain.split(whereSeparator: \.isWhitespace).count }
            contents.join(new)
        }
        return contents
    }
}

nonisolated extension [PagePart.Content] {
    /// Two texts after each other become one.
    mutating func join(_ new: [PagePart.Content]) {
        for content in new {
            if case .text(let more) = content, case .text(let text)? = last { self[count - 1] = .text(text + "\n\n" + more) } else { append(content) }
        }
    }
}

// MARK: - Excel

nonisolated enum SheetFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        let zip = ZipFile(data)
        guard let book = zip.file(named: "xl/workbook.xml"), let sheets = XMLAttributes.of("sheet", in: book),
              let links = zip.file(named: "xl/_rels/workbook.xml.rels").flatMap({ XMLAttributes.of("Relationship", in: $0) })
        else { throw TextImport.Problem.unreadable }
        let targets = Dictionary(links.compactMap { link in link["Id"].flatMap { id in link["Target"].map { (id, $0) } } }, uniquingKeysWith: { first, _ in first })
        let words = zip.file(named: "xl/sharedStrings.xml").map { Strings.read($0) } ?? []
        let styles = zip.file(named: "xl/styles.xml").map { Styles.read($0) } ?? []
        let isFrom1904 = ["1", "true"].contains(XMLAttributes.of("workbookPr", in: book)?.first?["date1904"])
        let shown = sheets.filter { $0["state"] == nil || $0["state"] == "visible" }
        var tables: [(name: String, rows: [[String]])] = []
        for sheet in shown {
            guard let target = (sheet["r:id"] ?? sheet.first { $0.key.hasSuffix(":id") }?.value).flatMap({ targets[$0] }),
                  let xml = zip.file(named: target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target) else { continue }
            let rows = Cells.read(xml, words: words, styles: styles, isFrom1904: isFrom1904)
            tables.append((sheet["name"] ?? "", rows))
        }
        return contents(tables)
    }

    /// All sheets that have something on them, with their names where there is more than one.
    static func contents(_ all: [(name: String, rows: [[String]])]) -> [PagePart.Content] {
        let tables = all.filter { !$0.rows.isEmpty }
        var found = FoundContents()
        for table in tables {
            if tables.count > 1 { found.text += "\n" + table.name + "\n" }
            found.add(table.rows)
        }
        return found.finish()
    }

    /// What a number means: 0.5 can be a half, 50% or noon.
    enum Style { case general, decimals(Int), percent(Int), date, time, dateAndTime
        /// Money, with what stands before and after the number.
        case money(Int, String, String)
    }

    private final class Strings: NSObject, XMLParserDelegate {
        private var all: [String] = [], text = "", isText = false, skipped = 0

        static func read(_ xml: Data) -> [String] {
            let reader = Strings(), parser = XMLParser(data: xml)
            parser.delegate = reader
            parser.parse()
            return reader.all
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            switch name.local {
            case "si": text = ""
            case "rPh": skipped += 1
            case "t": isText = skipped == 0
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if isText { text += string } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name.local {
            case "si": all.append(text.oneLine)
            case "rPh": skipped -= 1
            case "t": isText = false
            default: break
            }
        }
    }

    private final class Styles: NSObject, XMLParserDelegate {
        private var codes: [Int: String] = [:], all: [Style] = [], isCells = false

        static func read(_ xml: Data) -> [Style] {
            let reader = Styles(), parser = XMLParser(data: xml)
            parser.delegate = reader
            parser.parse()
            return reader.all
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            switch name.local {
            case "numFmt": if let id = attributes["numFmtId"].flatMap({ Int($0) }) { codes[id] = attributes["formatCode"] }
            case "cellXfs": isCells = true
            case "xf" where isCells: all.append(SheetFile.style(attributes["numFmtId"].flatMap { Int($0) } ?? 0, codes: codes))
            default: break
            }
        }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { if name.local == "cellXfs" { isCells = false } }
    }

    /// From the number of a format and, for those somebody made, its code.
    static func style(_ id: Int, codes: [Int: String]) -> Style {
        switch id {
        case 0, 49: return .general
        case 1, 3, 37, 38: return .decimals(0)
        case 2, 4, 39, 40: return .decimals(2)
        case 5, 6, 41, 42: if codes[id] == nil { return .decimals(0) }
        case 7, 8, 43, 44: if codes[id] == nil { return .decimals(2) }
        case 9: return .percent(0)
        case 10: return .percent(2)
        case 14...17, 27...31, 36, 50...58: return .date
        case 18...21, 32...35, 45...47: return .time
        case 22: return .dateAndTime
        default: break
        }
        // "[$€-407]" is the sign for euros and the country.
        let plain = codes[id]?.split(separator: ";").first.map(String.init)?.replacing(/\[\$([^\]\-]*)(-[^\]]*)?\]/) { $0.1 }.replacing(/[\\"]/, with: "") ?? ""
        let sign = plain.first { "$€£¥₽₴₸₹₺₩₪".contains($0) }.map { String($0) }
        // Words, colours and countries in the code are not part of the number.
        guard let code = codes[id]?.split(separator: ";").first.map(String.init)?.replacing(/"[^"]*"|\[[^\]]*\]|\\.|_.|\*./, with: "").lowercased(), code != "general" else { return .general }
        let hasDate = code.contains("y") || code.contains("d"), hasTime = code.contains("h") || code.contains("s")
        if hasDate { return hasTime ? .dateAndTime : .date }
        if hasTime { return .time }
        if code.contains("m") { return .date }
        guard code.contains(where: { "0#".contains($0) }) else { return .general }
        let decimals = code.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.prefix { "0#?".contains($0) }.count ?? 0
        if let sign, let place = plain.range(of: sign), let number = plain.firstIndex(where: { "0#".contains($0) }) {
            return place.lowerBound < number ? .money(decimals, sign, "") : .money(decimals, "", " " + sign)
        }
        return code.contains("%") ? .percent(decimals) : .decimals(decimals)
    }

    static func words(_ number: Double, as style: Style, isFrom1904: Bool) -> String {
        func date(_ form: Date.FormatStyle) -> String {
            // Excel counts days from the end of 1899, without time zones.
            let date = Date(timeIntervalSince1970: ((number - (isFrom1904 ? 24_107 : 25_569)) * 86_400).rounded())
            var form = form
            form.timeZone = .gmt
            return date.formatted(form)
        }
        return switch style {
        case .general: number.formatted(.number.grouping(.never).precision(.fractionLength(0...6)))
        case .decimals(let count): number.formatted(.number.precision(.fractionLength(count)))
        case .percent(let count): number.formatted(.percent.precision(.fractionLength(count)))
        case .money(let count, let before, let after): (number < 0 ? "−" : "") + before + abs(number).formatted(.number.precision(.fractionLength(count))) + after
        case .date: date(.init(date: .numeric, time: .omitted))
        case .time: date(.init(date: .omitted, time: .shortened))
        case .dateAndTime: date(.init(date: .numeric, time: .shortened))
        }
    }

    private final class Cells: NSObject, XMLParserDelegate {
        private let words: [String], styles: [Style], isFrom1904: Bool
        private var rows: [[String]] = [], row: [String] = [], value = "", kind = "", style = Style.general, column = 0, isValue = false, isHidden = false

        private init(words: [String], styles: [Style], isFrom1904: Bool) { self.words = words; self.styles = styles; self.isFrom1904 = isFrom1904 }

        static func read(_ xml: Data, words: [String], styles: [Style], isFrom1904: Bool) -> [[String]] {
            let reader = Cells(words: words, styles: styles, isFrom1904: isFrom1904), parser = XMLParser(data: xml)
            parser.delegate = reader
            parser.parse()
            return tidy(reader.rows)
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            switch name.local {
            case "row": row = []; column = 0; isHidden = ["1", "true"].contains(attributes["hidden"])
            case "c":
                // "C7" is the third column. Empty cells are left out of the file.
                // No sheet has a column with more than three letters.
                let letters = attributes["r"]?.prefix { $0.isLetter }.prefix(4).utf8.reduce(0) { $0 * 26 + Int($1 & 0x1F) } ?? 0
                if letters > 0 { column = letters - 1 }
                kind = attributes["t"] ?? "n"; value = ""
                style = attributes["s"].flatMap { Int($0) }.flatMap { styles.indices.contains($0) ? styles[$0] : nil } ?? .general
            case "v", "t": isValue = true
            case "rPh": isValue = false
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if isValue { value += string } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name.local {
            case "v", "t": isValue = false
            case "c":
                defer { column += 1 }
                let text = written
                guard !text.isEmpty, column < 200 else { return }
                row += Array(repeating: "", count: max(0, column + 1 - row.count))
                row[column] = text
            case "row":
                if !isHidden { rows.append(row) }
                if rows.count > 2000 { parser.abortParsing() }
            default: break
            }
        }

        private var written: String {
            switch kind {
            case "s": return Int(value).flatMap { words.indices.contains($0) ? words[$0] : nil } ?? ""
            case "str", "inlineStr", "e": return value.oneLine
            case "b": return value == "1" ? "✓" : ""
            default: return Double(value).map { SheetFile.words($0, as: style, isFrom1904: isFrom1904) } ?? value.oneLine
            }
        }
    }

    /// Without the empty rows and columns.
    static func tidy(_ rows: [[String]]) -> [[String]] {
        let full = rows.filter { $0.contains { !$0.isEmpty } }
        let columns = (0..<(full.map(\.count).max() ?? 0)).filter { column in full.contains { column < $0.count && !$0[column].isEmpty } }
        return full.map { row in columns.map { $0 < row.count ? row[$0] : "" } }
    }
}

// MARK: - OpenDocument

/// Files from LibreOffice and the like: text, tables and slides all have the same form.
nonisolated enum OpenFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        let zip = ZipFile(data)
        if let list = zip.file(named: "META-INF/manifest.xml"), XMLAttributes.of("manifest:algorithm", in: list)?.isEmpty == false { throw TextImport.Problem.locked }
        guard let xml = zip.file(named: "content.xml") else { throw TextImport.Problem.unreadable }
        let reader = Reader()
        // Some lists have their looks in the file of styles.
        if let styles = zip.file(named: "styles.xml") {
            let parser = XMLParser(data: styles)
            parser.delegate = reader
            parser.parse()
        }
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        guard parser.parse() else { throw TextImport.Problem.unreadable }
        return reader.finish()
    }

    private final class Reader: NSObject, XMLParserDelegate {
        private static let left: Set<String> = ["office:annotation", "text:tracked-changes", "presentation:notes", "text:note", "table:covered-table-cell", "text:ruby-text", "svg:title", "svg:desc"]
        private var found = FoundContents(), paragraph = "", depth = 0, skipped = 0
        private var tables = 0, rows: [[String]] = [], row: [String] = [], cell = "", cellTimes = 1, rowTimes = 1, items = 0, startsItem = false
        private var isSheet = false, lastWasLong = false, isBody = false, lists = OpenLists()

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            // The file of styles has words too, at the head and foot of a page.
            if name == "office:body" { isBody = true }
            if isBody || name.hasPrefix("text:list-") { lists.start(name, attributes) }
            guard isBody else { return }
            if Self.left.contains(name) { skipped += 1 }
            guard skipped == 0 else { return }
            func times(_ key: String) -> Int { max(1, attributes[key].flatMap { Int($0) } ?? 1) }
            switch name {
            case "office:spreadsheet": isSheet = true
            case "text:p", "text:h": depth += 1; if depth == 1 { paragraph = "" }
            case "text:s": paragraph += " "
            case "text:tab": paragraph += " "
            case "text:line-break": paragraph += tables > 0 ? " " : "\n"
            case "text:list-item": items += 1; startsItem = true
            case "table:table": tables += 1; if tables == 1 { rows = [] }
            case "table:table-row": if tables == 1 { row = []; rowTimes = times("table:number-rows-repeated") }
            case "table:table-cell": if tables == 1 { cell = ""; cellTimes = times("table:number-columns-repeated") }
            case "draw:page": found.text += "\n\n"
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard depth > 0, skipped == 0 else { return }
            // Line ends in the file mean nothing.
            paragraph += string.replacing(/[ \t\r\n]+/, with: " ")
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if isBody || name == "text:list-style" { lists.end(name) }
            guard isBody else { return }
            if Self.left.contains(name) { skipped -= 1; return }
            guard skipped == 0 else { return }
            switch name {
            case "text:p", "text:h":
                depth -= 1
                guard depth == 0 else { return }
                let sign = items > 0 && startsItem ? lists.next() : nil
                startsItem = false
                if tables > 0 { cell += (sign?.number ?? "") + paragraph + " "; return }
                let isItem = items > 0, isLong = paragraph.count > 60
                if name == "text:h" || !isItem && (isLong || lastWasLong), !found.text.isEmpty { found.text += "\n" }
                found.text += (paragraph.isEmpty ? "" : sign?.text ?? "") + paragraph + "\n" + (name == "text:h" ? "\n" : "")
                lastWasLong = isLong && !isItem
            case "text:list-item": items -= 1
            case "table:table-cell":
                // A sheet has thousands of empty cells at its end, written as one.
                if tables == 1 { row += Array(repeating: cell.oneLine, count: cell.allSatisfy(\.isWhitespace) ? min(cellTimes, 50) : min(cellTimes, 200)) }
            case "table:table-row":
                if tables == 1, row.contains(where: { !$0.isEmpty }) { rows += Array(repeating: row, count: min(rowTimes, 200)) }
            case "table:table": tables -= 1; if tables == 0 { found.add(SheetFile.tidy(rows)) }
            default: break
            }
        }

        func finish() -> [PagePart.Content] { found.finish() }
    }
}

nonisolated extension String {
    /// The name of an XML element without the letters before the colon.
    var local: String { lastIndex(of: ":").map { String(self[index(after: $0)...]) } ?? self }
}

/// The attributes of all elements with one name.
nonisolated final class XMLAttributes: NSObject, XMLParserDelegate {
    private let name: String
    private var found: [[String: String]] = []

    private init(_ name: String) { self.name = name }

    static func of(_ name: String, in xml: Data) -> [[String: String]]? {
        let reader = XMLAttributes(name), parser = XMLParser(data: xml)
        parser.delegate = reader
        return parser.parse() ? reader.found : nil
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        if element == name || element.local == name { found.append(attributes) }
    }
}

// MARK: - Old Word files

/// Word wrote these until 2007: a small disk with files in it, one of them the text. See Microsoft's [MS-CFB] and [MS-DOC].
nonisolated enum OldWordFile {
    static func read(_ data: Data) throws -> [PagePart.Content] {
        guard let disk = OldDisk(data), let text = disk.file(named: "WordDocument"), text.number(0, 2) == 0xA5EC, let flags = text.number(0x0A, 2) else { throw TextImport.Problem.unreadable }
        guard flags & 0x0100 == 0 else { throw TextImport.Problem.locked }
        // Files from before Word 97 are built in another way.
        guard let version = text.number(2, 2), version >= 0xC1, let lists = disk.file(named: flags & 0x0200 != 0 ? "1Table" : "0Table"),
              let length = text.number(0x4C, 4), let piecesAt = text.number(0x01A2, 4), let piecesSize = text.number(0x01A6, 4), piecesAt + piecesSize <= lists.count
        else { throw TextImport.Problem.unreadable }

        // The text lies in pieces, in the order in which it was typed.
        var at = piecesAt
        while lists.number(at, 1) == 1, let size = lists.number(at + 1, 2) { at += 3 + size }
        guard lists.number(at, 1) == 2, let size = lists.number(at + 1, 4), size >= 16, at + 5 + size <= lists.count else { throw TextImport.Problem.unreadable }
        at += 5
        let count = (size - 4) / 12
        let marks = Paragraphs(text: text, lists: lists)
        var reader = Reader()
        for piece in 0..<count {
            guard let from = lists.number(at + piece * 4, 4), let to = lists.number(at + piece * 4 + 4, 4), from < to,
                  let place = lists.number(at + (count + 1) * 4 + piece * 8 + 2, 4) else { continue }
            let isNarrow = place & 0x4000_0000 != 0, start = isNarrow ? (place & 0x3FFF_FFFF) / 2 : place & 0x3FFF_FFFF, width = isNarrow ? 1 : 2
            // After the text come footnotes, headers and the like.
            for index in 0..<(min(to, length) - min(from, length)) {
                guard let code = text.number(start + index * width, width) else { throw TextImport.Problem.unreadable }
                let unit = isNarrow && (0x80...0x9F).contains(code) ? narrow[code - 0x80] : UInt16(code)
                reader.take(unit, mark: unit == 7 || unit == 13 ? marks.mark(at: start + index * width) : nil)
            }
        }
        return reader.finish()
    }

    /// The signs that Windows put where other alphabets have none.
    private static let narrow: [UInt16] = [0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
                                           0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178]

    struct Mark { var isInTable = false, endsRow = false, isItem = false }

    private struct Reader {
        private var found = FoundContents(), units: [UInt16] = [], fields: [Bool] = []
        private var rows: [[String]] = [], row: [String] = [], cell = "", last = "", lastWasItem = false

        mutating func take(_ unit: UInt16, mark: Mark?) {
            switch unit {
            // A field is its code, then what it shows: only that is read.
            case 0x13: fields.append(true)
            case 0x14: if !fields.isEmpty { fields[fields.count - 1] = false }
            case 0x15: _ = fields.popLast()
            case _ where fields.contains(true): break
            case 7, 13: end(unit, mark ?? Mark())
            case 9: units.append(32)
            case 11, 12: units.append(10)
            case 0x1E: units.append(0x2D)
            case 0..<32: break
            default: units.append(unit)
            }
        }

        private mutating func end(_ unit: UInt16, _ mark: Mark) {
            let words = String(decoding: units, as: UTF16.self)
            units = []
            if mark.isInTable || unit == 7 {
                if unit == 13 { cell += words + " " } else if mark.endsRow { rows.append(row); row = []; cell = "" } else { row.append((cell + words).oneLine); cell = "" }
                return
            }
            endTable()
            // As in new Word files: short lines, as in an address, stay together.
            if words.count > 60 || last.count > 60, !(mark.isItem && lastWasItem), !found.text.isEmpty { found.text += "\n" }
            found.text += (mark.isItem && !words.isEmpty ? "• " : "") + words + "\n"
            last = words; lastWasItem = mark.isItem
        }

        private mutating func endTable() {
            if !row.isEmpty { rows.append(row) }
            if !rows.isEmpty { found.add(rows); rows = []; row = [] }
        }

        mutating func finish() -> [PagePart.Content] {
            if !units.isEmpty { end(13, Mark()) }
            endTable()
            return found.finish()
        }
    }

    /// Which paragraphs are in tables and lists. It is kept in blocks of 512 bytes, each for a stretch of the text.
    private struct Paragraphs {
        private var ends: [Int] = [], marks: [Mark] = []

        init(text: Data, lists: Data) {
            guard let at = text.number(0x0102, 4), let size = text.number(0x0106, 4), size >= 12, at + size <= lists.count else { return }
            let blocks = (size - 4) / 8
            for block in 0..<blocks {
                guard let page = lists.number(at + (blocks + 1) * 4 + block * 4, 4).map({ ($0 & 0x3F_FFFF) * 512 }), let runs = text.number(page + 511, 1), runs <= 0x1D else { continue }
                for run in 0..<runs {
                    guard let end = text.number(page + (run + 1) * 4, 4), let word = text.number(page + (runs + 1) * 4 + run * 13, 1) else { continue }
                    ends.append(end)
                    marks.append(word == 0 ? Mark() : Self.mark(text, at: page + word * 2))
                }
            }
        }

        func mark(at place: Int) -> Mark? {
            var low = 0, high = ends.count
            while low < high { let middle = (low + high) / 2; if ends[middle] <= place { low = middle + 1 } else { high = middle } }
            return low < marks.count ? marks[low] : nil
        }

        private static func mark(_ text: Data, at place: Int) -> Mark {
            var mark = Mark()
            guard var size = text.number(place, 1) else { return mark }
            var at = place + 1
            if size == 0 { size = (text.number(at, 1) ?? 0) * 2; at += 1 } else { size = size * 2 - 1 }
            let end = min(at + size, text.count)
            at += 2
            while at + 2 < end, let code = text.number(at, 2) {
                at += 2
                let value = text.number(at, 1) ?? 0
                switch code {
                case 0x2416: mark.isInTable = value != 0
                case 0x2417: mark.endsRow = value != 0
                case 0x460B: mark.isItem = (text.number(at, 2) ?? 0) != 0
                default: break
                }
                // How long a value is stands in the first three bits of its code.
                let length = switch code >> 13 {
                case 0, 1: 1
                case 2, 4, 5: 2
                case 3: 4
                case 7: 3
                default: code == 0xD608 ? (text.number(at, 2) ?? 0) + 1 : value + 1
                }
                at += length
            }
            return mark
        }
    }
}

/// A file with files in it, as on a disk from 1995. New files with a password have the same form.
nonisolated struct OldDisk {
    private let bytes: Data, sector: Int, next: [Int], smallNext: [Int], small: Data
    private var files: [String: (start: Int, size: Int)] = [:]

    init?(_ data: Data) {
        let bytes = data.startIndex == 0 ? data : Data(data)
        guard bytes.prefix(8).elementsEqual([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]), let power = bytes.number(30, 2), power == 9 || power == 12,
              let listAt = bytes.number(48, 4), let smallAt = bytes.number(60, 4), let moreAt = bytes.number(68, 4) else { return nil }
        let sector = 1 << power, most = bytes.count / sector + 1
        func place(_ index: Int) -> Int { (index + 1) * sector }
        func chain(_ start: Int, _ next: [Int]) -> [Int] {
            var all: [Int] = [], index = start
            // A damaged file can go round in circles, but no file is longer than the disk.
            while next.indices.contains(index), all.count < min(next.count, most) { all.append(index); index = next[index] }
            return all
        }
        // Where the lists of sectors are: the first 109 in the header, the others in sectors of their own.
        var lists = (0..<109).compactMap { bytes.number(76 + $0 * 4, 4) }.filter { $0 < most }, more = moreAt, seen = 0
        while more < most, seen < most, lists.count < most {
            lists += (0..<(sector / 4 - 1)).compactMap { bytes.number(place(more) + $0 * 4, 4) }.filter { $0 < most }
            more = bytes.number(place(more) + sector - 4, 4) ?? most
            seen += 1
        }
        let next = lists.prefix(most).flatMap { list in (0..<sector / 4).map { bytes.number(place(list) + $0 * 4, 4) ?? 0xFFFF_FFFF } }
        func join(_ sectors: [Int]) -> Data {
            sectors.reduce(into: Data()) { all, index in let from = place(index); if from < bytes.count { all.append(bytes[from..<min(from + sector, bytes.count)]) } }
        }
        let names = join(chain(listAt, next)), smallList = join(chain(smallAt, next))
        var small = Data()
        for entry in 0..<names.count / 128 {
            let at = entry * 128
            guard let kind = names.number(at + 66, 1), kind == 2 || kind == 5, let length = names.number(at + 64, 2), length >= 2, length <= 64,
                  let start = names.number(at + 116, 4), let size = names.number(at + 120, 4) else { continue }
            if kind == 5 { small = join(chain(start, next)); continue }
            let name = String(decoding: (0..<length / 2 - 1).map { UInt16(names.number(at + $0 * 2, 2) ?? 0) }, as: UTF16.self)
            if files[name] == nil { files[name] = (start, size) }
        }
        self.bytes = bytes; self.sector = sector; self.next = next; self.small = small
        smallNext = (0..<smallList.count / 4).map { smallList.number($0 * 4, 4) ?? 0xFFFF_FFFF }
    }

    /// Word, Excel and PowerPoint put a file with a password into one of these.
    var isLocked: Bool { files["EncryptedPackage"] != nil }

    func file(named name: String) -> Data? {
        // Some programs write the names in capitals.
        guard let file = files[name] ?? files.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame })?.value else { return nil }
        let isSmall = file.size < 4096, next = isSmall ? smallNext : self.next, from = isSmall ? small : bytes, length = isSmall ? 64 : sector
        var all = Data(), index = file.start, steps = 0
        while next.indices.contains(index), all.count < file.size, steps < next.count {
            let at = (isSmall ? index : index + 1) * length
            guard at < from.count else { break }
            all.append(from[at..<min(at + length, from.count)])
            index = next[index]; steps += 1
        }
        return all.count >= file.size ? all.prefix(file.size) : nil
    }
}

nonisolated extension Data {
    /// A number with its smallest part first. Only for data that starts at 0.
    func number(_ at: Int, _ size: Int) -> Int? {
        guard at >= 0, at + size <= count else { return nil }
        var all = 0
        for index in 0..<size { all |= Int(self[at + index]) << (8 * index) }
        return all
    }
}
