import Foundation
import HandwritingEngine
import SwiftData
import SwiftUI

/// One page somebody wrote. It stores what is needed to draw exactly the same page again.
@Model
final class Letter {
    var text: String = ""
    var occasion: Occasion = Occasion.everyday
    var hand: HandChoice = HandChoice.easy
    /// Which of the user's own handwritings this is. Empty for a built-in one, and for letters from before this was kept.
    private(set) var handVersion: String = ""
    var pen: PenKind = PenKind.fountain
    var ink: InkColor = InkColor.blueBlack
    private var neatness: Double = 0.6
    /// Empty for the paper of the occasion.
    var paperID: String = ""
    /// Empty in letters from before every letter kept its own.
    private(set) var sizeName: String = ""
    /// Empty until somebody chooses how large the writing is, or a long file does.
    private(set) var writingName: String = ""
    /// Empty for normal.
    private var linesName: String = ""
    private var marginsName: String = ""
    private var slant: Double = 0
    var seed: Int = 1
    /// How often each word was rewritten by the spelling check.
    var attempts: [Int: Int] = [:]
    /// The marks, as JSON. Empty when there are none.
    private(set) var markData: Data = Data()
    /// The parts of the page, as JSON. Empty for a page of text only; then `text` is the page.
    private(set) var partData: Data = Data()
    var created: Date = Date.now
    /// Not called `updated`: that name already means something else to Core Data.
    var lastWritten: Date = Date.now
    /// Nil for a letter that is kept. Not called `deleted`: that means something else to Core Data.
    var deletedOn: Date?

    /// - Parameter handVersion: from `HandStore.version(for:)`.
    init(occasion: Occasion, hand: HandChoice, handVersion: String, text: String = "") {
        self.text = text
        self.occasion = occasion
        self.hand = hand
        self.handVersion = handVersion
        pen = occasion.pen
        ink = occasion.ink
        // What is usual changes when somebody moves to another country, and a letter must not.
        sizeName = PageSize.usual.rawValue
    }

    /// Takes a handwriting as it is now.
    @MainActor func take(_ hand: HandChoice, from hands: HandStore) {
        self.hand = hand
        handVersion = hands.version(for: hand)
    }

    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The person written to ("Dear Margaret," gives "Margaret"), or else the first line.
    var title: String {
        let first = text.split(whereSeparator: \.isNewline).map(String.init)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        guard ReadyText.ranges(in: first).isEmpty else { return occasion.name }
        var line = first.trimmingCharacters(in: .whitespaces)
        // The dot or number of a list is no part of the name.
        line = String(line.dropFirst(StyledText.prefix(of: line)?.count ?? 0))
        if line.count < 40, let greeting = ["Dear ", "Hi ", "Hello "].first(where: { line.hasPrefix($0) }) {
            line = String(line.dropFirst(greeting.count))
        }
        while let last = line.last, ",:;".contains(last) { line.removeLast() }
        return line.isEmpty || line.isOnlyDots ? occasion.name : String(line.prefix(60))
    }

    /// Text, formulas and tables from top to bottom. `text` always has all of it as plain text, for titles and search.
    var parts: [PagePart] {
        get {
            if let parts = try? JSONDecoder().decode([PagePart].self, from: partData), !parts.isEmpty { return parts }
            return [PagePart(content: .text(text))]
        }
        set {
            let isOnlyText = newValue.count == 1 && newValue[0].isText && newValue[0].lines == nil
            partData = isOnlyText ? Data() : (try? JSONEncoder().encode(newValue)) ?? partData
            text = newValue.map(\.plain).joined(separator: "\n")
        }
    }

    /// What the pen writes.
    var blocks: [Block] { parts.compactMap(\.block) }

