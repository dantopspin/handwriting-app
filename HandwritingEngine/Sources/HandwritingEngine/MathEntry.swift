import Foundation

/// A formula while it is being typed: things in a row, some of which have places of their own to type in.
public struct MathLine: Codable, Sendable, Hashable {
    public var items: [MathItem]
    public init(_ items: [MathItem] = []) { self.items = items }
}

public indirect enum MathItem: Codable, Sendable, Hashable {
    /// One letter, digit, sign or bracket.
    case symbol(String)
    case fraction(MathLine, MathLine)
    /// Raised beside whatever stands before it.
    case power(MathLine)
    case root(MathLine)

    /// The places to type in, in the order the cursor visits them.
    public var slots: [MathLine] {
        get {
            switch self {
            case .symbol: []
            case .fraction(let above, let below): [above, below]
            case .power(let line), .root(let line): [line]
            }
        }
        set {
            switch self {
            case .symbol: break
            case .fraction: self = .fraction(newValue[0], newValue[1])
            case .power: self = .power(newValue[0])
            case .root: self = .root(newValue[0])
            }
        }
    }
}

/// A place between two things of a formula.
public struct MathCursor: Sendable, Hashable {
    public struct Step: Sendable, Hashable {
        public var item: Int
        public var slot: Int
        public init(item: Int, slot: Int) { (self.item, self.slot) = (item, slot) }
    }

    public var path: [Step]
    public var offset: Int
    public init(path: [Step] = [], offset: Int = 0) { (self.path, self.offset) = (path, offset) }
}

extension MathLine {
    public var end: MathCursor { MathCursor(offset: items.count) }

    /// The line inside fractions, roots and powers that the path leads to.
    public subscript(path: [MathCursor.Step]) -> MathLine {
        get { path.reduce(self) { $0.items[$1.item].slots[$1.slot] } }
        set {
            guard let first = path.first else { self = newValue; return }
            items[first.item].slots[first.slot][Array(path.dropFirst())] = newValue
        }
    }

    /// Whether the cursor still points at a place in this formula.
    public func has(_ cursor: MathCursor) -> Bool {
        var line = self
        for step in cursor.path {
            guard line.items.indices.contains(step.item), line.items[step.item].slots.indices.contains(step.slot) else { return false }
            line = line.items[step.item].slots[step.slot]
        }
        return (0...line.items.count).contains(cursor.offset)
    }

    /// Types something. In a new fraction, root or power the cursor goes to its first place.
    public mutating func insert(_ item: MathItem, at cursor: inout MathCursor) {
        // An equals sign is never part of a power or a fraction, so it goes behind them.
        if case .symbol(let sign) = item, ["=", "≤", "≥", "≠", "≈"].contains(sign) {
            while let step = cursor.path.last, !self[cursor.path].items.isEmpty, cursor.offset == self[cursor.path].items.count {
                cursor = MathCursor(path: cursor.path.dropLast(), offset: step.item + 1)
            }
        }
        self[cursor.path].items.insert(item, at: cursor.offset)
        if item.slots.isEmpty {
            cursor.offset += 1
        } else {
            cursor = MathCursor(path: cursor.path + [.init(item: cursor.offset, slot: 0)])
        }
    }

    /// Removes what is before the cursor. False when there is nothing before it.
    public mutating func delete(at cursor: inout MathCursor) -> Bool {
        if cursor.offset > 0 {
            let item = self[cursor.path].items[cursor.offset - 1]
            if item.slots.allSatisfy(\.items.isEmpty) {
                self[cursor.path].items.remove(at: cursor.offset - 1)
                cursor.offset -= 1
            } else {
                // First into the fraction, so that one tap never removes a lot.
                cursor = MathCursor(path: cursor.path + [.init(item: cursor.offset - 1, slot: item.slots.count - 1)], offset: item.slots.last!.items.count)
            }
            return true
        }
        guard let step = cursor.path.last else { return false }
        let outside = Array(cursor.path.dropLast())
        if step.slot > 0 {
            cursor = MathCursor(path: outside + [.init(item: step.item, slot: step.slot - 1)])
            cursor.offset = self[cursor.path].items.count
        } else {
            // The bar, root or power goes; what was typed in it stays.
            let inside = self[outside].items[step.item].slots.flatMap(\.items)
            self[outside].items.replaceSubrange(step.item...step.item, with: inside)
            cursor = MathCursor(path: outside, offset: step.item)
        }
        return true
    }

