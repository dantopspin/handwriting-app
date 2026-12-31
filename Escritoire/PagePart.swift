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

    var text: String {
        get { if case .text(let text) = content { text } else { "" } }
        set { content = .text(newValue) }
    }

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
            return text.contains { !$0.isWhitespace } ? .text(Hand.penText(text)) : nil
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
        if before.last?.isNewline == true { before.removeLast() }
        if after.first?.isNewline == true { after.removeFirst() }
        self[index].text = String(before)
        insert(contentsOf: [new, PagePart(content: .text(String(after)))], at: index + 1)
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
        let after = String(text[cut...])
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
        return (self[index].id, end)
    }

    /// Takes a part out, and joins the texts around it. Returns the text to go on typing in, and where.
    mutating func remove(_ id: UUID) -> (id: UUID, offset: Int)? {
        guard let index = firstIndex(where: { $0.id == id }) else { return nil }
        remove(at: index)
        if isEmpty { append(PagePart(content: .text(""))) }
        guard index > 0, self[index - 1].isText else { return self[0].isText ? (self[0].id, 0) : nil }
        let offset = self[index - 1].text.count
        if index < count, self[index].isText {
            let after = remove(at: index).text
            self[index - 1].text += (after.isEmpty || offset == 0 ? "" : "\n") + after
        }
        return (self[index - 1].id, offset)
    }
}
