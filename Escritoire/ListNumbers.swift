import Foundation

// Word, PowerPoint and OpenDocument do not write the numbers of a list into the text. They say how to count.

nonisolated extension String {
    /// A number to count with. A damaged file can say anything.
    var listNumber: Int? { Int(self).map { min(100_000, max(-100_000, $0)) } }
}

/// How the numbers of a list are written.
nonisolated enum NumberStyle: Equatable {
    case digits, twoDigits, small, capital, smallRoman, capitalRoman

    func words(_ number: Int) -> String {
        switch self {
        case .digits: return String(number)
        case .twoDigits: return number < 10 ? "0\(number)" : String(number)
        case .small, .capital:
            guard (1...260).contains(number) else { return String(number) }
            // After z comes aa, then bb.
            let letter = String(UnicodeScalar(UInt8((self == .small ? 97 : 65) + (number - 1) % 26)))
            return String(repeating: letter, count: (number - 1) / 26 + 1)
        case .smallRoman, .capitalRoman:
            guard (1...3999).contains(number) else { return String(number) }
            var left = number, all = ""
            for (value, sign) in [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] {
                while left >= value { all += sign; left -= value }
            }
            return self == .smallRoman ? all : all.uppercased()
        }
    }
}

/// What stands before an item: a dot, or a number that belongs to the text.
nonisolated enum ItemSign: Equatable {
    case dot, number(String)

    var text: String {
        switch self {
        case .dot: "• "
        // "2 eggs" would be a different thing from "2. eggs".
        case .number(let number): number + (number.allSatisfy(\.isNumber) || number.allSatisfy(\.isLetter) ? ". " : " ")
        }
    }
    var number: String? { if case .number = self { text } else { nil } }
}

// MARK: - Word

