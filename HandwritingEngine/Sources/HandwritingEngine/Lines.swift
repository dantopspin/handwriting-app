import Foundation

/// How one line of text is set.
public struct LineStyle: Codable, Sendable, Hashable {
    public enum Alignment: String, Codable, CaseIterable, Sendable { case left, middle, right }

    /// How large its letters are, beside those of the page.
    public enum Size: String, Codable, CaseIterable, Sendable {
        case small, normal, large

        var factor: Double {
            switch self {
            case .small: 0.78
            case .normal: 1
            case .large: 1.45
            }
        }
    }

    public var isTitle: Bool
    public var alignment: Alignment
    public var size: Size
    /// It is the first line of a new sheet.
    public var startsPage: Bool

    public init(isTitle: Bool = false, alignment: Alignment = .left, size: Size = .normal, startsPage: Bool = false) {
        self.isTitle = isTitle
        self.alignment = alignment
        self.size = size
        self.startsPage = startsPage
    }

    /// Older pages know nothing of sizes and sheets.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        isTitle = try box.decode(Bool.self, forKey: .isTitle)
        alignment = try box.decode(Alignment.self, forKey: .alignment)
        size = try box.decodeIfPresent(Size.self, forKey: .size) ?? .normal
        startsPage = try box.decodeIfPresent(Bool.self, forKey: .startsPage) ?? false
    }

    public static let plain = LineStyle()
}

public enum LineKind: CaseIterable, Sendable { case title, text, bullets, numbers }

/// Typed text whose lines can be titles, lists, or stand in the middle. Dots and numbers of lists are part of the text.
/// Places are counted in characters.
public struct StyledText: Equatable, Sendable {
    public private(set) var text: String
    /// One for each line from the top. Lines after the last one are plain.
    public private(set) var styles: [LineStyle]

    public init(_ text: String = "", styles: [LineStyle] = []) {
        self.text = text
        self.styles = Self.trimmed(styles)
    }

