import Foundation
import HandwritingEngine

/// A piece of a page while it is being typed.
nonisolated struct PagePart: Codable, Identifiable, Equatable {
    enum Content: Codable, Equatable {
        case text(String)
        case formula(MathLine)
        case table(HandwritingEngine.Table)
    }

    var id = UUID()
    var content: Content
    /// Titles and alignment of the lines of a text. Nil when all of them are plain, as on older pages.
    private(set) var lines: [LineStyle]?

    init(content: Content) { self.content = content }

    /// A text with its titles and alignment.
    var styled: StyledText {
        get { StyledText(text, styles: lines ?? []) }
        set {
            content = .text(newValue.text)
            lines = newValue.styles.isEmpty ? nil : newValue.styles
        }
    }

    /// Gives lines that were joined to the end of this text their styles back.
    mutating func restyleEnd(_ styles: [LineStyle], of count: Int) {
        guard styles.contains(where: { $0 != .plain }) else { return }
        styled.setLastStyles(styles, of: count)
    }

    var text: String {
        get { if case .text(let text) = content { text } else { "" } }
        set { if isText { styled.setText(newValue) } else { content = .text(newValue) } }
    }

    /// The styles from the line this much text ends on.
    fileprivate func styles(from before: Substring) -> [LineStyle] {
        var styles = Array((lines ?? []).dropFirst(before.count { $0.isNewline }))
        // The sheet begins above the cut.
        if !styles.isEmpty { styles[0].startsPage = false }
        return styles
    }

    fileprivate func startsPage(after before: Substring) -> Bool { styled.style(of: before.count { $0.isNewline }).startsPage }

    var math: MathLine {
        get { if case .formula(let line) = content { line } else { MathLine() } }
        set { content = .formula(newValue) }
    }

    var table: HandwritingEngine.Table {
        get { if case .table(let table) = content { table } else { HandwritingEngine.Table(rows: []) } }
        set { content = .table(newValue) }
    }

    var isText: Bool { if case .text = content { true } else { false } }

    /// For titles and search.
    var plain: String {
        switch content {
        case .text(let text): text
        case .formula(let line): line.plain
        case .table(let table): table.rows.map { $0.joined(separator: " ") }.joined(separator: "\n")
        }
    }

    /// What the pen writes, or nil when there is nothing in it.
    var block: Block? {
        switch content {
        case .text(let text):
            // A new page counts, even with nothing written on it yet.
            return text.contains { !$0.isWhitespace } || lines?.contains(where: \.startsPage) == true ? .text(Hand.penText(text), styles: lines ?? []) : nil
        case .formula(let line):
            return line.items.isEmpty ? nil : .formula(line.formula)
        case .table(let table):
            func isEmpty(_ cell: String) -> Bool { cell.allSatisfy(\.isWhitespace) }
            // Rows and columns nobody filled in are left out.
            let rows = table.rows.filter { !$0.allSatisfy(isEmpty) }
            let columns = (0..<(rows.map(\.count).max() ?? 0)).filter { column in rows.contains { column < $0.count && !isEmpty($0[column]) } }
            guard !rows.isEmpty else { return nil }
            let filled = rows.map { row in columns.map { $0 < row.count ? Hand.penText(row[$0]).replacing("\n", with: " ") : "" } }
            return .table(Table(rows: filled, hasHeader: table.hasHeader && table.rows.first == rows.first))
        }
    }
}

nonisolated extension [PagePart] {
    /// Puts a formula or table where the cursor is. There is always text to go on typing after it.
    /// Returns the new part.
    mutating func insert(_ content: PagePart.Content, in id: UUID?, at offset: Int?) -> PagePart {
        let new = PagePart(content: content)
        guard let index = firstIndex(where: { $0.id == id }) ?? indices.last else {
            self = [new, PagePart(content: .text(""))]
            return new
        }
        guard self[index].isText else {
            insert(new, at: index + 1)
            if index + 2 == count || !self[index + 2].isText { insert(PagePart(content: .text("")), at: index + 2) }
            return new
        }
        let text = self[index].text
        let cut = text.index(text.startIndex, offsetBy: Swift.min(offset ?? text.count, text.count))
        var before = text[..<cut], after = text[cut...]
        // The new part has lines of its own.
        if before.last?.isNewline == true, !self[index].startsPage(after: before) { before.removeLast() }
        var styles = self[index].styles(from: text[..<cut])
        if after.first?.isNewline == true { after.removeFirst(); styles = [LineStyle](styles.dropFirst()) }
        self[index].text = String(before)
        var below = PagePart(content: .text(String(after)))
        below.styled = StyledText(below.text, styles: styles)
        insert(contentsOf: [new, below], at: index + 1)
        return new
    }

    /// Puts words and tables from a file or photo where the cursor is. Returns where to go on typing.
    mutating func insert(_ contents: [PagePart.Content], in id: UUID?, at offset: Int?) -> (id: UUID, offset: Int)? {
        guard !contents.isEmpty else { return nil }
        var index = firstIndex { $0.id == id } ?? indices.last ?? 0
        if isEmpty { append(PagePart(content: .text(""))) }
        if !self[index].isText {
            index += 1
            if index == count || !self[index].isText { insert(PagePart(content: .text("")), at: index) }
        }
        let text = self[index].text
        let cut = text.index(text.startIndex, offsetBy: self[index].id == id ? Swift.min(offset ?? text.count, text.count) : (id == nil ? text.count : 0))
        let after = String(text[cut...]), styles = self[index].styles(from: text[..<cut])
        func join(_ one: String, _ two: String) -> String {
            one + (one.isEmpty || two.isEmpty || one.last!.isWhitespace || two.first!.isWhitespace ? "" : "\n") + two
        }
        self[index].text = String(text[..<cut])
        for content in contents {
            if case .text(let new) = content, self[index].isText {
                self[index].text = join(self[index].text, new)
            } else {
                index += 1
                insert(PagePart(content: content), at: index)
            }
        }
        if !self[index].isText { index += 1; insert(PagePart(content: .text("")), at: index) }
        let end = self[index].text.count
        self[index].text = join(self[index].text, after)
        if !after.isEmpty { self[index].restyleEnd(styles, of: after.count { $0.isNewline } + 1) }
        return (self[index].id, end)
    }

    /// What follows the cursor begins a new sheet. Returns where to go on typing.
    mutating func startPage(in id: UUID?, at offset: Int?) -> (id: UUID, offset: Int)? {
        // An empty text adds nothing, but finds or makes the place.
        guard let place = insert([.text("")], in: id, at: offset), let index = firstIndex(where: { $0.id == place.id }) else { return nil }
        // The page is at its beginning already.
        if index == 0, place.offset == 0 { return place }
        return (place.id, self[index].styled.startPage(at: place.offset))
    }

    /// Takes a part out, and joins the texts around it. Returns the text to go on typing in, and where.
    mutating func remove(_ id: UUID) -> (id: UUID, offset: Int)? {
        guard let index = firstIndex(where: { $0.id == id }) else { return nil }
        remove(at: index)
        if isEmpty { append(PagePart(content: .text(""))) }
        guard index > 0, self[index - 1].isText else { return self[0].isText ? (self[0].id, 0) : nil }
        let offset = self[index - 1].text.count
        if index < count, self[index].isText {
            let below = remove(at: index), after = below.text
            self[index - 1].text += (after.isEmpty || offset == 0 ? "" : "\n") + after
            if !after.isEmpty { self[index - 1].restyleEnd(below.lines ?? [], of: after.count { $0.isNewline } + 1) }
        }
        return (self[index - 1].id, offset)
    }
}