/// The lists of a Word file, from "numbering.xml" and the styles that belong to a list.
nonisolated final class WordLists {
    private struct Level {
        // Without a start, a list begins at 0.
        var start = 0, format = "decimal", text = "", usesDigits = false
        /// Counts from the start again after an item on this level (the first is 1) or above it. 0 is never.
        var restart: Int?
    }
    private struct Kind { var levels: [Int: Level] = [:], link: String?, name: String? }
    private struct List { var kind = "", starts: [Int: Int] = [:], levels: [Int: Level] = [:] }
    private struct Style { var list: String?, level: Int?, parent: String? }

    private var kinds: [String: Kind] = [:], lists: [String: List] = [:], styles: [String: Style] = [:]
    /// The last number on each level. Two lists of one kind go on counting together.
    private var counts: [String: [Int: Int]] = [:], begun: Set<String> = []

    init(numbering: Data?, styles: Data?) {
        for xml in [numbering, styles].compactMap(\.self) {
            let reader = Reader(self), parser = XMLParser(data: xml)
            parser.delegate = reader
            parser.parse()
        }
    }

    /// The sign of the next paragraph. Each call counts.
    func next(list: String?, level: Int?, style: String?) -> ItemSign? {
        var list = list, level = level, parent = style, steps = 0
        while let name = parent, let style = styles[name], steps < 20, list == nil || level == nil {
            if list == nil { list = style.list; level = level ?? style.level }
            parent = list == nil ? style.parent : nil
            steps += 1
        }
        // 0 takes a paragraph out of its list.
        guard let list, list != "0" else { return nil }
        guard let found = lists[list] else { return .dot }
        let at = min(8, max(0, level ?? 0))
        var kind = found.kind
        if let link = kinds[kind]?.link, let real = kinds.first(where: { $0.value.name == link && !$0.value.levels.isEmpty })?.key { kind = real }
        func look(_ index: Int) -> Level? { found.levels[index] ?? kinds[kind]?.levels[index] }
        guard let here = look(at) else { return .dot }
        var count = counts[kind] ?? [:]
        if begun.insert("\(list) \(at)").inserted, let start = found.starts[at] { count[at] = start } else { count[at] = count[at].map { $0 + 1 } ?? here.start }
        count = count.filter { index, _ in index <= at || look(index)?.restart.map { at >= $0 } == true }
        for index in 0..<at where count[index] == nil { count[index] = look(index)?.start ?? 1 }
        counts[kind] = count
        guard here.format != "bullet" else { return .dot }
        var text = here.text
        for index in 0...at { text = text.replacingOccurrences(of: "%\(index + 1)", with: Self.words(count[index] ?? 1, here.usesDigits ? "decimal" : look(index)?.format ?? "decimal")) }
        return text.allSatisfy(\.isWhitespace) ? nil : .number(text.oneLine)
    }

    private static func words(_ number: Int, _ format: String) -> String {
        if format == "none" { return "" }
        if format == "ordinal" {
            let last = number % 100 / 10 == 1 ? 0 : number % 10
            return String(number) + (last == 1 ? "st" : last == 2 ? "nd" : last == 3 ? "rd" : "th")
        }
        let style: NumberStyle = switch format {
        case "decimalZero": .twoDigits
        case "lowerLetter": .small
        case "upperLetter": .capital
        case "lowerRoman": .smallRoman
        case "upperRoman": .capitalRoman
        default: .digits
        }
        return style.words(number)
    }

    private final class Reader: NSObject, XMLParserDelegate {
        private let lists: WordLists
        private var kind: String?, list: String?, style: String?, level: Int?, skipped = 0

        init(_ lists: WordLists) { self.lists = lists }

        private func change(_ body: (inout Level) -> Void) {
            guard let level else { return }
            if let kind { body(&lists.kinds[kind, default: Kind()].levels[level, default: Level()]) } else if let list { body(&lists.lists[list, default: List()].levels[level, default: Level()]) }
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            // How it was before a change that Word keeps track of.
            if name == "w:pPrChange" || name == "mc:Fallback" { skipped += 1 }
            guard skipped == 0 else { return }
            let value = attributes["w:val"], number = value.flatMap(\.listNumber)
            switch name {
            case "w:abstractNum": kind = attributes["w:abstractNumId"]; if let kind { lists.kinds[kind] = Kind() }
            case "w:numStyleLink": if let kind { lists.kinds[kind]?.link = value }
            case "w:styleLink": if let kind { lists.kinds[kind]?.name = value }
            case "w:num": list = attributes["w:numId"]; if let list { lists.lists[list] = List() }
            case "w:abstractNumId": if let list, let value { lists.lists[list]?.kind = value }
            case "w:lvlOverride": level = attributes["w:ilvl"].flatMap(\.listNumber)
            case "w:startOverride": if let list, let level, let number { lists.lists[list]?.starts[level] = number }
            case "w:lvl": level = attributes["w:ilvl"].flatMap(\.listNumber); change { $0 = Level() }
            case "w:start": if let number { change { $0.start = number } }
            case "w:numFmt": if let value { change { $0.format = value } }
            case "w:lvlRestart": if let number { change { $0.restart = number } }
            case "w:isLgl": change { $0.usesDigits = !["0", "false"].contains(value) }
            case "w:lvlText": if let value { change { $0.text = value } }
            case "w:style": style = attributes["w:type"] == "paragraph" ? attributes["w:styleId"] : nil; if let style { lists.styles[style] = Style() }
            case "w:basedOn": if let style { lists.styles[style]?.parent = value }
            case "w:numId": if let style { lists.styles[style]?.list = value }
            case "w:ilvl": if let style { lists.styles[style]?.level = number }
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "w:pPrChange", "mc:Fallback": skipped -= 1
            case "w:abstractNum": kind = nil
            case "w:num": list = nil
            case "w:style": style = nil
            case "w:lvl": if list == nil { level = nil }
            case "w:lvlOverride": level = nil
            default: break
            }
        }
    }
}

// MARK: - PowerPoint

