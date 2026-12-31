import Foundation
import Testing
@testable import HandwritingEngine

/// Types with the maths keys. "F" is the fraction key, "P" power, "R" root, ">" and "<" the arrows, "!" delete.
private func typed(_ keys: String) -> (line: MathLine, cursor: MathCursor) {
    var line = MathLine(), cursor = MathCursor()
    for key in keys {
        switch key {
        case "F": line.insert(.fraction(MathLine(), MathLine()), at: &cursor)
        case "P": line.insert(.power(MathLine()), at: &cursor)
        case "R": line.insert(.root(MathLine()), at: &cursor)
        case ">": line.moveForward(&cursor)
        case "<": line.moveBack(&cursor)
        case "!": _ = line.delete(at: &cursor)
        default: line.insert(.symbol(String(key)), at: &cursor)
        }
        #expect(line.has(cursor), "\(keys) at \(key)")
    }
    return (line, cursor)
}

@Test func mathsKeysBuildTheQuadraticFormula() {
    let line = typed("x=F−b±RbP2>−4ac>>2a").line
    #expect(line.plain == "x=(−b±√(b^2−4ac))/(2a)")
    func text(_ letters: String) -> [Formula] { letters.map { .text(String($0)) } }
    let root = Formula.root(.row([.power(.text("b"), .row([.text("2")]))] + text("−4ac")))
    #expect(line.formula == .row(text("x=") + [.fraction(.row(text("−b±") + [root]), .row(text("2a")))]))
}

@Test func theCursorVisitsEveryPlaceBothWays() {
    let (line, _) = typed("aF1>2>RxP3")
    var cursor = MathCursor(), there = [cursor]
    while line.moveForward(&cursor) { there.append(cursor) }
    #expect(cursor == line.end)
    var back = [cursor]
    while line.moveBack(&cursor) { back.append(cursor) }
    #expect(back.reversed() == there)
    #expect(Set(there).count == there.count)
}

@Test func deletingIsGentle() {
    // First into the fraction, then its contents, then the empty fraction.
    #expect(typed("F1>2>!").line.plain == "1/2")
    #expect(typed("F1>2>!!").line.plain == "1/")
    #expect(typed("F1>2>!!!!!").line.items.isEmpty)
    // At the start of a power, only the power goes.
    #expect(typed("xP2<!").line.plain == "x2")
    var line = MathLine(), cursor = MathCursor()
    let hasDeleted = line.delete(at: &cursor)
    #expect(!hasDeleted)
}

@Test func anEqualsSignLeavesThePower() {
    #expect(typed("xP2=4").line.plain == "x^2=4")
    #expect(typed("xPn+1").line.plain == "x^(n+1)")
}

@Test func bracketsBelongTogether() {
    #expect(typed("(a+b)P2").line.formula == .row([.power(.brackets(.row([.text("a"), .text("+"), .text("b")])), .row([.text("2")]))]))
    #expect(typed("2(a").line.formula == .row([.text("2"), .text("("), .text("a")]))
    #expect(typed("a)").line.formula == .row([.text("a"), .text(")")]))
}

@Test func everyHandWritesWhatTheKeysCanType() throws {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    let line = typed("()π≤≥θ÷×−+=±0123456789.xyF>>P>R").line
    for name in ["easy", "upright", "quick", "tidy", "slender", "small", "narrow", "flowing"] {
        let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: folder.appending(path: name + ".json")))
        let page = Composer().compose([.text("Half"), .formula(line.formula), .table(Table(rows: [["a b", "c"], ["d"]]))], in: hand, seed: 1)
        #expect(page.missing.isEmpty, "\(name): \(page.missing)")
    }
}

@Test func wordsAreCountedAsOnThePage() throws {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: folder.appending(path: "easy.json")))
    let blocks: [Block] = [.text("One two\n\nthree"), .formula(Formula(typed: "x=1")), .table(Table(rows: [["a b", ""], ["", "c"], ["d"]])), .text("end")]
    #expect(blocks.words == Composer().compose(blocks, in: hand, seed: 1).words)
}
