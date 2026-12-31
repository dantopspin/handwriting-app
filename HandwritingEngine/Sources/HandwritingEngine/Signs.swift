import Foundation

/// Mathematical signs, small raised and lowered numbers, and Greek letters. Where a hand has a
/// related sign ("-", "=", "<", "0"), that one is used. The rest are drawn with the hand's slant.
enum Signs {
    static let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7",
                                                 "⁸": "8", "⁹": "9", "ⁿ": "n", "⁺": "+", "⁻": "-"]
    static let lowered: [Character: Character] = ["₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7",
                                                  "₈": "8", "₉": "9"]
    private static let fractions: [Character: (Character, Character)] = ["½": ("1", "2"), "¼": ("1", "4"), "¾": ("3", "4")]
    private static let composed: Set<Character> = ["−", "±", "÷", "·", "≤", "≥", "≠", "≈", "°", "θ", "φ", "μ", "β"]

    /// Height of the middle of "+", "−" and a fraction bar.
    static let axis = -0.65

    static func isSign(_ character: Character) -> Bool {
        raised[character] != nil || lowered[character] != nil || fractions[character] != nil
            || composed.contains(character) || shapes[character] != nil
    }

    static func build(_ character: Character, from hand: Hand) -> [Glyph] {
        if let digit = raised[character] {
            return hand.recorded(digit).map { $0.sized(for: digit).scaled(0.6).moved(y: -0.95) }
        }
        if let digit = lowered[character] {
            return hand.recorded(digit).map { $0.sized(for: digit).scaled(0.6).moved(y: 0.38) }
        }
        if let (top, bottom) = fractions[character] { return fraction(top, bottom, hand) }
        if let shape = shapes[character] { return drawn(shape, for: character, slant: slant(of: hand)) }
        guard composed.contains(character) else { return [] }
        switch character {
        case "−": return minus(hand)
        case "±": return pair(hand.recorded("+").map { $0.fitted(width: 0.8, middle: -0.95) }, minus(hand).map { $0.moved(y: 0.62) })
        case "÷": return minus(hand).map { $0.adding([dot($0.midX + 0.03, -1), dot($0.midX, -0.3)]) }
        case "·": return [Glyph(strokes: [dot(0, axis)])]
        case "≠": return hand.recorded("=").map {
            $0.adding([[InkPoint(x: $0.midX + 0.22, y: -1.2, t: 0), InkPoint(x: $0.midX, y: -0.7, t: 0.08), InkPoint(x: $0.midX - 0.24, y: -0.15, t: 0.16)]])
        }
        case "≈": return hand.recorded("~").map { $0.fitted(width: 0.85, middle: -0.88).adding($0.fitted(width: 0.85, middle: -0.45).strokes) }
        case "≤", "≥":
            return pair(hand.recorded(character == "≤" ? "<" : ">").map { $0.fitted(width: 0.8, height: 0.85, middle: -0.88) },
                        minus(hand).map { $0.moved(y: 0.57) })
        case "°": return hand.recorded("0").map { $0.fitted(width: 0.38, height: 0.4, middle: -1.6) }
        case "θ": return hand.recorded("0").map { zero in
            let ring = zero.sized(for: "0").fitted(width: 0.8, height: 1.75, middle: -0.87)
            return ring.adding([[InkPoint(x: ring.minX + 0.08, y: -0.84, t: 0), InkPoint(x: ring.midX, y: -0.88, t: 0.06), InkPoint(x: ring.maxX - 0.06, y: -0.9, t: 0.12)]])
        }
        case "φ":
            let lean = slant(of: hand)
            return hand.recorded("0").map { ring in
                let ring = ring.fitted(width: 0.85, height: 0.9, middle: -0.48)
                return ring.adding([[InkPoint(x: ring.midX + lean, y: -1.45, t: 0), InkPoint(x: ring.midX, y: -0.48, t: 0.1), InkPoint(x: ring.midX - lean, y: 0.6, t: 0.2)]])
            }
        // "u" with a long first leg, and "ß" standing below the line.
        case "μ":
            let lean = slant(of: hand)
            return hand.recorded("u").map { letter in
                let letter = letter.sized(for: "u")
                return Glyph(strokes: [[InkPoint(x: letter.minX + 0.06, y: -0.85, t: 0), InkPoint(x: letter.minX - 0.4 * lean, y: 0, t: 0.08),
                                        InkPoint(x: letter.minX - 0.05 - 0.9 * lean, y: 0.75, t: 0.16)]]).adding(letter.strokes)
            }
        default: return hand.recorded("ß").map { $0.sized(for: "ß").moved(y: 0.45) }
        }
    }

    /// A plus sign's bar on its own, always about as wide as the plus.
    private static func minus(_ hand: Hand) -> [Glyph] {
        hand.recorded("-").map { $0.fitted(width: 0.78, middle: axis) }
    }

    private static func pair(_ upper: [Glyph], _ lower: [Glyph]) -> [Glyph] {
        guard !lower.isEmpty else { return [] }
        return upper.enumerated().map { index, glyph in
            let other = lower[index % lower.count]
            return glyph.adding(other.moved(x: glyph.midX - other.midX).strokes)
        }
    }

    private static func fraction(_ top: Character, _ bottom: Character, _ hand: Hand) -> [Glyph] {
        zip(hand.recorded(top), hand.recorded(bottom)).map { a, b in
            let a = a.sized(for: top).scaled(0.55).moved(y: -0.95), b = b.sized(for: bottom).scaled(0.55)
            let slash = [InkPoint(x: a.maxX + 0.5, y: -1.75, t: 0), InkPoint(x: a.maxX + 0.2, y: -0.85, t: 0.1), InkPoint(x: a.maxX - 0.1, y: 0.05, t: 0.2)]
            return a.adding([slash]).adding(b.moved(x: a.maxX + 0.38 - b.minX).strokes)
        }
    }

    private static func dot(_ x: Double, _ y: Double) -> [InkPoint] {
        [InkPoint(x: x, y: y, t: 0), InkPoint(x: x + 0.01, y: y + 0.01, t: 0.05)]
    }

    /// How far this hand leans to the right for each x-height upwards, measured on straight letters.
    static func slant(of hand: Hand) -> Double {
        let leans = ["l", "|", "I", "1", "/"].prefix(4).flatMap { hand.recorded(Character($0)) }.compactMap { glyph -> Double? in
            guard let line = glyph.strokes.max(by: { $0.count < $1.count }), let top = line.min(by: { $0.y < $1.y }),
                  let bottom = line.max(by: { $0.y < $1.y }), bottom.y - top.y > 1 else { return nil }
            return (top.x - bottom.x) / (bottom.y - top.y)
        }.sorted()
        return leans.isEmpty ? 0 : min(0.45, max(-0.1, leans[leans.count / 2]))
    }

    /// Two slightly different versions, so a repeated sign is not a copy.
    private static func drawn(_ shape: [[(Double, Double)]], for character: Character, slant: Double) -> [Glyph] {
        (0..<2).map { version in
            var random = SeededRandom(seed: UInt64(character.unicodeScalars.first!.value) &* 31 &+ UInt64(version))
            return Glyph(strokes: shape.map { line in
                var time = 0.0
                return line.enumerated().map { index, point in
                    if index > 0 { time += 0.03 + 0.1 * hypot(point.0 - line[index - 1].0, point.1 - line[index - 1].1) }
                    let y = point.1 + random.next(in: -0.03...0.03)
                    return InkPoint(x: point.0 + random.next(in: -0.03...0.03) - (y + 0.5) * slant, y: y, t: time)
                }
            })
        }
    }

    /// Points the pen passes through; the ink makes them round.
    private static let shapes: [Character: [[(Double, Double)]]] = [
        "×": [[(0, -1.02), (0.3, -0.68), (0.66, -0.3)], [(0.66, -1.04), (0.34, -0.66), (-0.02, -0.28)]],
        "π": [[(-0.08, -0.82), (0.08, -0.98), (0.5, -0.95), (1.02, -1.0)], [(0.3, -0.94), (0.27, -0.5), (0.1, 0)], [(0.72, -0.96), (0.68, -0.4), (0.76, -0.02), (0.98, -0.12)]],
        "√": [[(0, -0.6), (0.18, -0.74), (0.42, 0.05), (0.62, -0.95), (0.8, -1.95), (1.2, -1.97), (1.6, -1.95)]],
        "∞": [[(0.75, -0.6), (0.45, -0.95), (0.08, -0.85), (0.04, -0.45), (0.35, -0.32), (0.75, -0.6), (1.1, -0.93), (1.46, -0.85), (1.5, -0.45), (1.18, -0.3), (0.75, -0.6)]],
        "∫": [[(0.72, -1.9), (0.56, -2.15), (0.36, -1.9), (0.3, -1.1), (0.24, -0.2), (0.12, 0.45), (-0.06, 0.55), (-0.18, 0.35)]],
        "→": [[(0, -0.65), (0.6, -0.68), (1.25, -0.65)], [(0.95, -0.95), (1.27, -0.65), (0.93, -0.35)]],
        "α": [[(1.0, -0.92), (0.78, -0.45), (0.42, -0.03), (0.1, -0.2), (0.08, -0.65), (0.4, -0.95), (0.66, -0.6), (0.8, -0.15), (1.02, -0.04)]],
        "γ": [[(-0.05, -0.78), (0.14, -0.95), (0.32, -0.55), (0.38, -0.05), (0.3, 0.6), (0.18, 0.72), (0.14, 0.5), (0.4, -0.1), (0.78, -0.95)]],
        "δ": [[(0.78, -1.7), (0.42, -1.88), (0.2, -1.6), (0.5, -1.15), (0.78, -0.6), (0.62, -0.08), (0.26, 0), (0.04, -0.35), (0.2, -0.8), (0.55, -0.95)]],
        "ε": [[(0.66, -0.85), (0.35, -0.98), (0.1, -0.76), (0.4, -0.54), (0.04, -0.28), (0.28, 0), (0.7, -0.15)]],
        "λ": [[(0, -1.7), (0.2, -1.75), (0.42, -1.1), (0.66, -0.3), (0.86, 0), (1.0, -0.12)], [(0.44, -1), (0.24, -0.5), (0, 0)]],
        "σ": [[(1.1, -0.95), (0.55, -0.94), (0.12, -0.7), (0.06, -0.25), (0.4, 0), (0.78, -0.25), (0.8, -0.65), (0.55, -0.93)]],
        "ω": [[(0.2, -0.95), (0, -0.55), (0.12, -0.05), (0.42, -0.08), (0.58, -0.5), (0.66, -0.08), (0.98, -0.05), (1.16, -0.5), (1.0, -0.95)]],
        "Δ": [[(0.66, -1.75), (0.34, -0.9), (0, 0)], [(0.66, -1.75), (1.0, -0.85), (1.3, 0)], [(0, 0), (0.65, 0.02), (1.32, 0)]],
        "Σ": [[(1.12, -1.6), (1.08, -1.75), (0.55, -1.74), (0.04, -1.73)], [(0.04, -1.73), (0.34, -1.3), (0.62, -0.9)], [(0.62, -0.9), (0.32, -0.45), (0, 0)], [(0, 0), (0.6, 0.01), (1.12, -0.02), (1.16, -0.2)]],
        "Ω": [[(0, 0), (0.3, 0), (0.42, -0.08), (0.1, -0.6), (0.12, -1.3), (0.62, -1.75), (1.14, -1.3), (1.14, -0.6), (0.84, -0.08), (0.96, 0), (1.28, 0)]],
    ]
}

extension Glyph {
    var midX: Double { (minX + maxX) / 2 }
    var top: Double { strokes.joined().map(\.y).min() ?? 0 }
    var bottom: Double { strokes.joined().map(\.y).max() ?? 0 }

    func scaled(_ size: Double) -> Glyph { mapped { ($0 * size, $1 * size) } }
    func moved(x: Double = 0, y: Double = 0) -> Glyph { mapped { ($0 + x, $1 + y) } }
    func adding(_ more: [[InkPoint]]) -> Glyph { Glyph(strokes: strokes + more) }

    /// The same shape at another size, with its middle at a certain height. Without a height, flat
    /// signs only change in width.
    func fitted(width: Double, height: Double? = nil, middle: Double) -> Glyph {
        let left = minX, centre = (top + bottom) / 2
        let wide = width / max(maxX - minX, 0.05), high = height.map { $0 / max(bottom - top, 0.05) } ?? 1
        return mapped { (($0 - left) * wide, ($1 - centre) * high + middle) }
    }

    private func mapped(_ move: (Double, Double) -> (Double, Double)) -> Glyph {
        Glyph(strokes: strokes.map { $0.map { let (x, y) = move($0.x, $0.y); return InkPoint(x: x, y: y, t: $0.t) } })
    }
}
