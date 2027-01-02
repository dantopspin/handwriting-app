import HandwritingEngine
import SwiftUI

/// The sheet a page is written on. Every sheet is 1000 units wide, so its writing is as large as the sheet allows.
nonisolated enum PageSize: String, CaseIterable, Identifiable, Sendable {
    case letter, a4, a5, card, envelope, square

    var id: Self { self }

    /// What people use where they live.
    static var usual: PageSize { Locale.current.measurementSystem == .us ? .letter : .a4 }
    static var inOrder: [PageSize] { [usual] + allCases.filter { $0 != usual } }

    /// In points, 72 to an inch.
    var paper: CGSize {
        switch self {
        case .letter: CGSize(width: 612, height: 792)
        case .a4: CGSize(width: 595.28, height: 841.89)
        case .a5: CGSize(width: 419.53, height: 595.28)
        case .card: CGSize(width: 360, height: 504)
        case .envelope: CGSize(width: 684, height: 297)
        case .square: CGSize(width: 420, height: 420)
        }
    }

    /// In units of the page.
    var height: Double { 1000 * paper.height / paper.width }

    /// A whole page fills an iPhone from edge to edge. Smaller sheets lie on the desk.
    var fillsScreen: Bool { self == .letter || self == .a4 }

    /// The size a page was written on.
    static func of(_ page: Page) -> PageSize {
        guard let height = page.sheets.first?.height else { return usual }
        return allCases.min { abs($0.height - height) < abs($1.height - height) } ?? usual
    }

    var name: LocalizedStringKey {
        switch self {
        case .letter: "Letter"
        case .a4: "A4"
        case .a5: "A5"
        case .card: "Card"
        case .envelope: "Envelope"
        case .square: "Square"
        }
    }

    /// What is printed near the top and foot comes closer to the edge of a low sheet.
    static func closeness(height: Double) -> Double { min(1, height / 900) }
}

/// How large the letters are on the sheet. Large is made for short letters, and small is about what a real pen does.
nonisolated enum WritingSize: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large

    var id: Self { self }
    var factor: Double {
        switch self {
        case .small: 0.66
        case .medium: 0.82
        case .large: 1
        }
    }
    var name: LocalizedStringKey {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }
}

/// Between lines, or beside them.
nonisolated enum Spread: String, CaseIterable, Identifiable, Sendable {
    case less, normal, more

    var id: Self { self }
}

/// How the writing sits on the page. As it is here, the paper decides.
nonisolated struct Fit: Equatable, Sendable {
    /// Farther than this, some handwritings become hard to read.
    static let mostSlant = 0.25

    var writing = WritingSize.large
    var lines = Spread.normal
    var margins = Spread.normal
    /// More than 0 leans to the right, and 0 is how the handwriting is.
    var slant = 0.0
    var neatness = 0.6
}

/// The sizes beside each other, drawn to scale.
struct PageSizes: View {
    let chosen: PageSize
    let choose: (PageSize) -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(PageSize.inOrder) { size in
                let isOn = size == chosen, scale = 54.0 / 842
                Button { choose(size) } label: {
                    VStack(spacing: Brand.Space.pair) {
                        RoundedRectangle(cornerRadius: Brand.Radius.paper)
                            .fill(Color.white)
                            .brandDepth(.rest)
                            .frame(width: size.paper.width * scale * (size.fillsScreen ? 1 : 1.25), height: size.paper.height * scale * (size.fillsScreen ? 1 : 1.25))
                            .padding(2 * Brand.Size.ring)
                            .overlay { if isOn { RoundedRectangle(cornerRadius: 2 * Brand.Radius.paper).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                            .frame(height: 62)
                        Text(size.name)
                            .font(.system(.caption, weight: isOn ? .semibold : .regular))
                            .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(ToolStyle())
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.horizontal, Brand.Space.pair)
        .padding(.top, Brand.Space.bind)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: chosen)
    }
}

nonisolated extension Page {
    /// The sheets, or the whole page as one.
    var papers: [Sheet] { sheets.isEmpty ? [Sheet(rows: baselines.indices, top: 0, height: size.height, first: baselines.first ?? 0)] : sheets }
    /// The same without empty sheets at the end.
    var written: [Sheet] {
        let rows = Set(strokes.map(\.row))
        return Array(papers.prefix((papers.lastIndex { !rows.isDisjoint(with: $0.rows) } ?? 0) + 1))
    }
}
