import HandwritingEngine
import SwiftUI
import UIKit

/// The page in ink while it is being typed. Only the newest text is ever waiting, so fast typing never piles up.
@Observable
final class LiveInk {
    struct Request: Equatable {
        var styled: StyledText, hand: HandChoice, handVersion: String, style: PageStyle, marks: [Mark], seed: Int, attempts: [Int: Int], nib: Nib
    }

    private(set) var drawing: PageDrawing?
    private(set) var map: InkMap?
    @ObservationIgnored private var waiting: Request?
    @ObservationIgnored private var latest: Request?
    @ObservationIgnored private var isWriting = false

    init(drawing: PageDrawing? = nil) { self.drawing = drawing }

    func show(_ request: Request, hands: HandStore) {
        guard request != latest else { return }
        latest = request
        waiting = request
        guard !isWriting else { return }
        isWriting = true
        Task {
            while let next = waiting {
                waiting = nil
                let new = await Self.write(next, hand: await hands.hand(next.hand, version: next.handVersion))
                (drawing, map) = (new.0, new.1)
            }
            isWriting = false
        }
    }

    @concurrent private static func write(_ request: Request, hand: Hand) async -> (PageDrawing, InkMap) {
        let drawing = await PageDrawing.make([.text(Hand.penText(request.styled.text), styles: request.styled.styles)], hand: hand, style: request.style,
                                             marks: request.marks, seed: request.seed, attempts: request.attempts, nib: request.nib)
        return (drawing, InkMap(page: drawing.page, text: request.styled.text))
    }
}

/// Where the cursor stands in the ink, for every place in the typed text.
nonisolated struct InkMap: Sendable, Equatable {
    struct Place: Sendable, Equatable { var x: Double, row: Int }

    /// One for each UTF-16 place in the text, and one for its end, in the units of the page.
    let places: [Place]
    let baselines: [Double]
    let sizes: [Double]
    let xHeight: Double
    let width: Double

    init(page: Page, text: String) {
        baselines = page.baselines
        sizes = page.sizes
        xHeight = page.xHeight
        width = page.size.width
        let rows = Dictionary(page.wordBoxes.map { ($0.word, $0.row) }, uniquingKeysWith: { first, _ in first })
        var places: [Place] = []
        places.reserveCapacity(text.utf16.count + 1)
        let typed = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (number, line) in typed.enumerated() {
            guard page.lines.indices.contains(number) else { break }
            let written = page.lines[number]
            var place = Place(x: written.left, row: written.rows.lowerBound)
            var word = written.words.lowerBound, letter = 0, isInWord = false
            let characters = Array(line)
            for (index, character) in characters.enumerated() {
                if character.isWhitespace {
                    if isInWord { word += 1; isInWord = false }
                    places += Array(repeating: place, count: character.utf16.count)
                    place.x = min(place.x + 0.6 * page.xHeight, page.size.width - 0.5 * page.xHeight)
                    continue
                }
                let stops = page.stops[word] ?? [], turns = page.turns[word] ?? []
                if !isInWord {
                    isInWord = true
                    letter = 0
                    place = Place(x: stops.first ?? place.x, row: rows[word] ?? place.row)
                }
                if let turn = turns.first(where: { $0.character == letter }) { place = Place(x: turn.left, row: turn.row) }
                places += Array(repeating: place, count: character.utf16.count)
                letter += 1
                // A dash or dots may become more than one sign, so the end of a word is always the end of its ink.
                let isLast = index + 1 == characters.count || characters[index + 1].isWhitespace
                if let end = isLast ? stops.last : stops.indices.contains(letter) ? stops[letter] : stops.last { place.x = end }
            }
            places.append(place)
        }
        self.places = places.isEmpty ? [Place(x: page.lines.first?.left ?? 0, row: 0)] : places
    }

    private func size(of row: Int) -> Double { sizes.indices.contains(row) ? sizes[row] : 1 }

    func caret(at offset: Int, scale: Double) -> CGRect {
        let place = places[min(max(offset, 0), places.count - 1)]
        let baseline = baselines.indices.contains(place.row) ? baselines[place.row] : baselines.last ?? 0
        return CGRect(x: (place.x + 0.12 * xHeight) * scale, y: (baseline - 1.9 * xHeight * size(of: place.row)) * scale, width: 2, height: 2.6 * xHeight * size(of: place.row) * scale)
    }

    /// The place in the text nearest to a finger: the line first, then the letter on it.
    func offset(at point: CGPoint, scale: Double) -> Int {
        let x = point.x / scale, y = point.y / scale
        guard let row = baselines.indices.min(by: { abs(baselines[$0] - 0.6 * xHeight - y) < abs(baselines[$1] - 0.6 * xHeight - y) }) else { return 0 }
        return places.indices.filter { places[$0].row == row }.min { abs(places[$0].x - x) < abs(places[$1].x - x) } ?? places.count - 1
    }

    /// One box for each writing line of a choice.
    func boxes(_ range: Range<Int>, scale: Double) -> [CGRect] {
        var boxes: [(row: Int, left: Double, right: Double)] = []
        for offset in range.lowerBound...max(range.lowerBound, range.upperBound) where places.indices.contains(offset) {
            let place = places[offset]
            if let last = boxes.last, last.row == place.row {
                boxes[boxes.count - 1] = (place.row, min(last.left, place.x), max(last.right, place.x))
            } else { boxes.append((place.row, place.x, place.x)) }
        }
        return boxes.filter { baselines.indices.contains($0.row) }.map { box in
            CGRect(x: (box.left - 0.1 * xHeight) * scale, y: (baselines[box.row] - 1.9 * xHeight * size(of: box.row)) * scale,
                   width: (box.right - box.left + 0.3 * xHeight) * scale, height: 2.6 * xHeight * size(of: box.row) * scale)
        }
    }
}