    /// Highlighter, underline, bold and crossed out, by the positions of the words.
    var marks: [Mark] {
        get { (try? JSONDecoder().decode([Mark].self, from: markData)) ?? [] }
        set { markData = newValue.isEmpty ? Data() : (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    /// Everything that can be changed on a written page, to go back to it later.
    struct Version: Equatable {
        fileprivate(set) var text: String, partData: Data, markData: Data
        fileprivate(set) var hand: HandChoice, handVersion: String, pen: PenKind, ink: InkColor, paperID: String, sizeName: String, writingName: String, fit: Fit, seed: Int
        var attempts: [Int: Int]

        /// The same page, except for its marks and the words that were written again.
        func hasSameWriting(as other: Version) -> Bool {
            var copy = self
            (copy.markData, copy.attempts) = (other.markData, other.attempts)
            return copy == other
        }

        /// Somebody is moving through the color picker.
        func differsOnlyInOwnInk(from other: Version) -> Bool {
            func isOwn(_ mark: Mark) -> Bool { if case .ink(let name) = mark.kind { InkColor(rawValue: name)?.isOwn == true } else { false } }
            func others(_ data: Data) -> [Mark] { ((try? JSONDecoder().decode([Mark].self, from: data)) ?? []).filter { !isOwn($0) } }
            var copy = self
            (copy.ink, copy.markData) = (other.ink, other.markData)
            guard copy == other else { return false }
            return ink == other.ink ? markData != other.markData && others(markData) == others(other.markData)
                : ink.isOwn && markData == other.markData
        }

        /// Somebody is pulling the slider for neatness or the one for slant.
        func differsOnlyOnSlider(from other: Version) -> Bool {
            var copy = self
            (copy.fit.neatness, copy.fit.slant, copy.attempts) = (other.fit.neatness, other.fit.slant, other.attempts)
            return copy == other && (fit.neatness == other.fit.neatness) != (fit.slant == other.fit.slant)
        }
    }

    var version: Version {
        get {
            Version(text: text, partData: partData, markData: markData, hand: hand, handVersion: handVersion, pen: pen, ink: ink, paperID: paperID, sizeName: sizeName,
                    writingName: writingName, fit: fit, seed: seed, attempts: attempts)
        }
        set {
            (text, partData, markData) = (newValue.text, newValue.partData, newValue.markData)
            (hand, handVersion) = (newValue.hand, newValue.handVersion)
            (pen, ink) = (newValue.pen, newValue.ink)
            (paperID, sizeName, writingName) = (newValue.paperID, newValue.sizeName, newValue.writingName)
            fit = newValue.fit
            (seed, attempts) = (newValue.seed, newValue.attempts)
        }
    }

    /// All that the drawing of a page is made from. The color of the ink and the picture on the paper are not part of it.
    struct Source: Equatable {
        var text: String, partData: Data, markData: Data, hand: HandChoice, handVersion: String, pen: PenKind, style: PageStyle, seed: Int, attempts: [Int: Int]
    }

    var source: Source {
        Source(text: text, partData: partData, markData: markData, hand: hand, handVersion: handVersion, pen: pen, style: style, seed: seed, attempts: attempts)
    }

    /// - Parameter old: the page that is on screen now, when only its marks change.
    @MainActor func drawing(with hands: HandStore, after old: Page? = nil) async -> PageDrawing {
        // Everything is read before the first wait, so that a change in between never gives half a page of each.
        let (blocks, style, marks, seed, attempts, nib) = (blocks, style, marks, seed, attempts, pen.nib)
        let isLost = await hands.isLost(self)
        var drawing = await PageDrawing.make(blocks, hand: await hands.hand(of: self), style: style, marks: marks, seed: seed, attempts: attempts, nib: nib, after: old)
        drawing.isInAnotherHand = isLost
        return drawing
    }

    var paper: Paper { Paper.named(paperID) ?? occasion.paper }
    var size: PageSize {
        get { PageSize(rawValue: sizeName) ?? .usual }
        set { sizeName = newValue.rawValue }
    }
    /// Letters from before every letter kept its size stay the way they look now.
    static func keepSizes(in context: ModelContext) {
        guard let letters = try? context.fetch(FetchDescriptor<Letter>(predicate: #Predicate { $0.sizeName == "" })), !letters.isEmpty else { return }
        for letter in letters { letter.size = .usual }
        // If this fails, they are kept the next time.
        try? context.save()
    }
    var writing: WritingSize {
        get { WritingSize(rawValue: writingName) ?? .large }
        // A size that was never chosen stays so: a long file may still choose it.
        set { if newValue != writing { writingName = newValue.rawValue } }
    }
    /// How the writing sits on the page.
    var fit: Fit {
        get { Fit(writing: writing, lines: Spread(rawValue: linesName) ?? .normal, margins: Spread(rawValue: marginsName) ?? .normal, slant: slant, neatness: neatness) }
        set {
            writing = newValue.writing
            (linesName, marginsName) = (newValue.lines.rawValue, newValue.margins.rawValue)
            (slant, neatness) = (newValue.slant, newValue.neatness)
        }
    }
    var style: PageStyle { paper.style(fit, size: size) }
}

/// What a page is for. It only chooses the starting paper, pen and ink.
nonisolated enum Occasion: String, Codable, CaseIterable, Identifiable, Sendable {
    case thankYou, birthday, love, everyday, wedding, holidays, condolence, study

    var id: Self { self }

    var name: String {
        switch self {
        case .thankYou: "Thank you"
        case .birthday: "Birthday"
        case .holidays: "Holidays"
        case .love: "Love"
        case .everyday: "Everyday"
        case .wedding: "Wedding"
        case .condolence: "Condolence"
        case .study: "Study"
        }
    }

    var sample: String {
        switch self {
        case .thankYou: "Thank you"
        case .birthday: "Hooray!"
        case .holidays: "Cheers!"
        case .love: "My darling"
        case .everyday: "Milk, eggs"
        case .wedding: "Together"
        case .condolence: "So sorry"
        case .study: "Chapter 6"
        }
    }

    var prompt: String {
        switch self {
        case .thankYou: "Dear Margaret,\n\nThank you for…"
        case .birthday: "Dear Nina,\n\nHappy birthday…"
        case .holidays: "Dear Tom and Mae,\n\nHappy holidays…"
        case .love: "My darling,\n\nI keep thinking about…"
        case .everyday: "Write anything…"
        case .wedding: "Dear Clara and James,\n\nCongratulations on…"
        case .condolence: "Dear Mr. Ellis,\n\nI was so sorry to hear…"
        case .study: "Chapter 6\n\nToday we covered…"
        }
    }

    var paper: Paper {
        let id = switch self {
        case .thankYou, .wedding, .condolence: "navy"
        case .birthday: "cream"
        case .holidays: "sage"
        case .love: "blush"
        case .everyday: "white"
        case .study: "grid"
        }
        return Paper.named(id) ?? .blank
    }

    /// Papers that suit it, for the top of the list.
    var papers: [Paper] {
        let ids = switch self {
        case .thankYou: ["laurel", "lattice-bloom", "navy", "jasmine", "fern", "honeycomb", "petal", "picnic", "tide"]
        case .birthday: ["cream", "confetti-star", "terrazzo", "sprinkle", "polka", "memphis", "fizz", "gingham", "disco"]
        case .love: ["blush", "blossom", "primrose", "tulip", "claret", "petal", "ribbon-wave", "fan", "bud"]
        case .everyday: ["white", "ruled", "argyle", "ripple", "tweed", "kraft", "pin-dot", "highland", "stitch"]
        case .wedding: ["navy", "gold", "edelweiss", "lattice-bloom", "double", "palmette", "compass", "blossom", "ivory"]
        case .holidays: ["sage", "holly", "fir", "snowflake", "reindeer", "bauble", "candy-cane", "highland", "nordic"]
        case .condolence: ["navy", "ivory", "pleat", "soft", "lull", "seigaiha", "snow-net", "edelweiss", "asanoha"]
        case .study: ["grid", "ruled", "margin", "legal", "index", "dots", "graph", "fine", "wide"]
        }
        return ids.compactMap(Paper.named)
    }

    var ink: InkColor {
        switch self {
        case .love: .claret
        case .everyday, .study, .birthday: .blue
        case .holidays: .bottle
        case .wedding: .sepia
        case .thankYou, .condolence: .blueBlack
        }
    }

    var pen: PenKind {
        switch self {
        case .thankYou, .love, .wedding, .holidays, .condolence: .fountain
        case .everyday, .birthday: .gel
        case .study: .ballpoint
        }
    }

    var hand: HandChoice {
        switch self {
        case .love, .study: .quick
        case .everyday: .upright
        case .birthday: .journal
        case .holidays: .academy
        default: .easy
        }
    }
}

nonisolated extension Highlighter {
    var color: Color {
        switch self {
        case .sun: Brand.Highlighters.sun
        case .mint: Brand.Highlighters.mint
        case .rose: Brand.Highlighters.rose
        case .sky: Brand.Highlighters.sky
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .sun: "Yellow"
        case .mint: "Green"
        case .rose: "Pink"
        case .sky: "Blue"
        }
    }
}

nonisolated enum PenKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case ballpoint, fountain, gel, feltTip, pencil

    var id: Self { self }

    var name: String {
        switch self {
        case .ballpoint: "Ballpoint"
        case .fountain: "Fountain"
        case .gel: "Gel"
        case .feltTip: "Felt tip"
        case .pencil: "Pencil"
        }
    }

    var inks: [InkColor] {
        switch self {
        case .pencil: [.graphite, .black, .blue, .claret, .bottle, .sepia, .sky, .teal, .violet, .rose, .red]
        default: [.blueBlack, .black, .blue, .claret, .bottle, .sepia, .sky, .teal, .violet, .rose, .red]
        }
    }

    var nib: Nib {
        switch self {
        case .ballpoint: .ballpoint
        case .fountain: .fountain
        case .gel: .gel
        case .feltTip: .feltTip
        case .pencil: .pencil
        }
    }
}

nonisolated enum HandChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case mine
    // Recorded with a pen.
    case easy, upright, quick, slender, flowing, tidy, small, narrow
    // Made from open fonts (see HandFonts/make.py and the credits).
    case evening, boulevard, waltz, ribbon, academy, homestead, studio, gallery, primer
    case reporter, notebook, breeze, errand, promise, journal, meadow, commuter, weekend, downtown, kitchen, margin
    case observer, blueprint, postcard, backpack, scrapbook, storybook, bubbly, comic, doodle, friendly, garden
    case quirky, engineer, classmate, teacher, standard, modern, recess, playful, skyline, wide

    var id: Self { self }

    /// The built-in hands, as the user looks for them.
    enum Group: String, CaseIterable, Identifiable {
        case clear = "Clear and friendly"
        case flowing = "Flowing"
        case quick = "Quick and everyday"

        var id: Self { self }

        var hands: [HandChoice] {
            switch self {
            case .flowing:
                [.evening, .boulevard, .waltz, .ribbon, .academy, .homestead, .studio, .gallery, .primer]
            case .quick:
                [.quick, .flowing, .slender, .reporter, .notebook, .breeze, .errand, .promise, .journal,
                 .meadow, .commuter, .weekend, .downtown, .kitchen, .margin]
            case .clear:
                [.easy, .upright, .tidy, .small, .narrow, .observer, .blueprint, .postcard, .backpack, .scrapbook, .storybook,
                 .bubbly, .comic, .doodle, .friendly, .garden, .quirky, .engineer, .classmate,
                 .teacher, .standard, .modern, .recess, .playful, .skyline, .wide]
            }
        }
    }

    var name: String { self == .mine ? "Your handwriting" : rawValue.capitalized }
}

extension String {
    /// Dots to write on, or other signs without a word.
    nonisolated var isOnlyDots: Bool { allSatisfy { $0.isPunctuation || $0.isWhitespace } }
}