/// Counts the items in one box of a slide.
nonisolated struct SlideCounter {
    private var last: [Int: (kind: String, number: Int)] = [:]

    /// A paragraph without a number ends the lists on its own level and below it.
    mutating func skip(level: Int) { last = last.filter { $0.key < level } }

    /// - Parameter kind: such as "arabicPeriod" or "alphaLcParenR".
    mutating func next(_ kind: String, start: Int, level: Int) -> String {
        let id = "\(kind) \(start)"
        let number = last[level].flatMap { $0.kind == id ? $0.number + 1 : nil } ?? start
        skip(level: level)
        last[level] = (id, number)
        let style: NumberStyle = kind.hasPrefix("alphaLc") ? .small : kind.hasPrefix("alphaUc") ? .capital : kind.hasPrefix("romanLc") ? .smallRoman : kind.hasPrefix("romanUc") ? .capitalRoman : .digits
        let words = style.words(number)
        return kind.hasSuffix("ParenBoth") ? "(\(words))" : kind.hasSuffix("ParenR") ? words + ")" : kind.hasSuffix("Plain") ? words : words + "."
    }
}

// MARK: - OpenDocument

/// The lists of an OpenDocument file. Their looks are told before the text begins.
nonisolated struct OpenLists {
    private struct Level { var format: String?, before = "", after = "", start = 1, shown = 1 }

    private var looks: [String: [Int: Level]] = [:], look: String?
    private var open: [(style: String, id: String?)] = [], counts: [Int: Int] = [:]
    private var byStyle: [String: [Int: Int]] = [:], byID: [String: [Int: Int]] = [:]
    /// The number that the next item was told to have.
    private var told: Int?

    mutating func start(_ name: String, _ attributes: [String: String]) {
        func number(_ key: String) -> Int? { attributes[key].flatMap(\.listNumber) }
        switch name {
        case "text:list-style": look = attributes["style:name"]; if let look { looks[look] = [:] }
        case "text:list-level-style-number":
            guard let look, let level = number("text:level") else { return }
            looks[look]?[level] = Level(format: attributes["style:num-format"] ?? "", before: attributes["style:num-prefix"] ?? "", after: attributes["style:num-suffix"] ?? "",
                                        start: number("text:start-value") ?? 1, shown: max(1, number("text:display-levels") ?? 1))
        case "text:list-level-style-bullet", "text:list-level-style-image": if let look, let level = number("text:level") { looks[look]?[level] = Level() }
        case "text:list":
            let style = attributes["text:style-name"] ?? open.last?.style ?? ""
            if open.isEmpty { counts = attributes["text:continue-list"].flatMap { byID[$0] } ?? (attributes["text:continue-numbering"] == "true" ? byStyle[style] : nil) ?? [:] }
            open.append((style, attributes["xml:id"]))
        case "text:list-item": told = number("text:start-value")
        default: break
        }
    }

    mutating func end(_ name: String) {
        if name == "text:list-style" { look = nil }
        guard name == "text:list", let list = open.popLast() else { return }
        if let id = list.id { byID[id] = counts }
        if open.isEmpty { byStyle[list.style] = counts }
    }

    /// The sign of the item that begins. Each call counts.
    mutating func next() -> ItemSign? {
        let at = open.count
        guard let style = open.last?.style, let look = looks[style]?[at], let format = look.format else { return at > 0 ? .dot : nil }
        counts[at] = told ?? counts[at].map { $0 + 1 } ?? look.start
        told = nil
        counts = counts.filter { $0.key <= at }
        let words = (max(1, at - look.shown + 1)...at).compactMap { level -> String? in
            guard let format = looks[style]?[level]?.format, !format.isEmpty else { return nil }
            let style: NumberStyle = switch format { case "a": .small; case "A": .capital; case "i": .smallRoman; case "I": .capitalRoman; default: .digits }
            return style.words(counts[level] ?? looks[open[0].style]?[level]?.start ?? 1)
        }
        return format.isEmpty || words.isEmpty ? nil : .number((look.before + words.joined(separator: ".") + look.after).oneLine)
    }
}