/// A box of chosen text, as the system wants it.
final class InkSelectionRect: UITextSelectionRect {
    private let box: CGRect, isFirst: Bool, isLast: Bool

    init(_ box: CGRect, isFirst: Bool, isLast: Bool) { (self.box, self.isFirst, self.isLast) = (box, isFirst, isLast) }

    override var rect: CGRect { box }
    override var writingDirection: NSWritingDirection { .leftToRight }
    override var containsStart: Bool { isFirst }
    override var containsEnd: Bool { isLast }
    override var isVertical: Bool { false }
}

/// What is seen above and below a page that fills the screen: the colours it has at its edges.
private struct PaperGround: View {
    let paper: Paper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) { ForEach(Array(paper.shade.enumerated()), id: \.offset) { $0.element } }
            .overlay { Material3D.grain.resizable(resizingMode: .tile) }
            .overlay { if scheme == .dark { Color(red: 0.42, green: 0.3, blue: 0.08).opacity(0.1) } }
    }
}

/// The sheets of a page, one below the other.
struct PaperStack: View {
    let paper: Paper
    let sheets: [Page.Sheet]
    /// Points for one unit of the page.
    let scale: Double
    /// From edge to edge of an iPhone. The last sheet then goes on to the foot of the screen.
    var fills = false
    var radius = 3.0
    var height = 0.0
    var hasNumbers = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            if fills, sheets.count > 1 { Brand.Colors.desk.brightness(scheme == .dark ? 0.08 : -0.05) }
            ForEach(sheets.indices, id: \.self) { index in
                let sheet = sheets[index], isLast = index == sheets.count - 1
                face(top: index == 0 ? 0 : Brand.Radius.swatch, bottom: isLast ? 0 : Brand.Radius.swatch)
                    .overlay(alignment: .bottomTrailing) {
                        // On a low sheet there is no room for one.
                        if hasNumbers, sheets.count > 1, sheet.height > 900 {
                            // Paper stays light in Dark Mode, and so does this.
                            Text("\(index + 1)").font(.footnote).foregroundStyle(Color(hex: 0x63636A)).padding(Brand.Space.item).accessibilityHidden(true)
                        }
                    }
                    .frame(height: fills && isLast ? max(sheet.height * scale, height - sheet.top * scale) : sheet.height * scale)
                    .offset(y: sheet.top * scale)
            }
        }
        // The sheets are moved down from here, so they have to start at the top.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func face(top: Double, bottom: Double) -> some View {
        if fills {
            PaperSheet(paper: paper, radius: 0, hasShadow: false)
                .clipShape(.rect(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top))
        } else {
            PaperSheet(paper: paper, radius: radius)
        }
    }
}

/// What is in sight of a page. Not observed: it is only asked for when something is placed on the page.
final class PageSight {
    var seen = 0.0...Double.infinity
}

/// A page that fills an iPhone from edge to edge. Smaller sheets, and all of them on an iPad, lie on the desk.
struct PageScroll<Content: View>: View {
    let paper: Paper
    let size: PageSize
    let page: Page?
    /// Room below the page, so that all of it can be read above a panel.
    var below = 0.0
    /// A whole sheet is in view, with nothing lying over it.
    var showsWhole = false
    /// The widest a full sheet gets on an iPad.
    var widest = 760.0
    /// Told which part of the page is in sight, in points.
    var sight: PageSight?
    /// Given the points for one unit of the page.
    @ViewBuilder let content: (Double) -> Content

    private func width(in area: CGSize) -> Double {
        let isWide = area.width > 600
        if showsWhole {
            let room = min(size.fillsScreen ? widest : 560, area.width - 2 * Brand.Space.group)
            return min(room, max(120, (area.height - 2 * Brand.Space.item) * 1000 / size.height))
        }
        if size.fillsScreen { return isWide ? min(widest, area.width - 2 * Brand.Space.group) : area.width }
        let width = isWide ? 560 : area.width - 2 * Brand.Space.inset
        // While something is chosen for it, a whole small sheet is seen above the panel.
        return below > 0 ? min(width, max(120, (area.height - below - 2 * Brand.Space.item) * 1000 / size.height)) : width
    }

    var body: some View {
        GeometryReader { area in
            let fills = size.fillsScreen && area.size.width <= 600 && !showsWhole
            let width = width(in: area.size), scale = width / 1000
            // For a moment, a page of another size may still be there.
            let sheets = page.map(\.papers) ?? [Page.Sheet(rows: 0..<0, top: 0, height: size.height, first: 0)]
            let whole = (sheets.last.map { $0.top + $0.height } ?? 0) * scale
            let height = fills ? max(whole, area.size.height) : whole
            ScrollView {
                ZStack(alignment: .topLeading) { content(scale) }
                    .frame(width: width, height: height, alignment: .topLeading)
                    .background { PaperStack(paper: paper, sheets: sheets, scale: scale, fills: fills, height: height) }
                    .padding(.vertical, fills ? 0 : Brand.Space.item)
                    .padding(.bottom, below)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.never)
            .onScrollGeometryChange(for: CGRect.self) { $0.visibleRect } action: { _, seen in
                sight?.seen = (seen.minY - Brand.Space.item)...(seen.maxY - Brand.Space.item)
            }
            .background {
                // The same paper goes on behind the bars.
                if fills { PaperGround(paper: paper).ignoresSafeArea() }
            }
        }
    }
}