    private var lines: [String] { text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) }
    private static func trimmed(_ styles: [LineStyle]) -> [LineStyle] {
        Array(styles.prefix((styles.lastIndex { $0 != .plain } ?? -1) + 1))
    }

    public func style(of line: Int) -> LineStyle { styles.indices.contains(line) ? styles[line] : .plain }

    /// Changes the text. Every style stays with its line.
    public mutating func setText(_ new: String) {
        guard new != text else { return }
        let old = lines
        text = new
        guard !styles.isEmpty else { return }
        // An emptied page starts again.
        if new.isEmpty, old.count > 1 { styles = []; return }
        let now = lines
        let before = zip(old, now).prefix { $0 == $1 }.count
        let after = zip(old.dropFirst(before).reversed(), now.dropFirst(before).reversed()).prefix { $0 == $1 }.count
        var moved = (0..<before).map(style)
        for index in before..<(now.count - after) {
            if index < old.count - after { moved.append(style(of: index)) } else {
                // A new line goes on like the one above it, but what follows a title is plain.
                var above = moved.last ?? .plain
                above.startsPage = false
                moved.append(above.isTitle ? .plain : above)
            }
        }
        moved += (old.count - after..<old.count).map(style)
        styles = Self.trimmed(moved)
    }

    /// Styles for the last lines of the text, for when they were joined to others.
    public mutating func setLastStyles(_ last: [LineStyle], of count: Int) {
        var all = lines.indices.map(style)
        for (index, style) in last.prefix(count).enumerated() where all.indices.contains(all.count - count + index) { all[all.count - count + index] = style }
        styles = Self.trimmed(all)
    }

    // MARK: Lists

    /// The dot or number at the start of a line, with the space after it.
    public static func prefix(of line: String) -> String? {
        // Most lines start with a letter, and that is quick to see.
        guard let first = line.first, first == "•" || first == "-" || first.isNumber else { return nil }
        return prefixOfList(line)
    }

    private static func prefixOfList(_ line: String) -> String? {
        line.prefixMatch(of: /([•\-]|\d{1,3}[.)])[ ]+/).map { String($0.0) }
            ?? (line.wholeMatch(of: /[•]|\d{1,3}[.)]/) == nil ? nil : line)
    }

    private static func number(of line: String) -> Int? { line.prefixMatch(of: /(\d{1,3})[.)]([ ]|$)/).flatMap { Int($0.1) } }

    private static func kind(of line: String) -> LineKind { number(of: line) != nil ? .numbers : prefix(of: line) != nil ? .bullets : .text }

    public func kind(of line: Int) -> LineKind {
        let lines = lines
        return style(of: line).isTitle ? .title : lines.indices.contains(line) ? Self.kind(of: lines[line]) : .text
    }

    /// How many characters at the start of a line belong to its dot or number.
    public func prefixLength(of line: Int) -> Int {
        let lines = lines
        return style(of: line).isTitle || !lines.indices.contains(line) ? 0 : Self.prefix(of: lines[line])?.count ?? 0
    }

    /// The lines some chosen text is on.
    public func lines(in range: Range<Int>) -> ClosedRange<Int> {
        let start = text.prefix(range.lowerBound).count { $0 == "\n" }
        return start...(start + text.dropFirst(range.lowerBound).prefix(range.count).count { $0 == "\n" })
    }

    private func start(of line: Int) -> Int { lines.prefix(line).reduce(0) { $0 + $1.count + 1 } }

    /// Makes the chosen lines a title, a list or plain text. Returns where the chosen text is now.
    public mutating func set(_ kind: LineKind, on range: Range<Int>) -> Range<Int> {
        let chosen = lines(in: range), old = lines, starts = [start(of: chosen.lowerBound), start(of: chosen.upperBound)]
        var new = old, all = old.indices.map(style)
        var number = chosen.lowerBound > 0 && !all[chosen.lowerBound - 1].isTitle ? (Self.number(of: old[chosen.lowerBound - 1]) ?? 0) + 1 : 1
        for index in chosen where old.indices.contains(index) {
            let bare = String(old[index].dropFirst(Self.prefix(of: old[index])?.count ?? 0))
            all[index].isTitle = kind == .title
            // Empty lines between chosen ones stay empty.
            if bare.isEmpty, chosen.count > 1 { new[index] = ""; continue }
            switch kind {
            case .title, .text: new[index] = bare
            case .bullets: new[index] = "• " + bare
            case .numbers: new[index] = "\(number). " + bare; number += 1
            }
        }
        Self.renumber(&new, after: chosen.upperBound)
        text = new.joined(separator: "\n")
        styles = Self.trimmed(all)
        /// A place keeps its distance from the end of its line.
        func moved(_ place: Int, line: Int, oldStart: Int) -> Int {
            start(of: line) + max(Self.prefix(of: new[line]).map { kind == .title ? 0 : $0.count } ?? 0, new[line].count - (old[line].count - (place - oldStart)))
        }
        let from = moved(range.lowerBound, line: chosen.lowerBound, oldStart: starts[0])
        return from..<max(from, moved(range.upperBound, line: chosen.upperBound, oldStart: starts[1]))
    }

    public mutating func set(_ alignment: LineStyle.Alignment, on range: Range<Int>) {
        var all = lines.indices.map(style)
        for index in lines(in: range) where all.indices.contains(index) { all[index].alignment = alignment }
        styles = Self.trimmed(all)
    }

    public mutating func set(_ size: LineStyle.Size, on range: Range<Int>) {
        var all = lines.indices.map(style)
        for index in lines(in: range) where all.indices.contains(index) { all[index].size = size }
        styles = Self.trimmed(all)
    }

    /// What follows this place begins a new sheet. Returns where to go on typing.
    public mutating func startPage(at place: Int) -> Int {
        let line = lines(in: place..<place).lowerBound, isAtStart = place == start(of: line)
        if !isAtStart { setText(String(text.prefix(place)) + "\n" + String(text.dropFirst(place))) }
        var all = lines.indices.map(style)
        all[isAtStart ? line : line + 1].startsPage = true
        styles = Self.trimmed(all)
        return isAtStart ? place : place + 1
    }

    /// Return in a list starts the next item, or ends the list when the item is empty.
    /// Returns where to go on typing, or nil outside a list, where Return does nothing special.
    public mutating func insertReturn(at range: Range<Int>) -> Int? {
        let line = lines(in: range).lowerBound, old = lines
        guard !style(of: line).isTitle, let prefix = Self.prefix(of: old[line]), range.lowerBound - start(of: line) >= prefix.count else { return nil }
        let start = start(of: line)
        if old[line].count == prefix.count, range.isEmpty {
            setText(String(text.prefix(start)) + String(text.dropFirst(start + prefix.count)))
            return start
        }
        let next = Self.number(of: old[line]).map { prefix.replacing(/^\d+/, with: "\($0 + 1)") } ?? prefix
        let joined = String(text.prefix(range.lowerBound)) + "\n" + next + String(text.dropFirst(range.upperBound).drop { $0 == " " })
        var new = joined.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        Self.renumber(&new, after: line + 1)
        setText(new.joined(separator: "\n"))
        return range.lowerBound + 1 + next.count
    }

    /// The numbers right below a line go on from it.
    private static func renumber(_ lines: inout [String], after line: Int) {
        guard lines.indices.contains(line), var last = number(of: lines[line]) else { return }
        for index in lines.indices.dropFirst(line + 1) {
            guard number(of: lines[index]) != nil else { return }
            last += 1
            lines[index] = lines[index].replacing(/^\d+/, with: "\(last)", maxReplacements: 1)
        }
    }
}

/// The name a letter begins with, for writing the same letter to many people.
public enum Greeting {
    /// "Dear Margaret," gives "Margaret".
    public static func name(in text: String) -> String? {
        guard let first = text.split(whereSeparator: \.isNewline).first(where: { $0.contains { !$0.isWhitespace } }),
              let found = first.firstMatch(of: /^\s*(?:Dearest|Dear|Hello|Hi)\s+(.+?)\s*[,:;!.]*\s*$/)?.1, found.count < 40, found.contains(where: \.isLetter) else { return nil }
        return String(found)
    }

    /// The same text for somebody else. Only whole words change: "Al" stays inside "Also".
    public static func replace(_ name: String, with other: String, in text: String) -> String {
        guard !name.isEmpty else { return text }
        var result = "", rest = text[...]
        while let found = rest.range(of: name) {
            let before = found.lowerBound == text.startIndex ? nil : text[text.index(before: found.lowerBound)]
            let after = found.upperBound == text.endIndex ? nil : text[found.upperBound]
            let isWord = [before, after].allSatisfy { $0.map { !$0.isLetter && !$0.isNumber } ?? true }
            result += rest[..<found.lowerBound] + (isWord ? other : name)
            rest = rest[found.upperBound...]
        }
        return result + rest
    }

    /// Names typed or pasted one below the other, or in one line with commas.
    public static func names(in list: String) -> [String] {
        let lines = list.split(whereSeparator: \.isNewline)
        let parts = lines.count == 1 ? lines[0].split { ",;\t".contains($0) } : lines
        return parts.map { part in
            String(part).replacing(/^\s*(?:[•\-*]|\d{1,3}[.)])\s+/, with: "").trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",;")))
        }.filter { !$0.isEmpty }.map { String($0.prefix(60)) }
    }
}