    /// One step further, through every place of a fraction. False at the end.
    @discardableResult public func moveForward(_ cursor: inout MathCursor) -> Bool {
        let line = self[cursor.path]
        if cursor.offset < line.items.count {
            if line.items[cursor.offset].slots.isEmpty { cursor.offset += 1 }
            else { cursor = MathCursor(path: cursor.path + [.init(item: cursor.offset, slot: 0)]) }
            return true
        }
        guard let step = cursor.path.last else { return false }
        let outside = Array(cursor.path.dropLast())
        cursor = step.slot + 1 < self[outside].items[step.item].slots.count
            ? MathCursor(path: outside + [.init(item: step.item, slot: step.slot + 1)])
            : MathCursor(path: outside, offset: step.item + 1)
        return true
    }

    @discardableResult public func moveBack(_ cursor: inout MathCursor) -> Bool {
        if cursor.offset > 0 {
            let slots = self[cursor.path].items[cursor.offset - 1].slots
            if let last = slots.last {
                cursor = MathCursor(path: cursor.path + [.init(item: cursor.offset - 1, slot: slots.count - 1)], offset: last.items.count)
            } else { cursor.offset -= 1 }
            return true
        }
        guard let step = cursor.path.last else { return false }
        let outside = Array(cursor.path.dropLast())
        cursor = MathCursor(path: outside, offset: step.item)
        if step.slot > 0 {
            cursor.path.append(.init(item: step.item, slot: step.slot - 1))
            cursor.offset = self[cursor.path].items.count
        }
        return true
    }

    /// What the pen writes.
    public var formula: Formula {
        /// Finished parts of each bracket that is still open. The first is the line itself.
        var open: [[Formula]] = [[]]
        for item in items {
            switch item {
            case .symbol("("): open.append([])
            case .symbol(")") where open.count > 1:
                let inside = open.removeLast()
                open[open.count - 1].append(.brackets(.row(inside)))
            case .symbol(let text): open[open.count - 1].append(.text(text))
            case .fraction(let above, let below): open[open.count - 1].append(.fraction(above.formula, below.formula))
            case .root(let inside): open[open.count - 1].append(.root(inside.formula))
            case .power(let exponent):
                guard !exponent.items.isEmpty else { continue }
                let base = open[open.count - 1].popLast() ?? .row([])
                open[open.count - 1].append(.power(base, exponent.formula))
            }
        }
        // A bracket that was never closed is written as it is.
        while open.count > 1 {
            let inside = open.removeLast()
            open[open.count - 1] += [.text("(")] + inside
        }
        return .row(open[0])
    }

    /// The formula on one line, for search, titles and other programs.
    public var plain: String {
        func grouped(_ line: MathLine) -> String { line.items.count > 1 ? "(\(line.plain))" : line.plain }
        return items.map { item in
            switch item {
            case .symbol(let text): text
            case .fraction(let above, let below): "\(grouped(above))/\(grouped(below))"
            case .power(let line): "^" + grouped(line)
            case .root(let line): "√" + grouped(line)
            }
        }.joined()
    }
}

extension [Block] {
    /// The words of the page, counted as `Mark.words` counts them.
    public var words: [String] {
        flatMap { block -> [String] in
            switch block {
            case .text(let text, _): text.split(whereSeparator: \.isWhitespace).map(String.init)
            case .formula: []
            case .table(let table): table.rows.flatMap { $0 }.flatMap { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
            }
        }
    }
}
