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
    var pen: PenKind = PenKind.fountain
    var ink: InkColor = InkColor.blueBlack
    var neatness: Double = 0.6
    /// Empty for the paper of the occasion.
    var paperID: String = ""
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

    init(occasion: Occasion, hand: HandChoice, text: String = "") {
        self.text = text
        self.occasion = occasion
        self.hand = hand
        pen = occasion.pen
        ink = occasion.ink
    }

    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The person written to ("Dear Margaret," gives "Margaret"), or else the first line.
    var title: String {
        let first = text.split(whereSeparator: \.isNewline).map(String.init)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        guard ReadyText.ranges(in: first).isEmpty else { return occasion.name }
        var line = first.trimmingCharacters(in: .whitespaces)
        if line.count < 40, let greeting = ["Dear ", "Hi ", "Hello "].first(where: { line.hasPrefix($0) }) {
            line = String(line.dropFirst(greeting.count))
        }
        while let last = line.last, ",:;".contains(last) { line.removeLast() }
        return line.isEmpty ? occasion.name : String(line.prefix(60))
    }

    /// Text, formulas and tables from top to bottom. `text` always has all of it as plain text, for titles and search.
    var parts: [PagePart] {
        get {
            if let parts = try? JSONDecoder().decode([PagePart].self, from: partData), !parts.isEmpty { return parts }
            return [PagePart(content: .text(text))]
        }
        set {
            let isOnlyText = newValue.count == 1 && newValue[0].isText
            partData = isOnlyText ? Data() : (try? JSONEncoder().encode(newValue)) ?? partData
            text = newValue.map(\.plain).joined(separator: "\n")
        }
    }

    /// What the pen writes.
    var blocks: [Block] { parts.compactMap(\.block) }

    /// Highlighter, underline and bold, by the positions of the words.
    var marks: [Mark] {
        get { (try? JSONDecoder().decode([Mark].self, from: markData)) ?? [] }
        set { markData = newValue.isEmpty ? Data() : (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var paper: Paper { Paper.named(paperID) ?? occasion.paper }
    var style: PageStyle { paper.style(neatness: neatness) }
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

nonisolated enum InkColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case blueBlack, black, blue, claret, bottle, sepia

    var id: Self { self }

    var name: String {
        switch self {
        case .blueBlack: "Blue-black"
        case .black: "Black"
        case .blue: "Blue"
        case .claret: "Claret"
        case .bottle: "Bottle green"
        case .sepia: "Sepia"
        }
    }

    var color: Color {
        switch self {
        case .blueBlack: Color(red: 0.078, green: 0.129, blue: 0.239)
        case .black: Color(red: 0.078, green: 0.078, blue: 0.078)
        case .blue: Color(red: 0.114, green: 0.247, blue: 0.659)
        case .claret: Color(red: 0.431, green: 0.078, blue: 0.157)
        case .bottle: Color(red: 0.122, green: 0.239, blue: 0.188)
        case .sepia: Color(red: 0.353, green: 0.227, blue: 0.118)
        }
    }

    /// The upper edge of the ink's dot in the picker, where light falls.
    var lit: Color { color.mix(with: .white, by: 0.18) }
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
    case ballpoint, fountain, gel, feltTip

    var id: Self { self }

    var name: String {
        switch self {
        case .ballpoint: "Ballpoint"
        case .fountain: "Fountain"
        case .gel: "Gel"
        case .feltTip: "Felt tip"
        }
    }

    var nib: Nib {
        switch self {
        case .ballpoint: .ballpoint
        case .fountain: .fountain
        case .gel: .gel
        case .feltTip: .feltTip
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
        case flowing = "Flowing"
        case quick = "Quick and everyday"
        case clear = "Clear and friendly"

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
