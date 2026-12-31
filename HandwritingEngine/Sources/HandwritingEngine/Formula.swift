import Foundation

/// A formula as it is built with the maths keys.
public indirect enum Formula: Codable, Sendable, Equatable {
    /// Letters, numbers and signs in a row.
    case text(String)
    case row([Formula])
    case power(Formula, Formula)
    case index(Formula, Formula)
    case fraction(Formula, Formula)
    case root(Formula)
    case brackets(Formula)
}

extension Formula {
    /// Reads a formula typed on one line, such as "x = (-b ± √(b^2 - 4ac)) / (2a)".
    /// Everything since the last sign is above the bar ("2x/3"); below it is one number, letter or bracket.
    public init(typed: String) {
        var reader = FormulaReader(typed)
        self = reader.formula()
    }

    /// Every character the pen has to write.
    var characters: String {
        switch self {
        case .text(let text): text
        case .row(let parts): parts.map(\.characters).joined()
        case .power(let a, let b), .index(let a, let b), .fraction(let a, let b): a.characters + b.characters
        case .root(let inside): inside.characters
        case .brackets(let inside): "(" + inside.characters + ")"
        }
    }
}

private struct FormulaReader {
    private var rest: Substring

    init(_ text: String) {
        let plain = text.replacingOccurrences(of: "sqrt", with: "√").replacingOccurrences(of: "<=", with: "≤")
            .replacingOccurrences(of: ">=", with: "≥").replacingOccurrences(of: "!=", with: "≠")
            .replacingOccurrences(of: "+-", with: "±").replacingOccurrences(of: "*", with: "×")
            .replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "–", with: "−")
        rest = plain[...]
    }

    /// Up to the end, or to the bracket that closes this part.
    mutating func formula() -> Formula {
        var parts: [Formula] = []
        /// Where the letters and numbers since the last sign start.
        var start = 0
        while let next = rest.first, next != ")" {
            if next.isWhitespace { rest.removeFirst(); continue }
            if next == "/" {
                rest.removeFirst()
                let top = Array(parts[start...])
                parts.removeSubrange(start...)
                parts.append(.fraction(Self.open(Self.join(top)), Self.open(factor())))
            } else if Self.isOperator(next) {
                rest.removeFirst()
                parts.append(.text(String(next)))
                start = parts.count
            } else {
                parts.append(factor())
            }
        }
        return Self.join(parts)
    }

    /// One number, letter, root or bracket, with its powers.
    private mutating func factor() -> Formula {
        skipSpaces()
        guard let next = rest.first, next != ")" else { return .row([]) }
        rest.removeFirst()
        var result: Formula
        if next == "√" {
            result = .root(Self.open(factor()))
        } else if next == "(" {
            result = .brackets(formula())
            if rest.first == ")" { rest.removeFirst() }
        } else if next == "−" {
            return Self.join([.text("−"), factor()])
        } else if next.isNumber, Signs.raised[next] == nil {
            var number = String(next)
            while let digit = rest.first, digit.isASCII, digit.isNumber || ".,".contains(digit) && rest.dropFirst().first?.isNumber == true {
                number.append(rest.removeFirst())
            }
            result = .text(number)
        } else {
            result = .text(String(next))
        }
        while let sign = rest.first {
            if sign == "^" { rest.removeFirst(); result = .power(result, Self.open(factorWithoutPower())) }
            else if sign == "_" { rest.removeFirst(); result = .index(result, Self.open(factorWithoutPower())) }
            else if let digit = Signs.raised[sign] { rest.removeFirst(); result = .power(result, .text(digit == "-" ? "−" : String(digit))) }
            else if let digit = Signs.lowered[sign] { rest.removeFirst(); result = .index(result, .text(String(digit))) }
            else { break }
        }
        return result
    }

    /// "x^2^3" is rare, and "x_1^2" means both belong to the "x".
    private mutating func factorWithoutPower() -> Formula {
        skipSpaces()
        if rest.first == "−" { rest.removeFirst(); return Self.join([.text("−"), factorWithoutPower()]) }
        if rest.first == "(" { return factor() }
        var text = ""
        while let next = rest.first, next.isASCII && next.isNumber || text.isEmpty && next != ")" { text.append(rest.removeFirst()); if !next.isNumber { break } }
        return .text(text)
    }

    private mutating func skipSpaces() { while rest.first?.isWhitespace == true { rest.removeFirst() } }

    static func isOperator(_ character: Character) -> Bool { "=+−±×÷·<>≤≥≠≈→,;:".contains(character) }

    /// The bar and the root sign already show what belongs together.
    private static func open(_ formula: Formula) -> Formula {
        if case .brackets(let inside) = formula { inside } else { formula }
    }

    /// Neighbouring letters become one text.
    private static func join(_ parts: [Formula]) -> Formula {
        var result: [Formula] = []
        for part in parts {
            if case .row(let inner) = part { result += inner; continue }
            if case .text(let new) = part, case .text(let old)? = result.last { result[result.count - 1] = .text(old + new) } else { result.append(part) }
        }
        return result.count == 1 ? result[0] : .row(result)
    }
}

