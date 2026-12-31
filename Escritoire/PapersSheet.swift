import SwiftUI

/// Every paper in groups. The page above changes with each tap.
struct PapersSheet: View {
    let letter: Letter
    let choose: (Paper) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// A group, or the papers that suit the page.
    private enum Shelf: Hashable {
        case suggested
        case group(Paper.Group)

        static let all: [Shelf] = [.suggested] + Paper.Group.allCases.map(Shelf.group)
    }

    var body: some View {
        let paper = letter.paper, occasion = letter.occasion
        ShelfList(shelves: Shelf.all, name: { shelf in
            switch shelf {
            case .suggested: occasion.papersName
            case .group(let group): group.rawValue
            }
        }, items: { shelf in
            switch shelf {
            case .suggested: occasion.papers
            case .group(let group): group.papers
            }
        }, columns: typeSize.isAccessibilitySize ? 2 : 3,
                  start: (occasion.papers.contains(paper) ? .suggested : .group(paper.group), paper)) { _ in
            EmptyView()
        } tile: { tile($0) }
            .panel("Paper") { dismiss() }
            .sensoryFeedback(.selection, trigger: letter.paper)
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
