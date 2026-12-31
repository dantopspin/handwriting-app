import SwiftUI

/// Every paper in groups. The page above changes with each tap.
struct PapersSheet: View {
    let letter: Letter
    let choose: (Paper) -> Void
    /// The first group in sight.
    @State private var shelf: Shelf
    /// The group that was tapped, until the list is moved by hand. The last groups may not reach the top.
    @State private var target: Shelf?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height = 480.0

    init(letter: Letter, choose: @escaping (Paper) -> Void) {
        self.letter = letter
        self.choose = choose
        let paper = letter.paper
        _shelf = State(initialValue: letter.occasion.papers.contains(paper) ? .suggested : .group(paper.group))
    }

    /// A group, or the papers that suit the page.
    enum Shelf: Hashable {
        case suggested
        case group(Paper.Group)

        static let all: [Shelf] = [.suggested] + Paper.Group.allCases.map(Shelf.group)
    }

    /// A heading, or papers beside each other.
    private struct Row: Identifiable {
        struct ID: Hashable { var shelf: Shelf, number: Int }
        let id: ID
        var papers: [Paper] = []
    }

    private var columns: Int { typeSize.isAccessibilitySize ? 2 : 3 }

    private var rows: [Row] {
        Shelf.all.flatMap { shelf -> [Row] in
            let papers = papers(on: shelf)
            return [Row(id: Row.ID(shelf: shelf, number: 0))] + stride(from: 0, to: papers.count, by: columns).map { start in
                Row(id: Row.ID(shelf: shelf, number: start / columns + 1), papers: Array(papers[start..<min(start + columns, papers.count)]))
            }
        }
    }

    var body: some View {
        ScrollViewReader { list in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.papers.isEmpty { heading(row.id.shelf) } else { papers(row.papers) }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Brand.Space.inset, for: .scrollContent)
            .contentMargins(.bottom, Brand.Space.inset, for: .scrollContent)
            .onScrollTargetVisibilityChange(idType: Row.ID.self, threshold: 0.3) { visible in
                let shelves = Set(visible.map(\.shelf))
                if let first = Shelf.all.first(where: shelves.contains) { shelf = first }
            }
            .onScrollPhaseChange { _, phase in if phase == .interacting { target = nil } }
            .safeAreaInset(edge: .top, spacing: 0) { names(list) }
            .onAppear {
                // Opens where the paper of this page is.
                let paper = letter.paper
                guard !letter.occasion.papers.contains(paper), let index = paper.group.papers.firstIndex(of: paper) else { return }
                list.scrollTo(Row.ID(shelf: .group(paper.group), number: index < columns ? 0 : index / columns + 1), anchor: .top)
            }
        }
        .presentationBackground(Brand.Colors.ground)
        .sensoryFeedback(.selection, trigger: letter.paper)
    }

    private func papers(on shelf: Shelf) -> [Paper] {
        switch shelf {
        case .suggested: letter.occasion.papers
        case .group(let group): group.papers
        }
    }

    private func name(_ shelf: Shelf) -> String {
        switch shelf {
        case .suggested: letter.occasion.papersName
        case .group(let group): group.rawValue
        }
    }

    // MARK: The names of the groups

    private func names(_ list: ScrollViewProxy) -> some View {
        let current = target ?? shelf
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Brand.Space.pair) {
                    ForEach(Shelf.all, id: \.self) { shelf in
                        let isOn = shelf == current
                        Button {
                            target = shelf
                            withAnimation(reduceMotion ? nil : Brand.Motion.travel) { list.scrollTo(Row.ID(shelf: shelf, number: 0), anchor: .top) }
                        } label: {
                            Text(name(shelf))
                                .font(.system(.body, design: .serif))
                                .foregroundStyle(isOn ? Brand.Colors.onAction : Brand.Colors.text)
                                .padding(.horizontal, Brand.Space.inset)
                                .frame(minHeight: Brand.Size.touch)
                                .background(isOn ? Brand.Colors.action : Brand.Colors.surface, in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(ToolStyle())
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Brand.Space.inset)
            }
            .scrollIndicators(.hidden)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .onChange(of: current) {
                withAnimation(reduceMotion ? nil : Brand.Motion.change) { reader.scrollTo(current, anchor: .center) }
            }
            // The names have to be in place before the row can move to one of them.
            .task {
                try? await Task.sleep(for: .seconds(0.05))
                reader.scrollTo(target ?? shelf, anchor: .center)
            }
        }
        .padding(.top, Brand.Space.section)
        .padding(.bottom, Brand.Space.item)
        .background(Brand.Colors.ground)
    }

    // MARK: The papers

    private func heading(_ shelf: Shelf) -> some View {
        Text(name(shelf))
            .brandType(.name)
            .foregroundStyle(Brand.Colors.text)
            .padding(.top, Brand.Space.bind)
            .padding(.bottom, Brand.Space.item)
            .accessibilityAddTraits(.isHeader)
    }

    private func papers(_ papers: [Paper]) -> some View {
        HStack(alignment: .top, spacing: Brand.Space.item) {
            ForEach(papers) { tile($0) }
            ForEach(papers.count..<columns, id: \.self) { _ in Color.clear.frame(height: 0) }
        }
        .padding(.bottom, Brand.Space.inset)
    }

    private func tile(_ paper: Paper) -> some View {
        let isOn = paper == letter.paper
        return Button { choose(paper) } label: {
            VStack(alignment: .leading, spacing: Brand.Space.pair) {
                PaperSheet(paper: paper, isSample: true, radius: Brand.Radius.paper)
                    .aspectRatio(0.86, contentMode: .fit)
                    .overlay {
                        if isOn {
                            RoundedRectangle(cornerRadius: Brand.Radius.paper + 2 * Brand.Size.ring)
                                .strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring)
                                .padding(-2 * Brand.Size.ring)
                        }
                    }
                Text(paper.name)
                    .font(.system(.footnote, design: .serif, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(paper.name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(paper) }
    }
}

private extension Occasion {
    var papersName: String {
        switch self {
        case .thankYou: "For a thank you"
        case .birthday: "For a birthday"
        case .love: "For love"
        case .everyday: "For every day"
        case .wedding: "For a wedding"
        case .holidays: "For the holidays"
        case .condolence: "For a condolence"
        case .study: "For studying"
        }
    }
}