/// Places the parts of a formula. The unit is the height of a small "x"; 0 is the writing line.
struct FormulaPen {
    struct Piece {
        var strokes: [[InkPoint]] = []
        var width = 0.0
        var top = 0.0
        var bottom = 0.0

        func moved(x: Double = 0, y: Double = 0) -> Piece {
            Piece(strokes: strokes.map { $0.map { InkPoint(x: $0.x + x, y: $0.y + y, t: $0.t) } }, width: width, top: top + y, bottom: bottom + y)
        }

        func scaled(_ size: Double) -> Piece {
            Piece(strokes: strokes.map { $0.map { InkPoint(x: $0.x * size, y: $0.y * size, t: $0.t) } }, width: width * size, top: top * size, bottom: bottom * size)
        }

        mutating func add(_ other: Piece) {
            strokes += other.strokes
            top = min(top, other.top)
            bottom = max(bottom, other.bottom)
        }
    }

    let hand: Hand
    let looseness: Double
    var random: SeededRandom
    var uses: [Character: Int] = [:]
    var missing: [Character] = []

    init(hand: Hand, neatness: Double, seed: UInt64) {
        self.hand = hand
        looseness = 1.2 - neatness
        random = SeededRandom(seed: seed)
    }

    /// The formula in lines no wider than `room`: long ones continue before an "=", and only
    /// shrink when that is not enough.
    mutating func lines(of formula: Formula, room: Double) -> [Piece] {
        var segments: [[Formula]] = [[]]
        let parts: [Formula] = if case .row(let parts) = formula { parts } else { [formula] }
        for part in parts {
            guard case .text(let text) = part else { segments[segments.count - 1].append(part); continue }
            for (index, piece) in text.split(separator: "=", omittingEmptySubsequences: false).enumerated() {
                if index > 0 { segments.append([]) }
                let sign = index > 0 ? "=" : ""
                if !(sign + piece).isEmpty { segments[segments.count - 1].append(.text(sign + piece)) }
            }
        }
        var rows: [[Formula]] = []
        var width = 0.0
        for segment in segments where !segment.isEmpty {
            var measure = self
            let next = measure.write(.row(segment)).width
            // The first "=" stays with what it belongs to.
            if rows.isEmpty || rows.count > 0 && width + next > room && rows[rows.count - 1].contains(where: { $0.characters.contains("=") }) {
                rows.append(segment)
                width = next + (rows.count > 1 ? 1 : 0)
            } else {
                rows[rows.count - 1] += segment
                width += next
            }
        }
        return rows.enumerated().map { index, row in
            let indent = index > 0 ? 1.0 : 0
            let piece = write(.row(row))
            return piece.scaled(min(1, (room - indent) / max(piece.width, 0.1))).moved(x: indent)
        }
    }

    mutating func write(_ formula: Formula, size: Double = 1) -> Piece {
        // Small parts of small parts stay readable.
        let small = max(0.42, size * 0.62)
        switch formula {
        case .text, .row:
            return row(formula, size: size)
        case .power(let base, let exponent):
            var result = write(base, size: size)
            let raised = write(exponent, size: small)
            result.add(raised.moved(x: result.width + 0.02 * size, y: -max(0.95 * size, -result.top - 0.75 * size)))
            result.width += raised.width + 0.02 * size
            return result
        case .index(let base, let number):
            var result = write(base, size: size)
            let lowered = write(number, size: small)
            result.add(lowered.moved(x: result.width, y: max(0.38 * size, result.bottom + 0.2 * size)))
            result.width += lowered.width
            return result
        case .fraction(let above, let below):
            let inner = max(0.5, size * 0.94)
            let a = write(above, size: inner), b = write(below, size: inner)
            let width = max(a.width, b.width, 0.6 * size) + 0.5 * size, middle = Signs.axis * size
            var result = Piece(width: width, top: middle, bottom: middle)
            result.add(a.moved(x: (width - a.width) / 2, y: middle - 0.36 * size - a.bottom))
            result.strokes.append(line(from: (0, middle), to: (width, middle + random.next(in: -0.06...0.02) * size)))
            result.add(b.moved(x: (width - b.width) / 2, y: middle + 0.36 * size - b.top))
            return result
        case .root(let inside):
            let content = write(inside, size: size)
            let top = min(content.top, -1 * size) - 0.4 * size, bottom = max(content.bottom, 0) + 0.12 * size
            let height = bottom - top, foot = 0.42 * size, shoulder = foot + min(0.5 * size, 0.18 * height)
            let end = shoulder + content.width + 0.25 * size
            let sign = [(0, bottom - 0.45 * height), (0.16 * size, bottom - 0.5 * height), (0.3 * size, bottom - 0.24 * height), (foot, bottom),
                        (foot + 0.4 * (shoulder - foot), bottom - 0.42 * height), (shoulder, top + 0.02)]
            var result = Piece(width: end, top: top, bottom: bottom)
            result.strokes = [sign.enumerated().map { InkPoint(x: $1.0, y: $1.1 + ($0 == 3 ? 0 : random.next(in: -0.02...0.02)), t: Double($0) * 0.06) },
                              line(from: (shoulder, top + 0.02), to: (end, top + random.next(in: -0.05...0.03) * size))]
            result.add(content.moved(x: shoulder + 0.12 * size))
            return result
        case .brackets(let inside):
            let content = write(inside, size: size)
            let top = min(content.top - 0.12 * size, -1.75 * size), bottom = max(content.bottom + 0.12 * size, 0.3 * size)
            let open = bracket("(", top: top, bottom: bottom, size: size)
            var result = open
            result.width += 0.16 * size
            result.add(content.moved(x: result.width))
            result.width += content.width + 0.16 * size
            let close = bracket(")", top: top, bottom: bottom, size: size)
            result.add(close.moved(x: result.width))
            result.width += close.width
            return result
        }
    }

