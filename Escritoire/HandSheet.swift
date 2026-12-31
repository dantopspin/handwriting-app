import SwiftUI

/// Every handwriting, each writing the first words of this page.
struct HandSheet: View {
    let letter: Letter
    let choose: (HandChoice) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isWritingHand = false

    /// The user's own hand, or a group of ready ones.
    private enum Shelf: Hashable {
        case own
        case group(HandChoice.Group)

        static let all: [Shelf] = [.own] + HandChoice.Group.allCases.map(Shelf.group)
        var name: String {
            switch self {
            case .own: String(localized: "Your own")
            case .group(let group): group.rawValue
            }
        }
    }

    private var start: Shelf {
        HandChoice.Group.allCases.first { $0.hands.contains(letter.hand) }.map(Shelf.group) ?? .own
    }

    var body: some View {
        let words = letter.firstWords
        ShelfList(shelves: Shelf.all, name: \.name, items: { shelf in
            switch shelf {
            case .own: hands.isReady ? [.mine] : []
            case .group(let group): group.hands
            }
        }, columns: typeSize.isAccessibilitySize ? 1 : 2, start: (start, letter.hand)) { shelf in
            if shelf == .own { own }
        } tile: { hand in
            HandTile(hand: hand, isOn: hand == letter.hand, text: words, ink: letter.ink) { choose(hand) }
        }
        .panel("Hand") { dismiss() }
        .sensoryFeedback(.selection, trigger: letter.hand)
        .fullScreenCover(isPresented: $isWritingHand) {
            YourHandView { choose(.mine) }
        }
    }

    private var own: some View {
        Button { isWritingHand = true } label: {
            HStack(spacing: Brand.Space.item) {
                PaperSheet(radius: Brand.Radius.paper)
                    .overlay { HandLine(text: "a", hand: hands.isReady ? .mine : .easy, ink: letter.ink).padding(Brand.Space.item) }
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: Brand.Size.ring) {
                    Text(hands.isReady ? "Change your letters" : "Write in your own hand").brandType(.name).foregroundStyle(Brand.Colors.text)
                    Text("\(HandStore.basics.count) short phrases, with your finger").brandType(.note).foregroundStyle(Brand.Colors.textQuiet)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Brand.Colors.textQuiet)
            }
            .padding(Brand.Space.item)
            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
            .contentShape(.rect)
        }
        .accessibilityElement(children: .combine)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.bottom, Brand.Space.pair)
    }
}

/// Every handwriting in groups, each showing how it writes.
struct HandGrid: View {
    let chosen: HandChoice?
    let text: String
    let ink: InkColor
    let choose: (HandChoice) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.item), count: typeSize.isAccessibilitySize ? 1 : 2),
                  spacing: Brand.Space.item) {
            if hands.isReady { tile(.mine) }
            ForEach(HandChoice.Group.allCases) { group in
                Section {
                    ForEach(group.hands) { tile($0) }
                } header: {
                    Text(group.rawValue)
                        .brandType(.name)
                        .foregroundStyle(Brand.Colors.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Brand.Space.item)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    private func tile(_ hand: HandChoice) -> some View {
        HandTile(hand: hand, isOn: chosen == hand, text: text, ink: ink) { choose(hand) }.id(hand).buttonStyle(ToolStyle())
    }
}

/// One handwriting, with a few words written in it.
struct HandTile: View {
    let hand: HandChoice
    let isOn: Bool
    let text: String
    let ink: InkColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                HandLine(text: text, hand: hand, ink: ink, color: Brand.Colors.text, alignment: .leading)
                    .frame(height: 34)
                Text(hand.name)
                    .font(.system(.footnote, design: .serif, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.textQuiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.item)
            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
            .overlay { if isOn { RoundedRectangle(cornerRadius: Brand.Radius.tile).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
            .contentShape(.rect)
        }
        .accessibilityLabel(hand.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension Letter {
    /// A few words from the start of the page, to try a handwriting with.
    var firstWords: String {
        let line = parts.filter(\.isText).flatMap { $0.text.split(whereSeparator: \.isNewline) }.first { $0.contains(where: \.isLetter) }
        var sample = ""
        for word in line?.split(separator: " ") ?? [] {
            if !sample.isEmpty, sample.count + word.count > 13 { break }
            sample += (sample.isEmpty ? "" : " ") + word
        }
        // Too long for a tile, or in letters these hands do not have.
        let fits = (2...18).contains(sample.count) && sample.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2010...0x2026).contains($0.value) }
        return fits ? sample : "Dear Margaret,"
    }
}