    /// Letters, numbers and signs beside each other, with air around the signs between two things.
    private mutating func row(_ formula: Formula, size: Double) -> Piece {
        var items: [(character: Character?, part: Formula)] = []
        func collect(_ part: Formula) {
            switch part {
            case .text(let text): items += text.filter { !$0.isWhitespace }.map { ($0 == "-" ? "−" : $0, .text("")) }
            case .row(let parts): parts.forEach(collect)
            default: items.append((nil, part))
            }
        }
        collect(formula)
        var result = Piece()
        var isAfterSign = false
        for (index, item) in items.enumerated() {
            let piece: Piece, isSign: Bool
            if let character = item.character {
                piece = letter(character, size: size)
                isSign = FormulaReader.isOperator(character)
            } else {
                piece = write(item.part, size: size)
                isSign = false
            }
            guard !piece.strokes.isEmpty else { continue }
            // "−5" has no space after its sign; "3 − 5" has.
            let isLeading = isSign && (index == 0 || isAfterSign) && "−+±".contains(item.character!)
            let isMark = item.character.map { ",;:".contains($0) } ?? false
            if index > 0 { result.width += (isMark ? 0.12 : isSign && !isLeading || isAfterSign ? 0.6 : 0.2) * size }
            result.add(piece.moved(x: result.width))
            result.width += piece.width
            isAfterSign = isSign && !isLeading
        }
        return result
    }

    private mutating func letter(_ character: Character, size: Double) -> Piece {
        let versions = hand.versions(of: character)
        guard !versions.isEmpty else {
            if !missing.contains(character) { missing.append(character) }
            return Piece()
        }
        let turn = uses[character, default: 0]
        uses[character] = turn + 1
        let glyph = versions[turn % versions.count].sized(for: character)
        let scale = size * (1 + random.next(in: -0.03...0.03) * looseness), lift = random.next(in: -0.04...0.04) * looseness * size
        let placed = glyph.paced.moved(x: -glyph.minX).scaled(scale).moved(y: lift)
        return Piece(strokes: placed.strokes, width: placed.maxX, top: placed.top, bottom: placed.bottom)
    }

    private mutating func bracket(_ character: Character, top: Double, bottom: Double, size: Double) -> Piece {
        let piece = letter(character, size: size)
        guard !piece.strokes.isEmpty else { return piece }
        let glyph = Glyph(strokes: piece.strokes)
        let width = min(max(piece.width, 0.3 * size), 0.55 * size) * (bottom - top > 3 * size ? 1.2 : 1)
        let fitted = glyph.fitted(width: width, height: bottom - top, middle: (top + bottom) / 2)
        return Piece(strokes: fitted.strokes, width: width, top: top, bottom: bottom)
    }

    /// A line drawn without a ruler.
    mutating func line(from a: (x: Double, y: Double), to b: (x: Double, y: Double)) -> [InkPoint] {
        let length = hypot(b.x - a.x, b.y - a.y), steps = max(3, min(14, Int(length / 2.5)))
        let sway = 0.05 * min(1.4, 0.6 + length / 30) * (0.6 + looseness * 0.6)
        return (0...steps).map { step in
            let part = Double(step) / Double(steps), away = step == 0 ? 0 : random.next(in: -sway...sway)
            return InkPoint(x: a.x + (b.x - a.x) * part - (b.y - a.y) / max(length, 0.01) * away,
                            y: a.y + (b.y - a.y) * part + (b.x - a.x) / max(length, 0.01) * away,
                            t: part * (0.12 + length / 45))
        }
    }
}
